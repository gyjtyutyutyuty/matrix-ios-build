import Foundation
import Darwin
import MachO
import CryptoKit

/// Runtime red team detection: debuggers, injected libraries, watchpoints.
///
/// Every check returns a signal instead of terminating the process. A crash or
/// `exit(0)` teaches an analyst exactly which check fired; a silenced signal
/// plus a degraded app teaches nothing.
enum AntiDebug {
    struct Signal {
        let code: String
        let weight: Int
        let detail: String
    }

    // MARK: - Attach denial

    /// PT_DENY_ATTACH (31) via dlsym so no direct symbol reference appears in
    /// the binary's import table. Runs before the first frame is drawn.
    static func denyAttach() {
        guard let handle = dlopen(nil, RTLD_NOW) else { return }
        defer { dlclose(handle) }
        guard let symbol = dlsym(handle, "ptrace") else { return }
        typealias PtraceFn = @convention(c) (Int32, pid_t, UnsafeMutableRawPointer?, Int32) -> Int32
        let call = unsafeBitCast(symbol, to: PtraceFn.self)
        _ = call(31, 0, nil, 0)
    }

    // MARK: - Signals

    static func signals() -> [Signal] {
        var found: [Signal] = []

        if isTraced() {
            found.append(Signal(code: "dbg.traced", weight: 45, detail: "P_TRACED set"))
        }
        if hasDebuggerEnvironment() {
            found.append(Signal(code: "dbg.env", weight: 35, detail: "dyld injection variable present"))
        }
        if hasActiveBreakpoints() {
            found.append(Signal(code: "dbg.breakpoint", weight: 40, detail: "debug registers armed"))
        }
        if slowSingleStep() {
            found.append(Signal(code: "dbg.timing", weight: 10, detail: "instruction timing anomaly"))
        }
        if PrologueGuard.drifted() {
            found.append(Signal(code: "dbg.prologue", weight: 30, detail: "libsystem prologue changed"))
        }
        if hasInjectedImages() {
            found.append(Signal(code: "dbg.image", weight: 35, detail: "instrumentation dylib loaded"))
        }
        #if !targetEnvironment(simulator)
        if getppid() != 1 {
            found.append(Signal(code: "dbg.parent", weight: 20, detail: "unexpected parent process"))
        }
        #endif
        return found
    }

    // MARK: - Individual checks

    static func isTraced() -> Bool {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        let result = sysctl(&mib, u_int(mib.count), &info, &size, nil, 0)
        guard result == 0 else { return false }
        return (info.kp_proc.p_flag & P_TRACED) != 0
    }

    static func hasDebuggerEnvironment() -> Bool {
        let names = [S.envInsert, S.envLibrary, S.envFramework]
        for name in names {
            if let raw = getenv(name) {
                let value = String(cString: raw)
                if !value.isEmpty { return true }
            }
        }
        return false
    }

    /// Reads ARM debug registers through the thread state. Substrate and most
    /// Frida setups leave hardware watchpoints armed to intercept writes.
    static func hasActiveBreakpoints() -> Bool {
        #if arch(arm64)
        guard !isDebuggerAttachedAllowList() else { return false }
        let thread = pthread_mach_thread_np(pthread_self())
        var state = arm_debug_state64_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<arm_debug_state64_t>.size / MemoryLayout<natural_t>.size
        )
        let result = withUnsafeMutablePointer(to: &state) { pointer -> kern_return_t in
            pointer.withMemoryRebound(to: natural_t.self, capacity: Int(count)) { rebound in
                thread_get_state(thread, ARM_DEBUG_STATE64, rebound, &count)
            }
        }
        guard result == KERN_SUCCESS else { return false }
        return withUnsafeBytes(of: state) { raw -> Bool in
            // Skip __mdscr_el1 (last 8 bytes); any armed bvr/bcr is a hit.
            let limit = raw.count - MemoryLayout<UInt64>.size
            var index = 0
            while index + MemoryLayout<UInt64>.size <= limit {
                let word = raw.loadUnaligned(fromByteOffset: index, as: UInt64.self)
                if word != 0 { return true }
                index += MemoryLayout<UInt64>.size
            }
            return false
        }
        #else
        return false
        #endif
    }

    /// Frida and the hooking families load a dylib into the process before any
    /// Objective-C runs. The dyld list is the cheapest place to see it, and it
    /// covers files that never touch `DYLD_INSERT_LIBRARIES`.
    static func hasInjectedImages() -> Bool {
        let needles = [
            "frida", "substrate", "libhooker", "ellekit", "tweakinject",
            "/var/jb/", "dopamine", "palera1n",
        ]
        for index in 0..<_dyld_image_count() {
            guard let name = _dyld_get_image_name(index) else { continue }
            let path = String(cString: name).lowercased()
            if needles.contains(where: { path.contains($0) }) { return true }
        }
        return false
    }

    private static func isDebuggerAttachedAllowList() -> Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }

    /// A tight arithmetic loop should complete in well under a quarter second
    /// on any supported device. Debuggers that single-step inflate this by
    /// orders of magnitude. The threshold is generous to survive a busy phone.
    static func slowSingleStep() -> Bool {
        var accumulator = 0
        let start = mach_absolute_time()
        var index = 0
        while index < 20_000 {
            accumulator = (accumulator &* 31 &+ index) & 0xFFFF_FFFF
            index &+= 1
        }
        let elapsed = machToSeconds(mach_absolute_time() - start)
        return accumulator == 0x7FFF_FFFF || elapsed > 0.25
    }

    private static func machToSeconds(_ delta: UInt64) -> Double {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        let nanos = Double(delta) * Double(info.numer) / Double(info.denom)
        return nanos / 1_000_000_000
    }
}

/// Pins the first bytes of a handful of libsystem entry points.
///
/// Substrate, Substitute and Frida all install trampolines at function entry
/// unless told otherwise. The baseline is captured on first use, so the check
/// compares the process against itself instead of a build-time constant that
/// breaks on every OS update.
enum PrologueGuard {
    private static let lock = NSLock()
    private static var baseline: [String: String] = [:]
    private static let symbols = [
        "ptrace", "sysctl", "getppid", "open", "stat", "dlopen",
        "posix_spawn", "fork", "task_get_exception_ports", "csops",
        "mach_vm_region", "thread_get_state", "csops_audittoken",
    ]
    private static let sample = 24

    static func capture() {
        lock.lock()
        defer { lock.unlock() }
        guard baseline.isEmpty else { return }
        guard let handle = dlopen(nil, RTLD_NOW) else { return }
        defer { dlclose(handle) }

        for name in symbols {
            guard let symbol = dlsym(handle, name) else { continue }
            let digest = digest(pointer: symbol)
            baseline[name] = digest
        }
    }

    static func drifted() -> Bool {
        lock.lock()
        let snapshot = baseline
        lock.unlock()
        guard !snapshot.isEmpty else { return false }
        guard let handle = dlopen(nil, RTLD_NOW) else { return false }
        defer { dlclose(handle) }

        for (name, expected) in snapshot {
            guard let symbol = dlsym(handle, name) else { continue }
            if digest(pointer: symbol) != expected { return true }
        }
        return false
    }

    private static func digest(pointer: UnsafeMutableRawPointer) -> String {
        let data = Data(bytes: UnsafeRawPointer(pointer), count: sample)
        let hash = SHA256.hash(data: data)
        return hash.map { String(format: "%02x", $0) }.joined()
    }
}
