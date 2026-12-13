import Foundation
import UIKit

/// The transaction states Nexium may display for a package handed to TryStore.
/// Nexium never marks a package applied or restored without loader evidence.
enum TryStoreTransactionState: String, Codable, Equatable {
    case handedOff
    case restoreRequested
    case applied
    case restored
}

struct TryStoreTransactionReceipt: Codable, Equatable, Identifiable {
    let id: String
    let packageID: String
    let packageHash: String
    let deliveredPath: String
    let createdAt: Date
    var state: TryStoreTransactionState
}

enum TryStoreTransactionError: LocalizedError, Equatable {
    case restoreProtocolUnavailable
    case invalidReceipt
    case restoreRejected

    var errorDescription: String? {
        switch self {
        case .restoreProtocolUnavailable:
            return "TryStore no expone todavía una API de restauración para este paquete."
        case .invalidReceipt:
            return "El comprobante de TryStore no es válido o pertenece a otro paquete."
        case .restoreRejected:
            return "TryStore rechazó la solicitud de restauración."
        }
    }
}

/// Narrow integration boundary between Nexium and the real TryStore app.
///
/// Import is already supported by the existing `trystore://import` route. Restore
/// is deliberately opt-in: TryStore must publish a restore URL template through
/// the app's Info.plist before Nexium will open it. This prevents Nexium from
/// guessing a destructive URL or treating deletion of an inbox file as restore.
enum TryStoreTransactionBridge {
    private static let templateKey = "TryStoreRestoreURLTemplate"
    private static let receiptKey = "nexium.trystore.transaction.receipts.v1"

    @MainActor
    static var restoreProtocolAvailable: Bool {
        guard let template = restoreTemplate, !template.isEmpty else { return false }
        return template.contains("{packageID}") && template.contains("{transactionID}")
    }

    private static var restoreTemplate: String? {
        Bundle.main.object(forInfoDictionaryKey: templateKey) as? String
    }

    static func loadReceipts() -> [String: TryStoreTransactionReceipt] {
        guard let data = UserDefaults.standard.data(forKey: receiptKey),
              let receipts = try? JSONDecoder().decode(
                  [String: TryStoreTransactionReceipt].self,
                  from: data
              ) else {
            return [:]
        }
        return receipts
    }

    static func save(_ receipt: TryStoreTransactionReceipt) {
        var receipts = loadReceipts()
        receipts[receipt.packageID] = receipt
        guard let data = try? JSONEncoder().encode(receipts) else { return }
        UserDefaults.standard.set(data, forKey: receiptKey)
    }

    static func recordHandoff(
        packageID: String,
        packageHash: String,
        deliveredPath: String
    ) -> TryStoreTransactionReceipt {
        let receipt = TryStoreTransactionReceipt(
            id: UUID().uuidString,
            packageID: packageID,
            packageHash: packageHash.lowercased(),
            deliveredPath: deliveredPath,
            createdAt: Date(),
            state: .handedOff
        )
        save(receipt)
        return receipt
    }

    static func receipt(for packageID: String, packageHash: String) -> TryStoreTransactionReceipt? {
        let receipt = loadReceipts()[packageID]
        guard receipt?.packageHash == packageHash.lowercased() else { return nil }
        return receipt
    }

    /// Opens only a configured, documented TryStore restore route.
    @MainActor
    static func requestRestore(
        packageID: String,
        packageHash: String
    ) throws -> TryStoreTransactionReceipt {
        guard let receipt = receipt(for: packageID, packageHash: packageHash) else {
            throw TryStoreTransactionError.invalidReceipt
        }
        guard restoreProtocolAvailable, let template = restoreTemplate else {
            throw TryStoreTransactionError.restoreProtocolUnavailable
        }
        guard receipt.state == .applied || receipt.state == .handedOff else {
            throw TryStoreTransactionError.invalidReceipt
        }

        let escapedPackageID = packageID.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? packageID
        let escapedTransactionID = receipt.id.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? receipt.id
        let rawURL = template
            .replacingOccurrences(of: "{packageID}", with: escapedPackageID)
            .replacingOccurrences(of: "{transactionID}", with: escapedTransactionID)
        guard let url = URL(string: rawURL), UIApplication.shared.canOpenURL(url) else {
            throw TryStoreTransactionError.restoreProtocolUnavailable
        }

        UIApplication.shared.open(url, options: [:], completionHandler: nil)
        var requested = receipt
        requested.state = .restoreRequested
        save(requested)
        return requested
    }
}
