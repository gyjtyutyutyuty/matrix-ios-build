import Foundation
import SceneKit
import UIKit

// MARK: - Cache

/// Downloaded garment meshes live in Caches, keyed by the catalogue code.
enum GarmentStore {
    static var directory: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let directory = base.appendingPathComponent("Garments", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    static func cacheURL(slug: String) -> URL {
        let safe = slug.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        return directory.appendingPathComponent(safe).appendingPathExtension("glb")
    }

    static func cacheURL(for item: PlayerOutfitItem) -> URL {
        let slug = item.modelURL?.lastPathComponent ?? item.id
        return cacheURL(slug: slug.isEmpty ? "garment" : slug)
    }

    /// One merged outfit per profile URL. The URL carries the avatar and the
    /// equipped codes, so a changed loadout writes a new cache entry.
    static func cacheURL(forOutfit url: URL) -> URL {
        cacheURL(slug: cacheSlug(forOutfit: url))
    }

    static func cachedURL(forOutfit url: URL) -> URL? {
        let cached = cacheURL(forOutfit: url)
        guard isGLB(at: cached) else { return nil }
        return cached
    }

    static func removeCachedOutfit(for url: URL) {
        try? FileManager.default.removeItem(at: cacheURL(forOutfit: url))
    }

    private static func cacheSlug(forOutfit url: URL) -> String {
        var hash: UInt32 = 0x811c9dc5
        for byte in url.absoluteString.utf8 {
            hash ^= UInt32(byte)
            hash = hash &* 0x01000193
        }
        return String(format: "outfit-%08x", hash)
    }

    static func cachedURL(for item: PlayerOutfitItem) -> URL? {
        let url = cacheURL(for: item)
        guard isGLB(at: url) else { return nil }
        return url
    }

    private static func isGLB(at url: URL) -> Bool {
        guard FileManager.default.fileExists(atPath: url.path),
              let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? NSNumber,
              size.intValue >= 20,
              let handle = try? FileHandle(forReadingFrom: url)
        else {
            try? FileManager.default.removeItem(at: url)
            return false
        }
        defer { try? handle.close() }
        let header = (try? handle.read(upToCount: 12)) ?? Data()
        guard header.count >= 12, header.prefix(4) == Data("glTF".utf8) else {
            try? FileManager.default.removeItem(at: url)
            return false
        }
        let bytes = Array(header)
        let version = UInt32(bytes[4])
            | UInt32(bytes[5]) << 8
            | UInt32(bytes[6]) << 16
            | UInt32(bytes[7]) << 24
        guard version == 2 else {
            try? FileManager.default.removeItem(at: url)
            return false
        }
        return true
    }

    static func isCached(_ item: PlayerOutfitItem) -> Bool {
        cachedURL(for: item) != nil
    }

    static func clear() {
        try? FileManager.default.removeItem(at: directory)
    }
}

// MARK: - Model

/// A garment parsed from the catalogue. `height`, `width` and `depth` are in
/// the loader's normalised space, where the longest side is 1. `node` is the
/// detached, centred scene node, ready to attach to the character.
struct GarmentModel {
    let node: SCNNode
    let height: CGFloat
    let width: CGFloat
    let depth: CGFloat
}

/// A downloaded garment that belongs on the character.
struct PlayerGarment: Identifiable, Equatable {
    let id: String
    let slot: PlayerOutfitSlot
    let url: URL
}

/// A complete outfit exported by FFHub. The GLB carries the avatar body the
/// pieces were fitted to, so it is worn as one figure instead of being split
/// into per-slot meshes on top of the bundled character.
struct WornOutfit: Identifiable, Equatable {
    let id: String
    let url: URL
}

/// Where a slot sits on the character. The body is one unit tall and centred
/// on the origin, so these values are direct scene coordinates.
struct GarmentFit {
    /// Vertical centre of the garment, in body space. Shoes ignore this and sit
    /// on the ground instead, because a boot's cuff must not lift it.
    let centerY: CGFloat
    /// Tallest the garment may be drawn. The catalogue hands over standalone
    /// scans normalised by their longest side, so sizing by height alone blew
    /// trainers up to three times the foot length. A piece is now fitted inside
    /// a box and keeps its own proportions.
    let height: CGFloat
    /// Widest the garment may be drawn, in body space. This is the constraint
    /// that keeps both shoes, a mask or a waistband from swallowing the body.
    let width: CGFloat
    /// Where the mesh sits along the body's depth axis.
    let z: CGFloat
}

extension PlayerOutfitSlot {
    /// The catalogue exports each item as a standalone scan with its own
    /// origin, so the only reliable placement is a per-slot box: centre the
    /// mesh on the body region and let it fit inside the slot's real width and
    /// height. Boxes are measured from the bundled body: head y 0.91...1.00 and
    /// 0.12 wide, torso 0.04...0.36, trousers 0.02...0.59, feet 0.00...0.03.
    var garmentFit: GarmentFit? {
        switch self {
        case .hair: return GarmentFit(centerY: 0.462, height: 0.13, width: 0.145, z: 0.00)
        case .face: return GarmentFit(centerY: 0.455, height: 0.09, width: 0.105, z: 0.055)
        case .mask: return GarmentFit(centerY: 0.452, height: 0.115, width: 0.13, z: 0.075)
        case .top: return GarmentFit(centerY: 0.20, height: 0.35, width: 0.66, z: 0.01)
        case .pants: return GarmentFit(centerY: -0.19, height: 0.52, width: 0.30, z: 0.01)
        case .shoes: return GarmentFit(centerY: -0.453, height: 0.14, width: 0.301, z: 0.02)
        case .pin, .title, .other: return nil
        }
    }
}

// MARK: - Download

/// Downloads the decrypted GLB exposed by the player-intel edge.
/// Three at a time keeps a full outfit from opening too many connections.
actor GarmentDownloader {
    static let shared = GarmentDownloader()

    private static let maximumBytes = 20 * 1024 * 1024
    /// A merged outfit can carry a body plus two dozen pieces and their
    /// textures; the edge caps the single GLB at 40 MB.
    private static let maximumOutfitBytes = 48 * 1024 * 1024
    private let gate = AsyncGate(value: 3)
    private let session: URLSession

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 120
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: configuration)
    }

    func download(item: PlayerOutfitItem, timeout: TimeInterval = 45) async throws -> URL {
        guard let modelURL = item.modelURL else { throw PlayerIntelError.outfitUnavailable }

        if let cached = GarmentStore.cachedURL(for: item) {
            return cached
        }

        let gate = self.gate
        await gate.wait()
        defer { Task { await gate.signal() } }

        let destination = GarmentStore.cacheURL(for: item)
        var request = URLRequest(url: modelURL)
        request.httpMethod = "GET"
        request.timeoutInterval = timeout
        request.setValue("model/gltf-binary", forHTTPHeaderField: "Accept")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw PlayerIntelError.offline
        }

        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw PlayerIntelError.outfitUnavailable
        }
        guard data.count > 20,
              data.count <= Self.maximumBytes,
              data.prefix(4) == Data("glTF".utf8)
        else {
            throw PlayerIntelError.outfitUnavailable
        }

        do {
            try data.write(to: destination, options: .atomic)
        } catch {
            throw PlayerIntelError.outfitUnavailable
        }
        return destination
    }

    /// Downloads the whole assembled character GLB the edge merges from the
    /// avatar and every compatible equipped piece.
    func downloadOutfit(from url: URL, timeout: TimeInterval = 90) async throws -> URL {
        if let cached = GarmentStore.cachedURL(forOutfit: url) {
            return cached
        }

        let gate = self.gate
        await gate.wait()
        defer { Task { await gate.signal() } }

        let destination = GarmentStore.cacheURL(forOutfit: url)
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = timeout
        request.setValue("model/gltf-binary", forHTTPHeaderField: "Accept")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw PlayerIntelError.offline
        }

        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw PlayerIntelError.outfitUnavailable
        }
        guard data.count > 20,
              data.count <= Self.maximumOutfitBytes,
              data.prefix(4) == Data("glTF".utf8)
        else {
            throw PlayerIntelError.outfitUnavailable
        }

        do {
            try data.write(to: destination, options: .atomic)
        } catch {
            throw PlayerIntelError.outfitUnavailable
        }
        return destination
    }
}

