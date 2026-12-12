import Foundation
import Darwin

/// File access beyond the app container.
///
/// Two independent layers:
///  1. `sandbox_extension_issue_file` + consume, when the process carries the
///     entitlement a jailbreak/loader gives it;
///  2. direct container discovery under `/var/mobile/Containers`.
///
/// Both fail closed on stock iOS: every probe returns false and nothing is
/// written outside the container.
enum SandboxBridge {
    private static let lock = NSLock()
    private static var consumed: [Int64] = []

    /// `RTLD_DEFAULT` from <dlfcn.h>; the macro is not always importable.
    private static let rtldDefault = UnsafeMutableRawPointer(bitPattern: -2)

    // MARK: - Probes

    /// A single write outside the container is the only honest test. A path
    /// that merely exists proves nothing.
    static func canWriteOutsideContainer() -> Bool {
        let path = "/var/mobile/.nexium-probe-\(UUID().uuidString.prefix(8))"
        do {
            try "nexium".write(toFile: path, atomically: false, encoding: .utf8)
            try? FileManager.default.removeItem(atPath: path)
            return true
        } catch {
            return false
        }
    }

    // MARK: - Sandbox extension

    /// Issues and consumes an extension for `path`. The token is freed after
    /// consumption; the returned handle is retained for the process lifetime.
    @discardableResult
    static func extend(_ path: String, writable: Bool = true) -> Bool {
        // RTLD_DEFAULT searches every loaded image. sandbox_extension_* lives in
        // libsystem_sandbox, which is already mapped; opening a handle to the
        // main executable and closing it is the wrong lifetime to rely on.
        guard
            let issueSymbol = dlsym(rtldDefault, "sandbox_extension_issue_file"),
            let consumeSymbol = dlsym(rtldDefault, "sandbox_extension_consume")
        else {
            return false
        }

        typealias IssueFn = @convention(c) (UnsafePointer<CChar>?, UnsafePointer<CChar>?, UInt32) -> UnsafeMutablePointer<CChar>?
        typealias ConsumeFn = @convention(c) (UnsafePointer<CChar>?) -> Int64

        let issue = unsafeBitCast(issueSymbol, to: IssueFn.self)
        let consume = unsafeBitCast(consumeSymbol, to: ConsumeFn.self)

        let sandboxClass = writable ? "com.apple.app-sandbox.read-write" : "com.apple.app-sandbox.read"
        let token = sandboxClass.withCString { klass in
            path.withCString { pointer in
                issue(klass, pointer, 0)
            }
        }
        guard let token else { return false }
        defer { free(token) }

        let extensionHandle = consume(token)
        guard extensionHandle >= 0 else { return false }

        lock.lock()
        consumed.append(extensionHandle)
        lock.unlock()
        return true
    }

    // MARK: - Containers

    /// Finds a loader data container by bundle identifier fragment. Only the
    /// metadata plist is read; a stock sandbox refuses it and this returns nil.
    static func containerURL(matching needle: String) -> URL? {
        let root = URL(fileURLWithPath: "/var/mobile/Containers/Data/Application", isDirectory: true)
        guard
            let entries = try? FileManager.default.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: nil,
                options: []
            )
        else {
            return nil
        }

        let target = needle.lowercased()
        for entry in entries {
            let metadata = entry.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")
            guard
                let data = try? Data(contentsOf: metadata),
                let object = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
                let dictionary = object as? [String: Any],
                let identifier = dictionary["MCMMetadataIdentifier"] as? String
            else {
                continue
            }
            if identifier.lowercased().contains(target) {
                return entry
            }
        }
        return nil
    }

    /// TryStore ships under a handful of identifiers depending on the fork.
    static func loaderContainer() -> URL? {
        let needles = ["trystore", "3105"]
        for needle in needles {
            if let url = containerURL(matching: needle) { return url }
        }
        return nil
    }

    // MARK: - Install

    /// Copies a verified package into the loader's Documents/Inbox. The caller
    /// must have extended the sandbox first; the copy itself fails closed.
    static func install(package: URL, into container: URL) throws -> URL {
        let inbox = container.appendingPathComponent("Documents/Inbox", isDirectory: true)
        try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)

        let destination = inbox.appendingPathComponent(package.lastPathComponent)
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.copyItem(at: package, to: destination)
        return destination
    }
}
