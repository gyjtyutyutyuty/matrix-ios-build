import Foundation
import CryptoKit

struct PatchLibraryItem: Identifiable {
    let summary: PatchPackageSummary
    var project: PatchProject?
    var contentKey: Data?
    var packageURL: URL

    var id: UUID { summary.packageID }
    var isLocked: Bool { project == nil }
    var workspaceURL: URL? {
        PatchWorkspaceService.workspaceURL(projectID: id)
    }
}

struct PatchPasswordRequest: Identifiable {
    let summary: PatchPackageSummary
    var id: UUID { summary.packageID }
}

enum PatchProjectLibrary {
    private static let bundledProjectIDs: [String: UUID] = [
        "HOLO AZUL": UUID(uuidString: "8742E495-2F13-427A-9C3F-28C1FDE4E9D6")!,
        "HOLO BLANCO CELESTE": UUID(uuidString: "EAFC5D1B-C885-4977-90D5-CFEFAD40A6BC")!,
        "HOLO PERSONAJE AMARILLO": UUID(uuidString: "AA45FB32-DAC6-46F6-960C-BEDA5F09569A")!,
        "HOLO PERSONAJES": UUID(uuidString: "06FBFBFD-D6AD-42B6-93C4-1B5692B1F0DD")!,
        "HOLO RAIMBOW": UUID(uuidString: "08C4588A-328F-4E55-AB38-68F40C15EB95")!,
        "HOLO RAIMBOW V2": UUID(uuidString: "B3A5D3D3-FFBD-4F2C-9632-93614F273ED7")!,
        "HOLO VERDE": UUID(uuidString: "79D24045-106A-4AF8-84D2-D7B9827CEAE5")!,
        "AVATAR TXT": UUID(uuidString: "990DA34E-EE4A-4F4F-97D8-82FC83E56ADE")!,
        "PECHO": UUID(uuidString: "04E9F6A5-509A-4DFD-AA20-4AD0BC04A81F")!,
        "CUELLO AIM": UUID(uuidString: "6D7135EA-DCFD-4CD0-9C3F-F1A1CE1DC4B2")!,
        "DRAG": UUID(uuidString: "D99D5594-078E-4081-93F4-F865DED971B0")!,
        "CUELLO BALAS MAGICAS": UUID(uuidString: "13466D90-C929-4B72-8453-E577EE86C3B5")!,
        "CUELLO OB55": UUID(uuidString: "C449A289-0515-454C-BD1C-964FBC0B3B1A")!,
        "PECHO ACTUALIZADO": UUID(uuidString: "18A89847-6FF6-4897-BF3B-5C240F36D433")!,
        "PECHO SIN CABEZA": UUID(uuidString: "01FEC422-FCDD-429C-BB09-EF491AEFB9D1")!,
        "By GueboXit EFECT": UUID(uuidString: "539A77BD-9C18-4FBE-B1EC-22322554C66E")!,
        "Sangrienta By GueboXit": UUID(uuidString: "F2AA0886-67C4-43EC-99DB-23757157B8DC")!,
        "calabaza By GueboXit2": UUID(uuidString: "0D447309-891F-4EC1-BC37-2C3CCCE1585E")!,
        "Smoke Nebula": UUID(uuidString: "468A6B1A-E6CC-48BD-A6C3-5BE17BAEEE4C")!,
        "CARABELA By GueboXit": UUID(uuidString: "62D7A2B3-A565-45B7-8210-03DC05ED6812")!
    ]
    private static let supportedPackageExtensions: Set<String> = ["trystore", "3105"]
    private static let bundledProjectNames: Set<String> = [
        "HOLO AZUL", "HOLO BLANCO CELESTE", "HOLO PERSONAJE AMARILLO", "HOLO PERSONAJES",
        "HOLO RAIMBOW", "HOLO RAIMBOW V2", "HOLO VERDE", "AVATAR TXT",
        "PECHO", "CUELLO AIM", "DRAG", "CUELLO BALAS MAGICAS",
        "CUELLO OB55", "PECHO ACTUALIZADO", "PECHO SIN CABEZA",
        "By GueboXit EFECT", "Sangrienta By GueboXit", "calabaza By GueboXit2",
        "Smoke Nebula", "CARABELA By GueboXit"
    ]
    /// Payload fingerprints for the canonical packages. They are not secret:
    /// they let a device refuse a local package whose rules were swapped or
    /// edited, even before the signed feed has a chance to repair it. A feed
    /// install overwrites the stored fingerprint with the payload it delivered.
    private static let bundledPayloadFingerprints: [UUID: String] = [
        UUID(uuidString: "8742E495-2F13-427A-9C3F-28C1FDE4E9D6")!: "ea9611a9bc04daec105392d21d490677cc863cb2e16a5c99df08b1362fdd7f16",
        UUID(uuidString: "EAFC5D1B-C885-4977-90D5-CFEFAD40A6BC")!: "68191188eb4560fb90794c21bb26f979429bc002c9ffbd87e2e58631b6768ec2",
        UUID(uuidString: "AA45FB32-DAC6-46F6-960C-BEDA5F09569A")!: "98755e8425ce070f7a8e80c2bde001c5fb5f3d6906ac1ab4dd18826ce64dd213",
        UUID(uuidString: "06FBFBFD-D6AD-42B6-93C4-1B5692B1F0DD")!: "024ce2fa1f8266f80c1e0b3e9edec89ee1c83a0c339311c7b8f2c143bb961b76",
        UUID(uuidString: "08C4588A-328F-4E55-AB38-68F40C15EB95")!: "099749fb5350419065025149e1741b2c28f7d28e177dc0b5e28a5d4158ab012f",
        UUID(uuidString: "B3A5D3D3-FFBD-4F2C-9632-93614F273ED7")!: "f711c70f5886cc6b6bb46e03c1751ff82cc50a4dbea42399780d72fde66a3dca",
        UUID(uuidString: "79D24045-106A-4AF8-84D2-D7B9827CEAE5")!: "fb99bce9c34b03a05f0f762c9c7dd1de47d6dd1b665a82362fe82026a314ee73",
        UUID(uuidString: "990DA34E-EE4A-4F4F-97D8-82FC83E56ADE")!: "5fc46f4c1f00d69be647c9e11ad75747268ae49fab41c618e85b63c4623e0fcd",
        UUID(uuidString: "04E9F6A5-509A-4DFD-AA20-4AD0BC04A81F")!: "a3d736bacbf0aaef26b79e86eb3d133df3819428d4c5b9674a8c9dd18849a3ec",
        UUID(uuidString: "6D7135EA-DCFD-4CD0-9C3F-F1A1CE1DC4B2")!: "bdeeb82d5e52922c6aba09b12edc9fa8142080225459a505fe99d0276d722902",
        UUID(uuidString: "D99D5594-078E-4081-93F4-F865DED971B0")!: "5f0d2210a680a3f18adc046d7fb25760c2f01b1b39b01fc0c214d8f1086ef75b",
        UUID(uuidString: "13466D90-C929-4B72-8453-E577EE86C3B5")!: "d4b9140b4bc9d6bd4399d991145551edd1a17c114b79bb2a6db62f6758ee08f0",
        UUID(uuidString: "C449A289-0515-454C-BD1C-964FBC0B3B1A")!: "f11e3ffe12aab8e8b80ced7458f097f2119fec736c4599835c28c56ac6a5b495",
        UUID(uuidString: "18A89847-6FF6-4897-BF3B-5C240F36D433")!: "ec34abe08acd6cf3c67e8fef7fbbb5cd8e03509a06484eea33298ede582094e4",
        UUID(uuidString: "01FEC422-FCDD-429C-BB09-EF491AEFB9D1")!: "c925404a0e2fa684e78ef3d255cdca0a44c8c0bf8170e6bb44524ee9e4fe822b",
        UUID(uuidString: "539A77BD-9C18-4FBE-B1EC-22322554C66E")!: "edafa035ff3462eb92eab071ce6ed00fcbb2313aa950c780ad63345398a71a82",
        UUID(uuidString: "F2AA0886-67C4-43EC-99DB-23757157B8DC")!: "bef86af1ac0a8c2c4e5cb753474d6c28df74ed5f26f20a01efdfd1fe83ea333b",
        UUID(uuidString: "0D447309-891F-4EC1-BC37-2C3CCCE1585E")!: "16542e350491d72546a64a79f91a26d0d87662cf857d3de6e704dc6f2e524a57",
        UUID(uuidString: "468A6B1A-E6CC-48BD-A6C3-5BE17BAEEE4C")!: "23a78152f769aaad7d2fdddc628f62d736c702e4048473b4ad1bd267d93ace2a",
        UUID(uuidString: "62D7A2B3-A565-45B7-8210-03DC05ED6812")!: "823458eb2377caedbb337cfce0562c14b1abbfcb6cba43eba0986d8a1de5206b"
    ]

