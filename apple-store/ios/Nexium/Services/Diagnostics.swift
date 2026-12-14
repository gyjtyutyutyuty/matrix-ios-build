import Foundation
import os
import UIKit

/// Ring-buffer log for the two things that actually go wrong on a phone:
/// feed requests and sandbox grants. Stored in UserDefaults so a user can read
/// it from Ajustes without Xcode, and capped so it can never grow without end.
enum Diagnostics {
    enum Category: String, CaseIterable, Identifiable {
        case feed
        case sandbox
        case license
        case patch
        case app

        var id: String { rawValue }

        var title: String {
            switch self {
            case .feed: return "Feed"
            case .sandbox: return "Sandbox"
            case .license: return "Key"
            case .patch: return "Parches"
            case .app: return "App"
            }
        }

        var symbol: String {
            switch self {
            case .feed: return "antenna.radiowaves.left.and.right"
            case .sandbox: return "lock.open.trianglebadge.exclamationmark"
            case .license: return "key.horizontal.fill"
            case .patch: return "bolt.shield.fill"
            case .app: return "app.badge"
            }
        }
    }

    struct Entry: Identifiable, Codable, Equatable {
        let id: UUID
        let date: Date
        let category: String
        let message: String

        var kind: Category { Category(rawValue: category) ?? .app }
    }

    static let changed = Notification.Name("nexium.diagnostics.changed")

    private static let storageKey = "nexium.diagnostics.v1"
    private static let limit = 300
    private static let lock = NSLock()
    private static let logger = Logger(subsystem: "com.nexium.external", category: "diagnostics")

    // MARK: - Write

    static func log(_ category: Category, _ message: String) {
        let clean = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }

        logger.log(level: .default, "[\(category.rawValue, privacy: .public)] \(clean, privacy: .public)")

        let message = String(clean.prefix(600))

        lock.lock()
        var items = loadUnlocked()
        // Repeated probe taps used to flood the ring with identical lines.
        // Keep one, but never merge two different failures.
        if let first = items.first,
           first.category == category.rawValue,
           first.message == message,
           Date().timeIntervalSince(first.date) < 4 {
            lock.unlock()
            return
        }
        items.insert(
            Entry(id: UUID(), date: Date(), category: category.rawValue, message: message),
            at: 0
        )
        if items.count > limit {
            items.removeLast(items.count - limit)
        }
        saveUnlocked(items)
        lock.unlock()

        NotificationCenter.default.post(name: changed, object: nil)
    }

    // MARK: - Read

    static var entries: [Entry] {
        lock.lock()
        defer { lock.unlock() }
        return loadUnlocked()
    }

    static func entries(_ category: Category) -> [Entry] {
        entries.filter { $0.category == category.rawValue }
    }

    static var lastError: Entry? {
        entries.first { $0.category == Category.feed.rawValue || $0.category == Category.sandbox.rawValue }
    }

    static var text: String {
        let formatter = ISO8601DateFormatter()
        return entries
            .map { "\(formatter.string(from: $0.date)) [\($0.category)] \($0.message)" }
            .joined(separator: "\n")
    }

    static func clear() {
        lock.lock()
        UserDefaults.standard.removeObject(forKey: storageKey)
        lock.unlock()
        NotificationCenter.default.post(name: changed, object: nil)
    }

    /// Called once at launch: marks the boundary between sessions so an old
    /// crash is not confused with today's behaviour.
    static func markLaunch() {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        log(.app, "Inicio · build \(version)(\(build)) · iOS \(UIDevice.current.systemVersion)")
    }

    // MARK: - Storage

    private static func loadUnlocked() -> [Entry] {
        guard
            let data = UserDefaults.standard.data(forKey: storageKey),
            let items = try? JSONDecoder().decode([Entry].self, from: data)
        else {
            return []
        }
        return items
    }

    private static func saveUnlocked(_ items: [Entry]) {
        guard let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }
}

