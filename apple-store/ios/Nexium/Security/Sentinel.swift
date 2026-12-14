import Darwin
import Foundation
import MachO

/// Second line of runtime inspection, independent from `AntiDebug`.
///
/// `AntiDebug` looks at the process the way a developer would (P_TRACED, debug
/// registers, libc prologues). This one looks at the way an instrumentation
/// framework does: the code-signing status word, the task's exception ports,
/// and the page protections on our own text. Frida and lldb both leave a
/// footprint in at least one of the three.
enum Sentinel {
    struct Finding {
        let code: String
        let weight: Int
        let detail: String
    }

    private static let lock = NSLock()
    private static var lastIntrusion: Date?
    private static var timer: Timer?

    // MARK: - Signals

    static func findings() -> [Finding] {
        var found: [Finding] = []

        if isCodesignDebugged() {
            found.append(Finding(code: "rt.csops", weight: 45, detail: "CS_DEBUGGED set"))
        }
        if hasBreakpointPort() {
            found.append(Finding(code: "rt.excport", weight: 50, detail: "breakpoint exception port owned"))
        }
        if textIsWritable() {
            found.append(Finding(code: "rt.text", weight: 40, detail: "__TEXT page is writable"))
        }
        if let raw = getenv("FRIDA_SCRIPT"), strlen(raw) > 0 {
            found.append(Finding(code: "rt.frida.env", weight: 55, detail: "FRIDA_SCRIPT present"))
        }
        if recentlyIntruded() {
            found.append(Finding(code: "rt.watchdog", weight: 45, detail: "intrusion seen by watchdog"))
        }
        return found
    }

    /// Keeps looking after launch. A debugger that attaches once the panel is
    /// already open is the realistic attack on a running process; a launch-only
    /// check misses it.
    static func start() {
        DispatchQueue.main.async {
            guard timer == nil else { return }
            timer = Timer.scheduledTimer(withTimeInterval: 37, repeats: true) { _ in
                if isCodesignDebugged() || hasBreakpointPort() || textIsWritable() {
                    lock.lock()
                    lastIntrusion = Date()
                    lock.unlock()
                    Diagnostics.log(.license, "watchdog: instrumentación detectada")
                }
            }
        }
    }

    static func stop() {
        timer?.invalidate()
        timer = nil
    }

    // MARK: - Checks

    /// `csops(getpid(), CS_OPS_STATUS)` is the kernel's own opinion about the
    /// process. Reading it through `dlsym` keeps the symbol out of the import
    /// table, where an analyst would look first.
    private static func isCodesignDebugged() -> Bool {
        guard let handle = dlopen(nil, RTLD_NOW) else { return false }
        defer { dlclose(handle) }
        guard let symbol = dlsym(handle, "csops") else { return false }
        typealias CsopsFn = @convention(c) (pid_t, UInt32, UnsafeMutableRawPointer?, Int) -> Int32
        let call = unsafeBitCast(symbol, to: CsopsFn.self)

        var status: UInt32 = 0
        let result = withUnsafeMutablePointer(to: &status) { pointer -> Int32 in
            call(getpid(), 0 /* CS_OPS_STATUS */, UnsafeMutableRawPointer(pointer), MemoryLayout<UInt32>.size)
        }
        guard result == 0 else { return false }
        return (status & 0x1000_0000 /* CS_DEBUGGED */) != 0
    }

    /// A debugger that wants first crack at exceptions installs a task-level
    /// port before the app runs. Nothing in this app does.
    private static func hasBreakpointPort() -> Bool {
        var masks = [exception_mask_t](repeating: 0, count: 8)
        var ports = [mach_port_t](repeating: 0, count: 8)
        var behaviors = [exception_behavior_t](repeating: 0, count: 8)
        var flavors = [thread_state_flavor_t](repeating: 0, count: 8)
        var count: mach_msg_type_number_t = 8

        let result = masks.withUnsafeMutableBufferPointer { maskBuffer in
            ports.withUnsafeMutableBufferPointer { portBuffer in
                behaviors.withUnsafeMutableBufferPointer { behaviorBuffer in
                    flavors.withUnsafeMutableBufferPointer { flavorBuffer in
                        task_get_exception_ports(
                            mach_task_self_,
                            exception_mask_t(EXC_MASK_BREAKPOINT),
                            maskBuffer.baseAddress,
                            portBuffer.baseAddress,
                            behaviorBuffer.baseAddress,
                            flavorBuffer.baseAddress,
                            &count
                        )
                    }
                }
            }
        }
        guard result == KERN_SUCCESS, count > 0 else { return false }
        return ports.prefix(Int(count)).contains { $0 != 0 }
    }

    /// A binary whose `__TEXT` segment is linked writable has been rebuilt by
    /// hand. Cheap to read, and it removes the "just relink it rwx" shortcut.
    private static func textIsWritable() -> Bool {
        guard let header = _dyld_get_image_header(0) else { return false }
        guard header.pointee.magic == 0xFEED_FACF else { return false }

        let base = UnsafeRawPointer(header)
        var cursor = base.advanced(by: MemoryLayout<mach_header_64>.size)
        let segmentSize = MemoryLayout<segment_command_64>.size

        for _ in 0..<Int(header.pointee.ncmds) {
            let command = cursor.loadUnaligned(as: load_command.self)
            if command.cmd == UInt32(LC_SEGMENT_64), command.cmdsize >= UInt32(segmentSize) {
                let segment = cursor.loadUnaligned(as: segment_command_64.self)
                if fieldName(segment.segname) == "__TEXT" {
                    return (segment.initprot & VM_PROT_WRITE) != 0
                }
            }
            cursor = cursor.advanced(by: Int(command.cmdsize))
        }
        return false
    }

    private static func fieldName<T>(_ tuple: T) -> String {
        withUnsafeBytes(of: tuple) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
    }

    private static func recentlyIntruded() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let lastIntrusion else { return false }
        return Date().timeIntervalSince(lastIntrusion) < 600
    }
}
