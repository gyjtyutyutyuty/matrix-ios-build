import Foundation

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

    @discardableResult
    static func installBundledPackageDataIfNeeded(
        _ data: Data,
        packageFilename: String,
        fileManager: FileManager = .default
    ) -> Bool {
        guard packageFilename.hasSuffix(".APPLE"),
              URL(fileURLWithPath: packageFilename).lastPathComponent == packageFilename,
              !data.isEmpty,
              (try? PatchPackageCodec.inspect(data)) != nil,
              let root = try? packageRootURL(fileManager: fileManager) else {
            return false
        }

        let destinationURL = root.appendingPathComponent(packageFilename)
        do {
            if fileManager.fileExists(atPath: destinationURL.path),
               let existing = try? Data(contentsOf: destinationURL, options: .mappedIfSafe),
               existing == data {
                return true
            }
            try data.write(to: destinationURL, options: [.atomic, .completeFileProtection])
            return true
        } catch {
            log("patch: skipped decrypted bundle package \(packageFilename): \(error)")
            return false
        }
    }

    static func load(fileManager: FileManager = .default) -> [PatchLibraryItem] {
        loadWithDiagnostics(fileManager: fileManager).items
    }

    static func loadWithDiagnostics(
        fileManager: FileManager = .default
    ) -> (items: [PatchLibraryItem], failures: [String]) {
        guard let root = try? packageRootURL(fileManager: fileManager),
              let urls = try? fileManager.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
                options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants]
              ) else { return (items: [], failures: ["Patch package folder is unavailable"]) }

        var byID: [UUID: PatchLibraryItem] = [:]
        var failures: [String] = []
        // Bundled resources are installed with their legacy .APPLE suffix;
        // imported and newly created packages use .3105.
        for url in urls where ["3105", "apple"].contains(url.pathExtension.lowercased()) {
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
                let item = PatchLibraryItem(
                    summary: summary,
                    project: decoded?.project,
                    contentKey: decoded?.contentKey,
                    packageURL: url
                )
                if summary.schemaVersion >= 2, let project = decoded?.project {
                    do {
                        _ = try PatchWorkspaceService.ensureWorkspace(for: project)
                    } catch {
                        log("patch: workspace unavailable for \(project.id.uuidString)")
                    }
                }
                byID[summary.packageID] = item
            } catch {
                let failure = "\(url.lastPathComponent): \(error.localizedDescription)"
                failures.append(failure)
                log("patch: skipped invalid local package \(failure)")
            }
        }
        let items = byID.values.sorted {
            ($0.project?.updatedAt ?? .distantPast) > ($1.project?.updatedAt ?? .distantPast)
        }
        return (items: items, failures: failures)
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
            var candidate = root.appendingPathComponent(baseName).appendingPathExtension("3105")
            var suffix = 2
            while fileManager.fileExists(atPath: candidate.path) {
                candidate = root.appendingPathComponent("\(baseName)-\(suffix)").appendingPathExtension("3105")
                suffix += 1
            }
            destination = candidate
        }
        try data.write(to: destination, options: [.atomic, .completeFileProtection])
        return destination
    }

    @discardableResult
    static func installRemoteApplePackage(
        data: Data,
        packageFilename: String,
        expectedPackageID: UUID,
        expectedProjectName: String,
        expectedBundleID: String,
        expectedTargetPath: String,
        replacingURL: URL?,
        fileManager: FileManager = .default
    ) throws -> URL {
        guard packageFilename.hasSuffix(".APPLE"),
              URL(fileURLWithPath: packageFilename).lastPathComponent == packageFilename,
              packageFilename.utf8.count <= 160 else {
            throw PatchPackageError.invalidProject
        }

        let summary = try PatchPackageCodec.inspect(data)
        guard summary.packageID == expectedPackageID,
              !summary.isPasswordProtected else {
            throw PatchPackageError.invalidProject
        }
        let decoded = try PatchPackageCodec.decode(data, password: nil)
        guard decoded.project.id == expectedPackageID,
              decoded.project.name == expectedProjectName,
              decoded.project.directories.isEmpty,
              decoded.project.rules.count == 1,
              decoded.project.rules.allSatisfy({
                  $0.bundleID == expectedBundleID && $0.relativePath == expectedTargetPath
              }) else {
            throw PatchPackageError.invalidProject
        }

        let root = try packageRootURL(fileManager: fileManager)
        let destination = root.appendingPathComponent(packageFilename)
        let staging = root.appendingPathComponent(".\(UUID().uuidString).pending")
        defer { try? fileManager.removeItem(at: staging) }
        try data.write(to: staging, options: [.atomic, .completeFileProtection])

        if fileManager.fileExists(atPath: destination.path) {
            let existingSummary = try PatchPackageCodec.inspect(readPackage(at: destination))
            guard existingSummary.packageID == expectedPackageID else {
                throw PatchPackageError.invalidProject
            }
        }

        let existingIsSeparate = replacingURL.map {
            $0.standardizedFileURL != destination.standardizedFileURL
        } ?? false
        if existingIsSeparate, let replacingURL,
           fileManager.fileExists(atPath: replacingURL.path) {
            let existingSummary = try PatchPackageCodec.inspect(readPackage(at: replacingURL))
            guard existingSummary.packageID == expectedPackageID else {
                throw PatchPackageError.invalidProject
            }
            if fileManager.fileExists(atPath: destination.path) {
                try fileManager.removeItem(at: replacingURL)
                _ = try fileManager.replaceItemAt(destination, withItemAt: staging, backupItemName: nil, options: [])
            } else {
                try fileManager.moveItem(at: staging, to: destination)
                do {
                    try fileManager.removeItem(at: replacingURL)
                } catch {
                    try? fileManager.removeItem(at: destination)
                    throw PatchPackageError.invalidProject
                }
            }
        } else if fileManager.fileExists(atPath: destination.path) {
            _ = try fileManager.replaceItemAt(destination, withItemAt: staging, backupItemName: nil, options: [])
        } else {
            try fileManager.moveItem(at: staging, to: destination)
        }
        return destination
    }

    static func installImportedPackage(
        data: Data,
        decoded: DecodedPatchPackage,
        summary: PatchPackageSummary,
        existingURL: URL?,
        fileManager: FileManager = .default
    ) throws {
        let previousData = try existingURL.map { try readPackage(at: $0) }
        var savedURL: URL?
        do {
            savedURL = try save(
                data: data,
                projectName: decoded.project.name,
                existingURL: existingURL,
                fileManager: fileManager
            )
            if summary.schemaVersion >= 2 {
                _ = try PatchWorkspaceService.replaceWorkspace(
                    with: decoded.project,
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
        let workspace = try PatchWorkspaceService.ensureWorkspace(
            for: baseProject,
            fileManager: fileManager
        )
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
}