/// Small counting gate so ten players do not open ten web views at once.
actor AsyncGate {
    private var available: Int
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init(value: Int) {
        available = max(1, value)
    }

    func wait() async {
        if available > 0 {
            available -= 1
            return
        }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }

    func signal() {
        if let waiter = waiters.first {
            waiters.removeFirst()
            waiter.resume()
        } else {
            available += 1
        }
    }
}

// MARK: - GLB

enum GLBError: Error {
    case badMagic
    case corrupt
    case missingJSON
    case missingBIN
    case unsupported(String)
}

/// Minimal glTF 2.0 binary reader. It covers what the catalogue emits: float
/// positions, normals and UVs, 16/32-bit indices, one base-colour texture, and
/// node transforms. Skins and animations are ignored.
enum GLBSceneLoader {
    static func model(from url: URL) throws -> GarmentModel {
        let data = try Data(contentsOf: url)
        guard data.count > 20, data.prefix(4) == Data("glTF".utf8) else {
            throw GLBError.badMagic
        }
        guard readUInt32(data, 4) == 2 else {
            throw GLBError.unsupported("glTF version")
        }

        var jsonData: Data?
        var binary: Data?
        var offset = 12

        while offset + 8 <= data.count {
            let length = Int(readUInt32(data, offset))
            let type = readUInt32(data, offset + 4)
            offset += 8
            guard length >= 0, offset + length <= data.count else { throw GLBError.corrupt }
            let chunk = data.subdata(in: offset..<(offset + length))
            if type == 0x4E4F534A { jsonData = chunk }
            if type == 0x004E4942 { binary = chunk }
            offset += length
        }

        guard let jsonData else { throw GLBError.missingJSON }
        guard let binary else { throw GLBError.missingBIN }

        let gltf = try JSONDecoder().decode(GLTF.self, from: jsonData)
        let root = SCNNode()

        if let sceneIndex = gltf.scene,
           let scenes = gltf.scenes,
           sceneIndex < scenes.count,
           let nodes = scenes[sceneIndex].nodes {
            for index in nodes {
                root.addChildNode(try makeNode(index, gltf: gltf, binary: binary))
            }
        } else if let nodes = gltf.nodes {
            for index in nodes.indices {
                root.addChildNode(try makeNode(index, gltf: gltf, binary: binary))
            }
        }

        guard let bounds = bounds(of: root) else {
            throw GLBError.unsupported("empty mesh")
        }

        let center = SCNVector3(
            (bounds.min.x + bounds.max.x) / 2,
            (bounds.min.y + bounds.max.y) / 2,
            (bounds.min.z + bounds.max.z) / 2
        )
        let size = SCNVector3(
            bounds.max.x - bounds.min.x,
            bounds.max.y - bounds.min.y,
            bounds.max.z - bounds.min.z
        )
        let longest = max(size.x, max(size.y, size.z))
        guard longest > 0 else { throw GLBError.unsupported("flat mesh") }

        root.position = SCNVector3(-center.x, -center.y, -center.z)

        let container = SCNNode()
        container.name = "garment-container"
        container.addChildNode(root)
        container.scale = SCNVector3(1 / longest, 1 / longest, 1 / longest)

        return GarmentModel(
            node: container,
            height: CGFloat(size.y / longest),
            width: CGFloat(size.x / longest),
            depth: CGFloat(size.z / longest)
        )
    }