    private static let canonicalBundledPackageFilenames: [UUID: String] = [
        UUID(uuidString: "8742E495-2F13-427A-9C3F-28C1FDE4E9D6")!: "HOLO AZUL.TRYSTORE",
        UUID(uuidString: "EAFC5D1B-C885-4977-90D5-CFEFAD40A6BC")!: "HOLO BLANCO CELESTE.TRYSTORE",
        UUID(uuidString: "AA45FB32-DAC6-46F6-960C-BEDA5F09569A")!: "HOLO PERSONAJE AMARILLO.TRYSTORE",
        UUID(uuidString: "06FBFBFD-D6AD-42B6-93C4-1B5692B1F0DD")!: "HOLO PERSONAJES.TRYSTORE",
        UUID(uuidString: "08C4588A-328F-4E55-AB38-68F40C15EB95")!: "HOLO RAIMBOW.TRYSTORE",
        UUID(uuidString: "B3A5D3D3-FFBD-4F2C-9632-93614F273ED7")!: "HOLO RAIMBOW V2.TRYSTORE",
        UUID(uuidString: "79D24045-106A-4AF8-84D2-D7B9827CEAE5")!: "HOLO VERDE.TRYSTORE",
        UUID(uuidString: "990DA34E-EE4A-4F4F-97D8-82FC83E56ADE")!: "AVATAR TXT.TRYSTORE",
        UUID(uuidString: "04E9F6A5-509A-4DFD-AA20-4AD0BC04A81F")!: "PECHO.TRYSTORE",
        UUID(uuidString: "6D7135EA-DCFD-4CD0-9C3F-F1A1CE1DC4B2")!: "CUELLO AIM.TRYSTORE",
        UUID(uuidString: "D99D5594-078E-4081-93F4-F865DED971B0")!: "DRAG.TRYSTORE",
        UUID(uuidString: "13466D90-C929-4B72-8453-E577EE86C3B5")!: "CUELLO BALAS MAGICAS.TRYSTORE",
        UUID(uuidString: "C449A289-0515-454C-BD1C-964FBC0B3B1A")!: "CUELLO OB55.TRYSTORE",
        UUID(uuidString: "18A89847-6FF6-4897-BF3B-5C240F36D433")!: "PECHO ACTUALIZADO.TRYSTORE",
        UUID(uuidString: "01FEC422-FCDD-429C-BB09-EF491AEFB9D1")!: "PECHO SIN CABEZA.TRYSTORE",
        UUID(uuidString: "539A77BD-9C18-4FBE-B1EC-22322554C66E")!: "By GueboXit EFECT.TRYSTORE",
        UUID(uuidString: "F2AA0886-67C4-43EC-99DB-23757157B8DC")!: "Sangrienta By GueboXit.TRYSTORE",
        UUID(uuidString: "0D447309-891F-4EC1-BC37-2C3CCCE1585E")!: "calabaza By GueboXit2.TRYSTORE",
        UUID(uuidString: "468A6B1A-E6CC-48BD-A6C3-5BE17BAEEE4C")!: "Smoke Nebula.TRYSTORE",
        UUID(uuidString: "62D7A2B3-A565-45B7-8210-03DC05ED6812")!: "CARABELA By GueboXit.TRYSTORE"
    ]

