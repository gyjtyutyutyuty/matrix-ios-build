import Darwin
import Foundation

/// Two identifier sources that outlive the ones Apple closed on 27.x.
///
/// `LastLaunchServicesMap.plist` is written by installd and pairs every
/// installed bundle id with its data container; it is a metadata map, so it
/// answers even when `container_query` refuses to enumerate and the per
/// container metadata plist is gone. The legacy installation cache carries the
/// same pairs on older builds.
enum MobileInstallationMap {
    private static let lock = NSLock()
    private static var cache: [String: String] = [:]
    private static var scannedAt = Date.distantPast
    private static let lifetime: TimeInterval = 120
    private(set) static var lastReport = "sin leer"

    private static let sources = [
        "/private/var/mobile/Library/MobileInstallation/LastLaunchServicesMap.plist",
        "/private/var/mobile/Library/MobileInstallation/MobileInstallation.plist",
        "/private/var/mobile/Library/Caches/com.apple.mobile.installation.plist",
    ]

    static func container(for bundleID: String) -> String? {
        let wanted = bundleID.lowercased()
        lock.lock()
        let fresh = Date().timeIntervalSince(scannedAt) < lifetime
        let hit = cache[wanted]
        lock.unlock()
        if fresh, let hit { return hit }
        if !fresh { refresh() }
        lock.lock()
        let value = cache[wanted]
        lock.unlock()
        return value
    }

    static func refresh() {
        var found: [String: String] = [:]
        var notes: [String] = []
        for path in sources {
            let parent = (path as NSString).deletingLastPathComponent
            let parentGrant = SandboxAccess.grant(parent)
            defer { SandboxAccess.release(parentGrant) }

            guard let data = SandboxFS.read(path, limit: 32 << 20) else {
                notes.append("\(path.split(separator: "/").last ?? "?") ilegible")
                continue
            }
            guard
                let object = try? PropertyListSerialization.propertyList(
                    from: data,
                    options: [],
                    format: nil
                )
            else {
                notes.append("\(path.split(separator: "/").last ?? "?") no es plist")
                continue
            }
            var collected: [String: String] = [:]
            harvest(object, hint: nil, into: &collected)
            for (identifier, container) in collected where found[identifier.lowercased()] == nil {
                found[identifier.lowercased()] = container
            }
            notes.append("\(path.split(separator: "/").last ?? "?") \(collected.count)")
        }

        lock.lock()
        cache = found
        scannedAt = Date()
        lastReport = "\(found.count) ids · " + notes.joined(separator: " · ")
        lock.unlock()
    }

    /// installd's maps are nested dictionaries keyed by bundle id. The bundle
    /// id is either the enclosing key or an explicit field; the container is
    /// the only value shaped like an application data path.
    private static func harvest(_ node: Any, hint: String?, into result: inout [String: String]) {
        if let dictionary = node as? [String: Any] {
            var identifier = hint
            for key in ["CFBundleIdentifier", "ApplicationIdentifier", "MCMMetadataIdentifier", "Identifier"] {
                if let value = dictionary[key] as? String, value.contains(".") {
                    identifier = value
                    break
                }
            }
            for key in ["Container", "DataContainer", "ContainerPath", "DataContainerPath", "SandboxPath"] {
                guard
                    let value = dictionary[key] as? String,
                    value.hasPrefix("/var/") || value.hasPrefix("/private/var/"),
                    value.contains("/Containers/Data/Application/"),
                    let identifier
                else { continue }
                let canonical = value.hasPrefix("/var/") ? "/private" + value : value
                result[identifier] = canonical
            }
            for (key, value) in dictionary {
                harvest(value, hint: key.contains(".") ? key : identifier, into: &result)
            }
            return
        }
        if let array = node as? [Any] {
            for value in array { harvest(value, hint: hint, into: &result) }
        }
    }
}

/// Opens another app by bundle id through LaunchServices. The panel needs the
/// game's data container to exist; a freshly installed game has none until it
/// is launched once, and that launch is the only step the user must do.
enum GameLauncher {
    private static let frameworks = [
        "/System/Library/PrivateFrameworks/MobileCoreServices.framework/MobileCoreServices",
        "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/LaunchServices",
        "/System/Library/PrivateFrameworks/CoreServices.framework/CoreServices",
    ]

    private static let loadFrameworks: Void = {
        for path in frameworks { dlopen(path, RTLD_NOW) }
    }()

    private typealias WorkspaceFunction = @convention(c) (AnyObject, Selector) -> Unmanaged<AnyObject>?
    private typealias OpenFunction = @convention(c) (AnyObject, Selector, NSString) -> Bool

    @discardableResult
    static func open(bundleID: String) -> Bool {
        _ = loadFrameworks
        guard
            let cls = NSClassFromString("LSApplicationWorkspace"),
            let workspaceMethod = class_getClassMethod(cls, NSSelectorFromString("defaultWorkspace"))
        else {
            return false
        }
        let workspaceFunction = unsafeBitCast(
            method_getImplementation(workspaceMethod),
            to: WorkspaceFunction.self
        )
        guard let workspace = workspaceFunction(cls as AnyObject, NSSelectorFromString("defaultWorkspace"))?
            .takeUnretainedValue() as? NSObject else {
            return false
        }
        let selector = NSSelectorFromString("openApplicationWithBundleID:")
        guard let method = class_getInstanceMethod(type(of: workspace), selector) else { return false }
        let openFunction = unsafeBitCast(method_getImplementation(method), to: OpenFunction.self)
        let opened = openFunction(workspace, selector, bundleID as NSString)
        Diagnostics.log(.sandbox, "abrir \(bundleID) → \(opened ? "sí" : "no")")
        return opened
    }
}