    // MARK: Nodes

    private static func makeNode(_ index: Int, gltf: GLTF, binary: Data) throws -> SCNNode {
        guard let nodes = gltf.nodes, index < nodes.count else {
            throw GLBError.corrupt
        }
        let definition = nodes[index]
        let node = SCNNode()
        node.name = definition.name

        if let meshIndex = definition.mesh,
           let meshes = gltf.meshes,
           meshIndex < meshes.count {
            for primitive in meshes[meshIndex].primitives {
                let child = SCNNode(geometry: try geometry(for: primitive, gltf: gltf, binary: binary))
                node.addChildNode(child)
            }
        }

        if let matrix = definition.matrix, matrix.count == 16 {
            node.transform = SCNMatrix4(
                m11: matrix[0], m12: matrix[4], m13: matrix[8], m14: matrix[12],
                m21: matrix[1], m22: matrix[5], m23: matrix[9], m24: matrix[13],
                m31: matrix[2], m32: matrix[6], m33: matrix[10], m34: matrix[14],
                m41: matrix[3], m42: matrix[7], m43: matrix[11], m44: matrix[15]
            )
        } else {
            if let translation = definition.translation, translation.count == 3 {
                node.position = SCNVector3(translation[0], translation[1], translation[2])
            }
            if let rotation = definition.rotation, rotation.count == 4 {
                node.orientation = SCNQuaternion(rotation[0], rotation[1], rotation[2], rotation[3])
            }
            if let scale = definition.scale, scale.count == 3 {
                node.scale = SCNVector3(scale[0], scale[1], scale[2])
            }
        }

        if let children = definition.children {
            for child in children {
                node.addChildNode(try makeNode(child, gltf: gltf, binary: binary))
            }
        }

        return node
    }