    /// Shader packages keep their signed package identity, but the authored
    /// names carry a redundant credit that should not appear in the UI.
    private static let shaderDisplayTitles: [String: String] = [
        "By GueboXit EFECT": "EFECT",
        "Sangrienta By GueboXit": "Sangrienta",
        "calabaza By GueboXit2": "calabaza",
        "CARABELA By GueboXit": "CARABELA"
    ]

    static func displayTitle(for projectName: String) -> String {
        shaderDisplayTitles[projectName] ?? projectName
    }

    static func remoteFeedIdentityMatches(
        expectedManifestName: String,
        fileName: String,
        actualProjectName: String
    ) -> Bool {
        if projectNameMatches(expected: expectedManifestName, actual: actualProjectName) {
            return true
        }
        let fileStem = URL(fileURLWithPath: fileName).deletingPathExtension().lastPathComponent
        return projectNameMatches(expected: expectedManifestName, actual: fileStem)
    }

    /// The public feed ships canonical schema-2 packages with inline content
    /// keys. No licence, bundle key, or schema-9 migration path is involved.
    private static func decodeRemoteFeedPackage(
        _ sourceData: Data
    ) throws -> (data: Data, decoded: DecodedPatchPackage) {
        let summary = try PatchPackageCodec.inspect(sourceData)
        guard summary.schemaVersion == PatchPackageCodec.latestSchemaVersion,
              !summary.isPasswordProtected else {
            throw PatchPackageError.invalidPasswordOrCorruptedPackage
        }
        let decoded = try PatchPackageCodec.decode(sourceData, password: nil)
        return (sourceData, decoded)
    }

