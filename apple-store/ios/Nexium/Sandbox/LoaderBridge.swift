import Foundation
import UIKit

/// Handing a package to an installed loader.
enum LoaderBridge {
    /// Tried in order when deciding what to display.
    static let candidates = ["trystore", "trollstore", "apple-magnifier"]

    @MainActor
    static func isInstalled(_ scheme: String) -> Bool {
        guard let url = URL(string: "\(scheme)://") else { return false }
        return UIApplication.shared.canOpenURL(url)
    }

    @MainActor
    static func detectedScheme() -> String? {
        candidates.first { isInstalled($0) }
    }

    /// Only TryStore documents a file-import route. TrollStore's magnifier
    /// scheme opens the app, not an inbox, so it is not used for hand-off.
    @MainActor
    static func handoffScheme() -> String? {
        isInstalled("trystore") ? "trystore" : nil
    }

    @MainActor
    static func openImport(file: URL, scheme: String) -> Bool {
        var components = URLComponents()
        components.scheme = scheme
        components.host = "import"
        components.queryItems = [URLQueryItem(name: "path", value: file.path)]
        guard let url = components.url, UIApplication.shared.canOpenURL(url) else { return false }
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
        return true
    }
}