    // MARK: Geometry

    private static func geometry(for primitive: GLTF.Primitive, gltf: GLTF, binary: Data) throws -> SCNGeometry {
        guard let positionIndex = primitive.attributes["POSITION"],
              let accessors = gltf.accessors,
              positionIndex < accessors.count else {
            throw GLBError.corrupt
        }

        let position = accessors[positionIndex]
        guard position.componentType == 5126, position.type == "VEC3" else {
            throw GLBError.unsupported("POSITION format")
        }

        let positionData = try data(for: positionIndex, gltf: gltf, binary: binary)
        var sources = [
            SCNGeometrySource(
                data: positionData,
                semantic: .vertex,
                vectorCount: position.count,
                usesFloatComponents: true,
                componentsPerVector: 3,
                bytesPerComponent: 4,
                dataOffset: 0,
                dataStride: 12
            )
        ]

        if let normalIndex = primitive.attributes["NORMAL"],
           normalIndex < accessors.count,
           accessors[normalIndex].componentType == 5126,
           accessors[normalIndex].type == "VEC3" {
            let normalData = try data(for: normalIndex, gltf: gltf, binary: binary)
            sources.append(
                SCNGeometrySource(
                    data: normalData,
                    semantic: .normal,
                    vectorCount: accessors[normalIndex].count,
                    usesFloatComponents: true,
                    componentsPerVector: 3,
                    bytesPerComponent: 4,
                    dataOffset: 0,
                    dataStride: 12
                )
            )
        } else if let generated = generatedNormals(
            for: primitive,
            positions: positionData,
            positionCount: position.count,
            gltf: gltf,
            binary: binary
        ) {
            sources.append(generated)
        }

        if let uvIndex = primitive.attributes["TEXCOORD_0"],
           uvIndex < accessors.count,
           accessors[uvIndex].componentType == 5126,
           accessors[uvIndex].type == "VEC2" {
            let uvData = try data(for: uvIndex, gltf: gltf, binary: binary)
            sources.append(
                SCNGeometrySource(
                    data: uvData,
                    semantic: .texcoord,
                    vectorCount: accessors[uvIndex].count,
                    usesFloatComponents: true,
                    componentsPerVector: 2,
                    bytesPerComponent: 4,
                    dataOffset: 0,
                    dataStride: 8
                )
            )
        }

        let element: SCNGeometryElement
        if let index = primitive.indices, index < accessors.count {
            let accessor = accessors[index]
            let bytesPerIndex = componentSize(accessor.componentType)
            guard bytesPerIndex == 2 || bytesPerIndex == 4 else {
                throw GLBError.unsupported("index format")
            }
            let indexData = try data(for: index, gltf: gltf, binary: binary)
            element = SCNGeometryElement(
                data: indexData,
                primitiveType: .triangles,
                primitiveCount: accessor.count / 3,
                bytesPerIndex: bytesPerIndex
            )
        } else {
            let indices = (0..<position.count).map { UInt32($0) }
            element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        }

        let geometry = SCNGeometry(sources: sources, elements: [element])
        geometry.materials = [material(index: primitive.material, gltf: gltf, binary: binary)]
        return geometry
    }