    static func isBundledProject(_ project: PatchProject) -> Bool {
        bundledProjectNames.contains(project.name)
    }

    static func projectNameMatches(expected: String, actual: String) -> Bool {
        let expectedKey = normalizedProjectName(expected)
        let actualKey = normalizedProjectName(actual)
        if expectedKey == actualKey { return true }
        return (expectedKey == "trystore" && actualKey == "balasmagicas")
            || (expectedKey == "exclusivoazul" && actualKey == "hologramaarmas")
            || (expectedKey == "hologramaexclusivoverde" && actualKey == "hologramaexclusivo")
            || (expectedKey == "hologramaexclusivorosado" && actualKey == "hologramaexclusivo")
            || (expectedKey == "pecho3105" && actualKey == "aimbotpecho")
            || (expectedKey == "cuello3105" && actualKey == "aimbotpecho")
    }

    private static func normalizedProjectName(_ value: String) -> String {
        value.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    static func removeBundledPackage(named projectName: String, fileManager: FileManager = .default) {
        guard let root = try? packageRootURL(fileManager: fileManager) else { return }
        for extensionName in ["TRYSTORE", "3105"] {
            let destination = root.appendingPathComponent("\(projectName).\(extensionName)")
            try? fileManager.removeItem(at: destination)
        }
    }

    static func installBundledPackageIfNeeded(
        resourceName: String,
        projectName: String? = nil,
        password: String? = "nmkiosvn",
        bundle: Bundle = .main,
        fileManager: FileManager = .default
    ) {
          guard let asset = NSDataAsset(name: resourceName, bundle: bundle),
              let sourceData = try? Data(asset.data),
              let sourceSummary = try? PatchPackageCodec.inspect(sourceData),
              let root = try? packageRootURL(fileManager: fileManager) else { return }

        let packageName = projectName ?? resourceName
        let destination = root.appendingPathComponent("\(packageName).TRYSTORE")
        if fileManager.fileExists(atPath: destination.path) {
            if let existingData = try? readPackage(at: destination),
               let existingSummary = try? PatchPackageCodec.inspect(existingData),
               existingSummary.isPasswordProtected,
               let keyResult = try? PatchKeyStore.load(for: existingSummary),
               let existingDecoded = try? PatchPackageCodec.decode(existingData, contentKey: keyResult),
               existingDecoded.project.name == packageName {
                if let expectedID = bundledProjectIDs[packageName], existingDecoded.project.id != expectedID {
                    try? PatchKeyStore.delete(for: existingSummary)
                    try? PatchWorkspaceService.deleteWorkspace(
                        projectID: existingDecoded.project.id,
                        fileManager: fileManager
                    )
                    try? fileManager.removeItem(at: destination)
                } else {
                    if isBundledProject(existingDecoded.project) {
                        try? PatchWorkspaceService.deleteWorkspace(
                            projectID: existingDecoded.project.id,
                            fileManager: fileManager
                        )
                    }
                    return
                }
            }
            try? fileManager.removeItem(at: destination)
        }

        let decoded: DecodedPatchPackage?
        if let current = try? PatchPackageCodec.decode(sourceData, password: password) {
            decoded = current
        } else if password != "YaBao",
                  let legacy = try? PatchPackageCodec.decode(sourceData, password: "YaBao") {
            decoded = legacy
        } else if !sourceSummary.isPasswordProtected,
                  let unprotected = try? PatchPackageCodec.decode(sourceData, password: nil) {
            decoded = unprotected
        } else {
            decoded = nil
        }
        guard let decoded else { return }

        var normalizedProject = decoded.project
        normalizedProject.name = packageName
        if let bundledProjectID = bundledProjectIDs[packageName] {
            normalizedProject.id = bundledProjectID
        }
        guard let encoded = try? PatchPackageCodec.encodeNew(
            project: normalizedProject,
            password: password
        ), let summary = try? PatchPackageCodec.inspect(encoded.data) else { return }

        do {
            try PatchKeyStore.store(encoded.contentKey, for: summary)
            let savedURL = try save(
                data: encoded.data,
                projectName: packageName,
                fileManager: fileManager
            )
            try installDeliveredPackage(
                data: encoded.data,
                decoded: DecodedPatchPackage(project: normalizedProject, contentKey: encoded.contentKey),
                summary: summary,
                existingURL: savedURL,
                createWorkspace: false,
                fileManager: fileManager
            )
            if savedURL != destination {
                try? fileManager.moveItem(at: savedURL, to: destination)
            }
        } catch {
            log("patch: bundled package unavailable")
        }
    }

    @discardableResult
    static func installBundledPackageDataIfNeeded(
        _ sourceData: Data,
        projectName: String,
        password: String? = nil,
        fileManager: FileManager = .default
    ) -> Bool {
        guard let source = try? PatchPackageCodec.decodeBundledResource(sourceData) else {
            log("patch: bundled package decode failed: \(projectName)")
            return false
        }
        guard projectNameMatches(expected: projectName, actual: source.decoded.project.name) else {
            log("patch: bundled package identity mismatch: expected \(projectName), payload \(source.decoded.project.name)")
            return false
        }
        guard let root = try? packageRootURL(fileManager: fileManager) else {
            log("patch: bundled package storage unavailable: \(projectName)")
            return false
        }

        let destination = root.appendingPathComponent("\(projectName).TRYSTORE")
        let sourceRevision = SHA256.hash(data: sourceData)
            .map { String(format: "%02x", $0) }
            .joined()
        let revisionKey = "patch.bundledPackageRevision.\(normalizedProjectName(projectName))"
        if fileManager.fileExists(atPath: destination.path) {
            if let existingData = try? readPackage(at: destination),
               let existingSummary = try? PatchPackageCodec.inspect(existingData),
               let key = try? PatchKeyStore.load(for: existingSummary),
               let existingDecoded = try? PatchPackageCodec.decode(existingData, contentKey: key),
               existingDecoded.project.name == projectName {
                let expectedID = bundledProjectIDs[projectName] ?? source.decoded.project.id
                if existingDecoded.project.id == expectedID,
                   UserDefaults.standard.string(forKey: revisionKey) == sourceRevision {
                    return true
                }
                try? PatchKeyStore.delete(for: existingSummary)
                try? PatchWorkspaceService.deleteWorkspace(
                    projectID: existingDecoded.project.id,
                    fileManager: fileManager
                )
            }
            if fileManager.fileExists(atPath: destination.path) {
                try? fileManager.removeItem(at: destination)
            }
        }

        do {
            var normalizedProject = source.decoded.project
            normalizedProject.name = projectName
            if let bundledProjectID = bundledProjectIDs[projectName] {
                normalizedProject.id = bundledProjectID
            }
            let normalizedData = try PatchPackageCodec.encodeNew(
                project: normalizedProject,
                password: password
            )
            let normalizedSummary = try PatchPackageCodec.inspect(normalizedData.data)
            try PatchKeyStore.store(normalizedData.contentKey, for: normalizedSummary)
            try installDeliveredPackage(
                data: normalizedData.data,
                decoded: DecodedPatchPackage(project: normalizedProject, contentKey: normalizedData.contentKey),
                summary: normalizedSummary,
                existingURL: nil,
                createWorkspace: false,
                fileManager: fileManager
            )
            UserDefaults.standard.set(sourceRevision, forKey: revisionKey)
            log("patch: installed IPA-bundled snapshot: \(projectName)")
            return true
        } catch {
            log("patch: bundled file install failed: \(projectName) — \(error)")
            return false
        }
    }

    @discardableResult
    static func installRemoteFeedPackageIfNeeded(
        _ sourceData: Data,
        resourceName: String,
        projectName: String,
        manifestName: String,
        fileManager: FileManager = .default
    ) -> Bool {
        do {
            let expectedID = canonicalBundledPackageFilenames.first {
                let stem = URL(fileURLWithPath: $0.value)
                    .deletingPathExtension()
                    .lastPathComponent
                return normalizedProjectName(stem) == normalizedProjectName(projectName)
            }?.key
            guard let expectedID else { return false }

            let feedPackage = try decodeRemoteFeedPackage(sourceData).decoded
            guard remoteFeedIdentityMatches(
                expectedManifestName: manifestName,
                fileName: resourceName,
                actualProjectName: feedPackage.project.name
            ) else {
                log("patch: remote package identity mismatch: \(resourceName)")
                return false
            }

            guard let root = try? packageRootURL(fileManager: fileManager) else { return false }
            let canonicalFilename = canonicalBundledPackageFilenames[expectedID] ?? "\(projectName).TRYSTORE"
            let destination = root.appendingPathComponent(canonicalFilename)

            var normalizedProject = feedPackage.project
            normalizedProject.name = projectName
            normalizedProject.id = expectedID
            let feedFingerprint = projectPayloadFingerprint(normalizedProject)
            if let existingData = try? readPackage(at: destination),
               let existingSummary = try? PatchPackageCodec.inspect(existingData),
               existingSummary.packageID == expectedID,
               !existingSummary.isPasswordProtected,
               let existingPackage = try? PatchPackageCodec.decode(existingData, password: nil),
               projectPayloadFingerprint(existingPackage.project) == feedFingerprint {
                UserDefaults.standard.set(
                    hexString(feedFingerprint),
                    forKey: trustedPayloadKey(expectedID)
                )
                removeDuplicatePackages(
                    packageID: expectedID,
                    keeping: destination,
                    in: root,
                    fileManager: fileManager
                )
                return true
            }

            let encoded = try PatchPackageCodec.encodeNew(project: normalizedProject, password: nil)
            let summary = try PatchPackageCodec.inspect(encoded.data)
            guard summary.packageID == expectedID, !summary.isPasswordProtected else { return false }
            if let existingSummary = try? PatchPackageCodec.inspect(readPackage(at: destination)) {
                try? PatchKeyStore.delete(for: existingSummary)
            }
            try installDeliveredPackage(
                data: encoded.data,
                decoded: DecodedPatchPackage(project: normalizedProject, contentKey: encoded.contentKey),
                summary: summary,
                existingURL: destination,
                createWorkspace: false,
                fileManager: fileManager
            )
            UserDefaults.standard.set(
                hexString(projectPayloadFingerprint(normalizedProject)),
                forKey: trustedPayloadKey(expectedID)
            )
            removeDuplicatePackages(
                packageID: expectedID,
                keeping: destination,
                in: root,
                fileManager: fileManager
            )
            log("patch: installed public feed package: \(projectName)")
            return true
        } catch {
            log("patch: remote package install failed: \(resourceName) — \(error)")
            return false
        }
    }

    static func packageRootURL(fileManager: FileManager = .default) throws -> URL {
        let base = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let root = base.appendingPathComponent("PatchProjects", isDirectory: true)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    static func backupRootURL(fileManager: FileManager = .default) throws -> URL {
        let root = try packageRootURL(fileManager: fileManager)
            .appendingPathComponent("Backups", isDirectory: true)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    static func load(fileManager: FileManager = .default) -> [PatchLibraryItem] {
        guard let root = try? packageRootURL(fileManager: fileManager),
              let urls = try? fileManager.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
                options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants]
              ) else { return [] }

        var byID: [UUID: PatchLibraryItem] = [:]
        var duplicateIDs = Set<UUID>()
        var canonicalSelectedIDs = Set<UUID>()
        for url in urls where supportedPackageExtensions.contains(url.pathExtension.lowercased()) {
            do {
                let data = try readPackage(at: url)
                let summary = try PatchPackageCodec.inspect(data)
                let decoded: DecodedPatchPackage?
                if let contentKey = try PatchKeyStore.load(for: summary) {
                    decoded = try PatchPackageCodec.decode(data, contentKey: contentKey)
                } else if summary.isPasswordProtected {
                    decoded = nil
                } else {
                    decoded = try PatchPackageCodec.decode(data, password: nil)
                }
                var item = PatchLibraryItem(
                    summary: summary,
                    project: decoded?.project,
                    contentKey: decoded?.contentKey,
                    packageURL: url
                )
                if let project = item.project,
                   let trusted = trustedPayloadFingerprint(for: summary.packageID),
                   trusted != projectPayloadFingerprint(project) {
                    log("patch: refusing package with modified payload \(url.lastPathComponent); restore-only until the feed repairs it")
                    item.project = nil
                    item.contentKey = nil
                }
                if let canonicalFilename = canonicalBundledPackageFilenames[summary.packageID],
                   canonicalFilename.caseInsensitiveCompare(url.lastPathComponent) == .orderedSame,
                   item.project != nil {
                    if let previous = byID[summary.packageID],
                       previous.packageURL != item.packageURL {
                        log("patch: selected bundled package \(canonicalFilename) over legacy duplicate \(previous.packageURL.lastPathComponent)")
                    }
                    byID[summary.packageID] = item
                    duplicateIDs.remove(summary.packageID)
                    canonicalSelectedIDs.insert(summary.packageID)
                    continue
                }
                if canonicalSelectedIDs.contains(summary.packageID) {
                    log("patch: ignored legacy duplicate package ID \(summary.packageID.uuidString) in \(url.lastPathComponent)")
                    continue
                }
                if duplicateIDs.contains(summary.packageID) {
                    log("patch: skipped duplicate package ID \(summary.packageID.uuidString) in \(url.lastPathComponent)")
                    continue
                }
                if let previous = byID.removeValue(forKey: summary.packageID) {
                    duplicateIDs.insert(summary.packageID)
                    let restoreCandidate = [previous, item].first { candidate in
                        let name = candidate.project?.name
                            ?? candidate.packageURL.deletingPathExtension().lastPathComponent
                        return bundledProjectNames.contains {
                            projectNameMatches(expected: $0, actual: name)
                        }
                    } ?? previous
                    var restoreOnlyItem = restoreCandidate
                    restoreOnlyItem.project = nil
                    restoreOnlyItem.contentKey = nil
                    byID[summary.packageID] = restoreOnlyItem
                    log("patch: refusing activation for duplicate package ID \(summary.packageID.uuidString) in \(previous.packageURL.lastPathComponent) and \(url.lastPathComponent); keeping restore-only entry")
                    continue
                }
                byID[summary.packageID] = item
            } catch {
                log("patch: skipped invalid local package \(url.lastPathComponent)")
            }
        }
        for item in byID.values where item.summary.schemaVersion >= 2 {
            guard let project = item.project, !isBundledProject(project) else { continue }
            do {
                _ = try PatchWorkspaceService.ensureWorkspace(for: project)
            } catch {
                log("patch: workspace unavailable for \(project.id.uuidString)")
            }
        }
        return byID.values.sorted {
            ($0.project?.updatedAt ?? .distantPast) > ($1.project?.updatedAt ?? .distantPast)
        }
    }

    static func readPackage(at url: URL) throws -> Data {
        let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey])
        guard values.isDirectory != true,
              values.isSymbolicLink != true,
              values.isRegularFile == true else {
            throw PatchPackageError.invalidProject
        }
        return try Data(contentsOf: url, options: .mappedIfSafe)
    }

    static func save(
        data: Data,
        projectName: String,
        existingURL: URL? = nil,
        fileManager: FileManager = .default
    ) throws -> URL {
        let destination: URL
        if let existingURL {
            destination = existingURL
        } else {
            let root = try packageRootURL(fileManager: fileManager)
            let baseName = sanitizedFilename(projectName)
            var candidate = root.appendingPathComponent(baseName).appendingPathExtension("TRYSTORE")
            var suffix = 2
            while fileManager.fileExists(atPath: candidate.path) {
                candidate = root.appendingPathComponent("\(baseName)-\(suffix)").appendingPathExtension("TRYSTORE")
                suffix += 1
            }
            destination = candidate
        }
        try data.write(to: destination, options: [.atomic, .completeFileProtection])
        return destination
    }

    static func installDeliveredPackage(
        data: Data,
        decoded: DecodedPatchPackage,
        summary: PatchPackageSummary,
        existingURL: URL?,
        createWorkspace: Bool = true,
        fileManager: FileManager = .default
    ) throws {
        // `existingURL` can also be the canonical destination for a first
        // remote install. Only read it when a prior package actually exists.
        let previousData: Data?
        if let existingURL, fileManager.fileExists(atPath: existingURL.path) {
            previousData = try readPackage(at: existingURL)
        } else {
            previousData = nil
        }
        var savedURL: URL?
        do {
            savedURL = try save(
                data: data,
                projectName: decoded.project.name,
                existingURL: existingURL,
                fileManager: fileManager
            )
            if summary.schemaVersion >= 2, createWorkspace {
                _ = try PatchWorkspaceService.replaceWorkspace(
                    with: decoded.project,
                    fileManager: fileManager
                )
            } else if summary.schemaVersion >= 2 {
                try? PatchWorkspaceService.deleteWorkspace(
                    projectID: decoded.project.id,
                    fileManager: fileManager
                )
            } else {
                try? PatchWorkspaceService.deleteWorkspace(
                    projectID: decoded.project.id,
                    fileManager: fileManager
                )
            }
        } catch {
            if let previousData, let existingURL {
                try? previousData.write(
                    to: existingURL,
                    options: [.atomic, .completeFileProtection]
                )
            } else if let savedURL, fileManager.fileExists(atPath: savedURL.path) {
                try? fileManager.removeItem(at: savedURL)
            }
            throw error
        }
    }

    static func delete(_ item: PatchLibraryItem, fileManager: FileManager = .default) throws {
        if fileManager.fileExists(atPath: item.packageURL.path) {
            try fileManager.removeItem(at: item.packageURL)
        }
        try? PatchWorkspaceService.deleteWorkspace(projectID: item.id, fileManager: fileManager)
        try? PatchKeyStore.delete(for: item.summary)
    }

    static func synchronizeWorkspace(
        item: PatchLibraryItem,
        fileManager: FileManager = .default
    ) throws -> PatchProject {
        guard item.summary.schemaVersion >= 2,
              let baseProject = item.project,
              let contentKey = item.contentKey else {
            throw PatchPackageError.invalidProject
        }
        guard !isBundledProject(baseProject) else { return baseProject }
        let workspace = try PatchWorkspaceService.ensureWorkspace(for: baseProject, fileManager: fileManager)
        let project = try PatchWorkspaceService.snapshot(
            baseProject: baseProject,
            workspaceURL: workspace,
            fileManager: fileManager
        )
        let original = try readPackage(at: item.packageURL)
        let updated = try PatchPackageCodec.update(
            original,
            project: project,
            contentKey: contentKey,
            schemaVersion: PatchPackageCodec.latestSchemaVersion
        )
        _ = try save(
            data: updated,
            projectName: project.name,
            existingURL: item.packageURL,
            fileManager: fileManager
        )
        return project
    }

    private static func sanitizedFilename(_ rawName: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_ "))
        let scalars = rawName.unicodeScalars.map { allowed.contains($0) ? Character(String($0)) : "-" }
        let result = String(scalars)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .prefix(80)
        return result.isEmpty ? "Patch" : String(result)
    }

    // MARK: - Payload trust

    private static func trustedPayloadKey(_ packageID: UUID) -> String {
        "patch.trustedPayload.\(packageID.uuidString.lowercased())"
    }

    private static func trustedPayloadFingerprint(for packageID: UUID) -> Data? {
        if let stored = UserDefaults.standard.string(forKey: trustedPayloadKey(packageID)),
           let data = data(fromHex: stored) {
            return data
        }
        guard let seeded = bundledPayloadFingerprints[packageID] else { return nil }
        return data(fromHex: seeded)
    }

    /// Canonical identity of everything that changes the game file. Name, id,
    /// targets and replacement bytes are all covered, so an aim package that
    /// was swapped with an Antena payload cannot pass as the aim package.
    private static func projectPayloadFingerprint(_ project: PatchProject) -> Data {
        var hasher = SHA256()
        func feed(_ value: String) {
            hasher.update(data: Data(value.utf8))
            hasher.update(data: Data([0]))
        }
        feed("v1")
        feed(project.id.uuidString)
        feed(project.name)
        for bundleID in project.bundleIdentifiers.sorted() {
            feed("b")
            feed(bundleID)
        }
        for directory in project.directories.sorted(by: {
            $0.bundleID + "\0" + $0.relativePath < $1.bundleID + "\0" + $1.relativePath
        }) {
            feed("d")
            feed(directory.bundleID)
            feed(directory.relativePath)
        }
        for rule in project.rules.sorted(by: {
            $0.bundleID + "\0" + $0.relativePath < $1.bundleID + "\0" + $1.relativePath
        }) {
            feed("r")
            feed(rule.bundleID)
            feed(rule.relativePath)
            feed(rule.replacementFilename)
            hasher.update(data: Data(SHA256.hash(data: rule.replacementData)))
        }
        return Data(hasher.finalize())
    }

    private static func hexString(_ data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }

    private static func data(fromHex hex: String) -> Data? {
        guard hex.count % 2 == 0 else { return nil }
        var data = Data(capacity: hex.count / 2)
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2)
            guard let byte = UInt8(hex[index..<next], radix: 16) else { return nil }
            data.append(byte)
            index = next
        }
        return data
    }

    private static func removeDuplicatePackages(
        packageID: UUID,
        keeping destination: URL,
        in root: URL,
        fileManager: FileManager
    ) {
        guard let urls = try? fileManager.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants]
        ) else { return }
        let canonicalDestination = destination.standardizedFileURL
        for url in urls where supportedPackageExtensions.contains(url.pathExtension.lowercased()) {
            guard url.standardizedFileURL != canonicalDestination,
                  let data = try? readPackage(at: url),
                  let summary = try? PatchPackageCodec.inspect(data),
                  summary.packageID == packageID else { continue }
            try? fileManager.removeItem(at: url)
            log("patch: removed stale duplicate package \(url.lastPathComponent)")
        }
    }
}