    /// SceneKit renders a lit material black when the geometry has no normal
    /// source. The catalogue exporter omits normals, so derive smooth
    /// per-vertex normals from the triangle winding instead of rejecting a
    /// textured GLB that is otherwise valid.
    private static func generatedNormals(
        for primitive: GLTF.Primitive,
        positions: Data,
        positionCount: Int,
        gltf: GLTF,
        binary: Data
    ) -> SCNGeometrySource? {
        guard positionCount > 0, positions.count >= positionCount * 12 else { return nil }

        var indices: [UInt32] = []
        if let index = primitive.indices,
           let accessors = gltf.accessors,
           index < accessors.count {
            let accessor = accessors[index]
            let bytes = componentSize(accessor.componentType)
            guard bytes == 2 || bytes == 4,
                  let raw = try? data(for: index, gltf: gltf, binary: binary),
                  raw.count >= accessor.count * bytes else { return nil }
            indices.reserveCapacity(accessor.count)
            for item in 0..<accessor.count {
                let offset = item * bytes
                if bytes == 2 {
                    indices.append(UInt32(raw[offset]) | UInt32(raw[offset + 1]) << 8)
                } else {
                    indices.append(
                        UInt32(raw[offset])
                            | UInt32(raw[offset + 1]) << 8
                            | UInt32(raw[offset + 2]) << 16
                            | UInt32(raw[offset + 3]) << 24
                    )
                }
            }
        } else {
            indices = (0..<UInt32(positionCount)).map { $0 }
        }
        guard indices.count >= 3, indices.count % 3 == 0 else { return nil }

        var points: [SIMD3<Float>] = []
        points.reserveCapacity(positionCount)
        positions.withUnsafeBytes { buffer in
            let values = buffer.bindMemory(to: Float.self)
            for index in 0..<positionCount {
                let offset = index * 3
                points.append(SIMD3(values[offset], values[offset + 1], values[offset + 2]))
            }
        }

        var normals = [SIMD3<Float>](repeating: .zero, count: positionCount)
        for first in stride(from: 0, to: indices.count, by: 3) {
            let i0 = Int(indices[first])
            let i1 = Int(indices[first + 1])
            let i2 = Int(indices[first + 2])
            guard i0 < positionCount, i1 < positionCount, i2 < positionCount else { return nil }

            let edge1 = points[i1] - points[i0]
            let edge2 = points[i2] - points[i0]
            let face = SIMD3(
                edge1.y * edge2.z - edge1.z * edge2.y,
                edge1.z * edge2.x - edge1.x * edge2.z,
                edge1.x * edge2.y - edge1.y * edge2.x
            )
            let length = (face.x * face.x + face.y * face.y + face.z * face.z).squareRoot()
            guard length > 0 else { continue }
            let unit = face / length
            normals[i0] += unit
            normals[i1] += unit
            normals[i2] += unit
        }

        let vectors = normals.map { normal -> SCNVector3 in
            let length = (normal.x * normal.x + normal.y * normal.y + normal.z * normal.z).squareRoot()
            guard length > 0 else { return SCNVector3(0, 1, 0) }
            let unit = normal / length
            return SCNVector3(unit.x, unit.y, unit.z)
        }
        return SCNGeometrySource(normals: vectors)
    }

    private static func material(index: Int?, gltf: GLTF, binary: Data) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .blinn
        material.isDoubleSided = true
        material.diffuse.contents = UIColor(white: 0.82, alpha: 1)
        material.diffuse.wrapS = .repeat
        material.diffuse.wrapT = .repeat

        guard let index,
              let materials = gltf.materials,
              index < materials.count,
              let definition = materials[index] else {
            return material
        }

        material.isDoubleSided = definition.doubleSided ?? true

        guard let pbr = definition.pbrMetallicRoughness else {
            return material
        }

        var texture: UIImage?
        if let reference = pbr.baseColorTexture,
           let textures = gltf.textures,
           reference.index < textures.count,
           let source = textures[reference.index].source,
           let images = gltf.images,
           source < images.count {
            texture = image(images[source], gltf: gltf, binary: binary)
        }

        var factorColor: UIColor?
        var factorIsIdentity = true
        if let factor = pbr.baseColorFactor, factor.count >= 4 {
            let red = CGFloat(min(max(factor[0], 0), 1))
            let green = CGFloat(min(max(factor[1], 0), 1))
            let blue = CGFloat(min(max(factor[2], 0), 1))
            let alpha = CGFloat(min(max(factor[3], 0), 1))
            factorColor = UIColor(red: red, green: green, blue: blue, alpha: alpha)
            factorIsIdentity = factor[0] >= 0.999
                && factor[1] >= 0.999
                && factor[2] >= 0.999
                && factor[3] >= 0.999
        }

        if let texture {
            material.diffuse.contents = texture
            if let factorColor, !factorIsIdentity {
                material.multiply.contents = factorColor
            }
        } else if let factorColor {
            material.diffuse.contents = factorColor
        }

        return material
    }

    private static func image(_ definition: GLTF.ImageDef, gltf: GLTF, binary: Data) -> UIImage? {
        if let viewIndex = definition.bufferView,
           let views = gltf.bufferViews,
           viewIndex < views.count {
            let view = views[viewIndex]
            let start = view.byteOffset ?? 0
            guard start >= 0, view.byteLength > 0, start + view.byteLength <= binary.count else {
                return nil
            }
            return UIImage(data: binary.subdata(in: start..<(start + view.byteLength)))
        }
        if let uri = definition.uri,
           uri.hasPrefix("data:"),
           let marker = uri.range(of: ";base64,") {
            let encoded = String(uri[marker.upperBound...])
            guard let data = Data(base64Encoded: encoded, options: .ignoreUnknownCharacters) else {
                return nil
            }
            return UIImage(data: data)
        }
        return nil
    }

    // MARK: Accessors

    private static func data(for accessorIndex: Int, gltf: GLTF, binary: Data) throws -> Data {
        guard let accessors = gltf.accessors,
              accessorIndex < accessors.count else {
            throw GLBError.corrupt
        }
        let accessor = accessors[accessorIndex]
        guard let viewIndex = accessor.bufferView,
              let views = gltf.bufferViews,
              viewIndex < views.count else {
            throw GLBError.unsupported("sparse accessor")
        }

        let view = views[viewIndex]
        let components = componentCount(accessor.type)
        let size = componentSize(accessor.componentType)
        let tight = components * size
        let stride = view.byteStride ?? tight
        let viewStart = view.byteOffset ?? 0
        let viewEnd = viewStart + view.byteLength
        let start = viewStart + (accessor.byteOffset ?? 0)
        let required = accessor.count == 0 ? 0 : (accessor.count - 1) * stride + tight

        guard components > 0,
              size > 0,
              accessor.count >= 0,
              accessor.count <= 5_000_000,
              stride >= tight,
              view.byteLength > 0,
              start >= viewStart,
              start + required <= viewEnd,
              viewEnd <= binary.count
        else {
            throw GLBError.corrupt
        }

        if stride == tight {
            return binary.subdata(in: start..<(start + accessor.count * tight))
        }

        var packed = Data(capacity: accessor.count * tight)
        for index in 0..<accessor.count {
            let element = start + index * stride
            packed.append(binary.subdata(in: element..<(element + tight)))
        }
        return packed
    }

    private static func bounds(of root: SCNNode) -> (min: SCNVector3, max: SCNVector3)? {
        var minimum = SCNVector3(
            Float.greatestFiniteMagnitude,
            Float.greatestFiniteMagnitude,
            Float.greatestFiniteMagnitude
        )
        var maximum = SCNVector3(
            -Float.greatestFiniteMagnitude,
            -Float.greatestFiniteMagnitude,
            -Float.greatestFiniteMagnitude
        )
        var found = false

        root.enumerateChildNodes { child, _ in
            guard child.geometry != nil else { return }

            // `getBoundingBoxMin(_:max:)` is no longer exposed to Swift on the
            // current SDK; the `boundingBox` property reports the same box in
            // the node's local space.
            let (low, high) = child.boundingBox

            // `SCNVector3` has no `Equatable` conformance in Swift, so the
            // degenerate (empty) box is detected component by component.
            let isEmpty = low.x == high.x && low.y == high.y && low.z == high.z
            guard !isEmpty else { return }

            for corner in corners(low, high) {
                let point = child.convertPosition(corner, to: root)
                minimum = SCNVector3(
                    Swift.min(minimum.x, point.x),
                    Swift.min(minimum.y, point.y),
                    Swift.min(minimum.z, point.z)
                )
                maximum = SCNVector3(
                    Swift.max(maximum.x, point.x),
                    Swift.max(maximum.y, point.y),
                    Swift.max(maximum.z, point.z)
                )
                found = true
            }
        }

        return found ? (minimum, maximum) : nil
    }

    private static func corners(_ low: SCNVector3, _ high: SCNVector3) -> [SCNVector3] {
        [
            SCNVector3(low.x, low.y, low.z),
            SCNVector3(low.x, low.y, high.z),
            SCNVector3(low.x, high.y, low.z),
            SCNVector3(low.x, high.y, high.z),
            SCNVector3(high.x, low.y, low.z),
            SCNVector3(high.x, low.y, high.z),
            SCNVector3(high.x, high.y, low.z),
            SCNVector3(high.x, high.y, high.z)
        ]
    }

    // MARK: Bytes

    private static func readUInt32(_ data: Data, _ offset: Int) -> UInt32 {
        let b0 = UInt32(data[offset])
        let b1 = UInt32(data[offset + 1]) << 8
        let b2 = UInt32(data[offset + 2]) << 16
        let b3 = UInt32(data[offset + 3]) << 24
        return b0 | b1 | b2 | b3
    }

    private static func componentSize(_ type: Int) -> Int {
        switch type {
        case 5120, 5121: return 1
        case 5122, 5123: return 2
        case 5125, 5126: return 4
        default: return 0
        }
    }

    private static func componentCount(_ type: String) -> Int {
        switch type {
        case "SCALAR": return 1
        case "VEC2": return 2
        case "VEC3": return 3
        case "VEC4": return 4
        case "MAT4": return 16
        default: return 0
        }
    }

    // MARK: Schema

    private struct GLTF: Decodable {
        struct Asset: Decodable { let version: String }
        struct SceneDef: Decodable { let nodes: [Int]? }
        struct NodeDef: Decodable {
            let name: String?
            let mesh: Int?
            let children: [Int]?
            let matrix: [Float]?
            let translation: [Float]?
            let rotation: [Float]?
            let scale: [Float]?
        }
        struct MeshDef: Decodable {
            let name: String?
            let primitives: [Primitive]
        }
        struct Primitive: Decodable {
            let attributes: [String: Int]
            let indices: Int?
            let material: Int?
        }
        struct Accessor: Decodable {
            let bufferView: Int?
            let byteOffset: Int?
            let componentType: Int
            let count: Int
            let type: String
            let min: [Float]?
            let max: [Float]?
        }
        struct BufferView: Decodable {
            let buffer: Int
            let byteOffset: Int?
            let byteLength: Int
            let byteStride: Int?
        }
        struct BufferDef: Decodable {
            let byteLength: Int
            let uri: String?
        }
        struct MaterialDef: Decodable {
            let name: String?
            let pbrMetallicRoughness: PBR?
            let doubleSided: Bool?
        }
        struct PBR: Decodable {
            let baseColorFactor: [Float]?
            let baseColorTexture: TextureRef?
        }
        struct TextureRef: Decodable { let index: Int }
        struct TextureDef: Decodable { let source: Int? }
        struct ImageDef: Decodable {
            let uri: String?
            let mimeType: String?
            let bufferView: Int?
        }

        let asset: Asset
        let scene: Int?
        let scenes: [SceneDef]?
        let nodes: [NodeDef]?
        let meshes: [MeshDef]?
        let accessors: [Accessor]?
        let bufferViews: [BufferView]?
        let buffers: [BufferDef]?
        let materials: [MaterialDef?]?
        let textures: [TextureDef]?
        let images: [ImageDef]?
    }
}
