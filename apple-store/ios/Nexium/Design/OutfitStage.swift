import Foundation
import SceneKit
import SwiftUI
import UIKit
import simd

// MARK: - Cache

/// Downloaded assembled outfits live in Caches, keyed by their full URL so a
/// changed loadout (new avatar or item codes) writes a new entry.
enum GarmentStore {
    static var directory: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        // Versioned folder so a merge cached by an older, less strict loader
        // is never handed to SceneKit again.
        let directory = base.appendingPathComponent("OutfitsV2", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    static func cacheURL(forOutfit url: URL) -> URL {
        directory.appendingPathComponent(cacheSlug(forOutfit: url)).appendingPathExtension("glb")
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

    private static func isGLB(at url: URL) -> Bool {
        guard
            FileManager.default.fileExists(atPath: url.path),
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
}

/// One assembled FFHub export. The GLB carries the body the pieces were fitted
/// to, so the stage renders it as the whole figure.
struct WornOutfit: Identifiable, Equatable {
    let id: String
    let url: URL
}

// MARK: - Download

/// Downloads the single merged GLB exposed by the player-intel edge. Three at
/// a time keeps retries and screen changes from opening a connection storm.
actor GarmentDownloader {
    static let shared = GarmentDownloader()

    private static let maximumOutfitBytes = 48 * 1024 * 1024
    private let gate = AsyncGate(value: 3)
    private let session: URLSession

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 120
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpShouldSetCookies = false
        session = URLSession(configuration: configuration)
    }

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
        request.setValue("MATRIX-iOS/2.0", forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw PlayerIntelError.offline
        }

        guard let http = response as? HTTPURLResponse else {
            throw PlayerIntelError.service
        }
        switch http.statusCode {
        case 200:
            break
        case 404, 422:
            throw PlayerIntelError.outfitUnavailable
        case 429:
            throw PlayerIntelError.rateLimited
        default:
            throw PlayerIntelError.service
        }

        guard
            data.count > 20,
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

// MARK: - GLB

enum GLBError: Error {
    case badMagic
    case corrupt
    case missingJSON
    case missingBIN
    case unsupported(String)
}

struct GarmentModel {
    let node: SCNNode
    let height: CGFloat
    let width: CGFloat
    let depth: CGFloat
}

/// Minimal glTF 2.0 binary reader for the assembled outfit export. It covers
/// float positions, normals and UVs, 16/32-bit indices, base-colour textures
/// and factors, and node transforms. Skins and animations are ignored.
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

        let gltf: GLTF
        do {
            gltf = try JSONDecoder().decode(GLTF.self, from: jsonData)
        } catch {
            throw GLBError.corrupt
        }
        let root = SCNNode()

        if let sceneIndex = gltf.scene,
           let scenes = gltf.scenes,
           sceneIndex >= 0,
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
        container.name = "outfit-container"
        container.addChildNode(root)
        let normalise = 1 / longest
        container.scale = SCNVector3(normalise, normalise, normalise)

        return GarmentModel(
            node: container,
            height: CGFloat(size.y / longest),
            width: CGFloat(size.x / longest),
            depth: CGFloat(size.z / longest)
        )
    }

    // MARK: Nodes

    private static func makeNode(
        _ index: Int,
        gltf: GLTF,
        binary: Data,
        depth: Int = 0
    ) throws -> SCNNode {
        guard depth < 64, index >= 0,
              let nodes = gltf.nodes, index < nodes.count else {
            throw GLBError.corrupt
        }
        let definition = nodes[index]
        let node = SCNNode()
        node.name = definition.name

        if let meshIndex = definition.mesh,
           meshIndex >= 0,
           let meshes = gltf.meshes,
           meshIndex < meshes.count {
            for primitive in meshes[meshIndex].primitives {
                let child = SCNNode(geometry: try geometry(for: primitive, gltf: gltf, binary: binary))
                node.addChildNode(child)
            }
        }

        if let matrix = definition.matrix, matrix.count == 16, matrix.allSatisfy(\.isFinite) {
            node.transform = SCNMatrix4(
                m11: matrix[0], m12: matrix[4], m13: matrix[8], m14: matrix[12],
                m21: matrix[1], m22: matrix[5], m23: matrix[9], m24: matrix[13],
                m31: matrix[2], m32: matrix[6], m33: matrix[10], m34: matrix[14],
                m41: matrix[3], m42: matrix[7], m43: matrix[11], m44: matrix[15]
            )
        } else {
            if let translation = definition.translation, translation.count == 3,
               translation.allSatisfy(\.isFinite) {
                node.position = SCNVector3(translation[0], translation[1], translation[2])
            }
            if let rotation = definition.rotation, rotation.count == 4,
               rotation.allSatisfy(\.isFinite) {
                node.orientation = SCNQuaternion(rotation[0], rotation[1], rotation[2], rotation[3])
            }
            if let scale = definition.scale, scale.count == 3,
               scale.allSatisfy(\.isFinite) {
                node.scale = SCNVector3(scale[0], scale[1], scale[2])
            }
        }

        if let children = definition.children {
            for child in children {
                node.addChildNode(try makeNode(child, gltf: gltf, binary: binary, depth: depth + 1))
            }
        }

        return node
    }

    // MARK: Geometry

    private static func geometry(
        for primitive: GLTF.Primitive,
        gltf: GLTF,
        binary: Data
    ) throws -> SCNGeometry {
        guard let positionIndex = primitive.attributes["POSITION"],
              let accessors = gltf.accessors,
              positionIndex >= 0,
              positionIndex < accessors.count else {
            throw GLBError.corrupt
        }

        let position = accessors[positionIndex]
        guard position.componentType == 5126, position.type == "VEC3" else {
            throw GLBError.unsupported("POSITION format")
        }
        let positionCount = position.count
        guard positionCount > 0, positionCount <= 5_000_000 else {
            throw GLBError.corrupt
        }

        let positionData = try data(for: positionIndex, gltf: gltf, binary: binary)
        guard positionData.count >= positionCount * 12 else {
            throw GLBError.corrupt
        }
        var sources = [
            SCNGeometrySource(
                data: positionData,
                semantic: .vertex,
                vectorCount: positionCount,
                usesFloatComponents: true,
                componentsPerVector: 3,
                bytesPerComponent: 4,
                dataOffset: 0,
                dataStride: 12
            )
        ]

        var hasNormals = false
        if let normalIndex = primitive.attributes["NORMAL"],
           normalIndex >= 0,
           normalIndex < accessors.count,
           accessors[normalIndex].componentType == 5126,
           accessors[normalIndex].type == "VEC3",
           accessors[normalIndex].count >= positionCount {
            let normalData = try data(for: normalIndex, gltf: gltf, binary: binary)
            guard normalData.count >= positionCount * 12 else {
                throw GLBError.corrupt
            }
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
            hasNormals = true
        }
        if !hasNormals, let generated = generatedNormals(
            for: primitive,
            positions: positionData,
            positionCount: positionCount,
            gltf: gltf,
            binary: binary
        ) {
            sources.append(generated)
        }

        if let uvIndex = primitive.attributes["TEXCOORD_0"],
           uvIndex >= 0,
           uvIndex < accessors.count,
           accessors[uvIndex].componentType == 5126,
           accessors[uvIndex].type == "VEC2",
           accessors[uvIndex].count >= positionCount {
            let uvData = try data(for: uvIndex, gltf: gltf, binary: binary)
            guard uvData.count >= positionCount * 8 else {
                throw GLBError.corrupt
            }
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
        if let index = primitive.indices {
            guard index >= 0, index < accessors.count else {
                throw GLBError.corrupt
            }
            let accessor = accessors[index]
            guard accessor.type == "SCALAR",
                  accessor.componentType == 5123 || accessor.componentType == 5125,
                  accessor.count >= 3,
                  accessor.count <= 15_000_000 else {
                throw GLBError.unsupported("index format")
            }
            let bytesPerIndex = componentSize(accessor.componentType)
            let indexData = try data(for: index, gltf: gltf, binary: binary)
            guard indexData.count == accessor.count * bytesPerIndex else {
                throw GLBError.corrupt
            }
            // SceneKit does not bounds-check index buffers: one stray value
            // reads past the vertex sources and faults the render pipeline.
            var maximum: UInt32 = 0
            indexData.withUnsafeBytes { buffer in
                var cursor = 0
                while cursor + bytesPerIndex <= buffer.count {
                    let value: UInt32
                    if bytesPerIndex == 2 {
                        value = UInt32(buffer[cursor])
                            | UInt32(buffer[cursor + 1]) << 8
                    } else {
                        value = UInt32(buffer[cursor])
                            | UInt32(buffer[cursor + 1]) << 8
                            | UInt32(buffer[cursor + 2]) << 16
                            | UInt32(buffer[cursor + 3]) << 24
                    }
                    if value > maximum { maximum = value }
                    cursor += bytesPerIndex
                }
            }
            guard Int(maximum) < positionCount else {
                throw GLBError.corrupt
            }
            element = SCNGeometryElement(
                data: indexData,
                primitiveType: .triangles,
                primitiveCount: accessor.count / 3,
                bytesPerIndex: bytesPerIndex
            )
        } else {
            let indices = (0..<positionCount).map { UInt32($0) }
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
        guard positionCount > 0, positionCount <= 5_000_000,
              positions.count >= positionCount * 12 else {
            return nil
        }

        var indices: [UInt32] = []
        if let index = primitive.indices,
           let accessors = gltf.accessors,
           index >= 0,
           index < accessors.count {
            let accessor = accessors[index]
            let bytes = componentSize(accessor.componentType)
            guard bytes == 2 || bytes == 4,
                  accessor.count >= 3,
                  accessor.count <= 15_000_000,
                  let raw = try? data(for: index, gltf: gltf, binary: binary),
                  raw.count >= accessor.count * bytes else {
                return nil
            }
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
            let stride = MemoryLayout<Float>.stride
            for index in 0..<positionCount {
                let offset = index * 3 * stride
                guard offset + 3 * stride <= buffer.count else { break }
                // Unaligned loads: a Data slice is not guaranteed to be
                // 4-byte aligned, and bindMemory traps on strict-alignment
                // CPUs when the base address is odd.
                let x = buffer.loadUnaligned(fromByteOffset: offset, as: Float.self)
                let y = buffer.loadUnaligned(fromByteOffset: offset + stride, as: Float.self)
                let z = buffer.loadUnaligned(fromByteOffset: offset + 2 * stride, as: Float.self)
                points.append(SIMD3(
                    x.isFinite ? x : 0,
                    y.isFinite ? y : 0,
                    z.isFinite ? z : 0
                ))
            }
        }
        guard points.count == positionCount else { return nil }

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
            guard length.isFinite, length > 0 else { continue }
            let unit = face / length
            normals[i0] += unit
            normals[i1] += unit
            normals[i2] += unit
        }

        let vectors = normals.map { normal -> SCNVector3 in
            let length = (normal.x * normal.x + normal.y * normal.y + normal.z * normal.z).squareRoot()
            guard length.isFinite, length > 0 else { return SCNVector3(0, 1, 0) }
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
              index >= 0,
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
           reference.index >= 0,
           let textures = gltf.textures,
           reference.index < textures.count,
           let source = textures[reference.index].source,
           source >= 0,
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

    private static func image(
        _ definition: GLTF.ImageDef,
        gltf: GLTF,
        binary: Data
    ) -> UIImage? {
        if let viewIndex = definition.bufferView,
           viewIndex >= 0,
           let views = gltf.bufferViews,
           viewIndex < views.count {
            let view = views[viewIndex]
            let start = view.byteOffset ?? 0
            let length = view.byteLength
            guard start >= 0, length > 0,
                  start <= binary.count,
                  length <= binary.count - start else {
                return nil
            }
            return UIImage(data: binary.subdata(in: start..<(start + length)))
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
              accessorIndex >= 0,
              accessorIndex < accessors.count else {
            throw GLBError.corrupt
        }
        let accessor = accessors[accessorIndex]
        guard let viewIndex = accessor.bufferView,
              viewIndex >= 0,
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
        let accessorOffset = accessor.byteOffset ?? 0
        let length = view.byteLength

        guard components > 0,
              size > 0,
              accessor.count >= 0,
              accessor.count <= 5_000_000,
              viewStart >= 0,
              accessorOffset >= 0,
              length > 0,
              stride >= tight,
              stride <= length,
              viewStart <= binary.count,
              length <= binary.count - viewStart else {
            throw GLBError.corrupt
        }

        let viewEnd = viewStart + length
        let start = viewStart + accessorOffset
        let required = accessor.count == 0 ? 0 : (accessor.count - 1) * stride + tight
        guard start <= viewEnd, required <= viewEnd - start else {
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
            let (low, high) = child.boundingBox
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

// MARK: - SceneKit stage

/// Renders one assembled outfit on a clear background with drag-to-rotate and
/// a slow idle turntable. The model is centred and scaled to one unit tall so
/// the fixed stage camera works for every avatar.
final class OutfitSceneView: SCNView, UIGestureRecognizerDelegate {
    private let stageScene = SCNScene()
    private let cameraNode = SCNNode()
    private let modelContainer = SCNNode()
    private var outfitRoot: SCNNode?
    private var appliedOutfit: WornOutfit?
    private var loadToken = UUID()
    private var failureHandler: (() -> Void)?

    private var displayLink: CADisplayLink?
    private var lastTimestamp: CFTimeInterval = 0
    private var baseYaw: Float = -0.18
    private var dragYaw: Float = 0
    private var idleYaw: Float = 0
    private var idleSpeed: Float = 0
    private var idleTime: CFTimeInterval = 0
    private var isDragging = false
    private var reduceMotion = false
    private var isActive = false

    override init(frame: CGRect, options: [String: Any]? = nil) {
        super.init(frame: frame, options: options)
        configure()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configure()
    }

    deinit {
        displayLink?.invalidate()
    }

    private func configure() {
        backgroundColor = .clear
        isOpaque = false
        antialiasingMode = .multisampling4X
        preferredFramesPerSecond = 60
        autoenablesDefaultLighting = false
        allowsCameraControl = false
        rendersContinuously = false
        isPlaying = true
        scene = stageScene
        stageScene.background.contents = UIColor.clear
        pointOfView = cameraNode

        stageScene.rootNode.addChildNode(cameraNode)
        stageScene.rootNode.addChildNode(modelContainer)

        let camera = SCNCamera()
        camera.fieldOfView = 30
        camera.zNear = 0.01
        camera.zFar = 100
        camera.wantsHDR = false
        camera.wantsExposureAdaptation = false
        cameraNode.camera = camera

        addLight(
            type: .ambient,
            color: UIColor(red: 0.48, green: 0.57, blue: 0.72, alpha: 1),
            intensity: 180,
            position: nil
        )
        addLight(
            type: .directional,
            color: UIColor(red: 1.0, green: 0.91, blue: 0.79, alpha: 1),
            intensity: 1_050,
            position: SCNVector3(2.4, 3.8, 4.6)
        )
        addLight(
            type: .directional,
            color: UIColor(red: 0.42, green: 0.66, blue: 1.0, alpha: 1),
            intensity: 520,
            position: SCNVector3(-3.2, 1.8, 2.8)
        )
        addLight(
            type: .directional,
            color: UIColor(red: 0.30, green: 0.78, blue: 1.0, alpha: 1),
            intensity: 820,
            position: SCNVector3(-2.4, 3.0, -4.2)
        )

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.delegate = self
        pan.cancelsTouchesInView = false
        addGestureRecognizer(pan)
    }

    @discardableResult
    private func addLight(
        type: SCNLight.LightType,
        color: UIColor,
        intensity: CGFloat,
        position: SCNVector3?
    ) -> SCNLight {
        let light = SCNLight()
        light.type = type
        light.color = color
        light.intensity = intensity
        light.castsShadow = false
        let node = SCNNode()
        node.light = light
        if let position {
            node.position = position
            node.look(at: SCNVector3Zero)
        }
        stageScene.rootNode.addChildNode(node)
        return light
    }

    func apply(
        outfit: WornOutfit?,
        reduceMotion: Bool,
        isActive: Bool,
        onFailure: (() -> Void)?
    ) {
        let motionChanged = self.reduceMotion != reduceMotion
        self.reduceMotion = reduceMotion
        self.isActive = isActive
        self.failureHandler = onFailure

        if reduceMotion, motionChanged {
            idleYaw = 0
            idleSpeed = 0
            idleTime = 0
        }

        if appliedOutfit != outfit {
            appliedOutfit = outfit
            rebuildOutfit()
        }
        updateDisplayLink()
        updateCamera()
    }

    private func rebuildOutfit() {
        let token = UUID()
        loadToken = token

        outfitRoot?.removeFromParentNode()
        outfitRoot = nil

        guard let wanted = appliedOutfit else {
            setNeedsDisplay()
            return
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let model = try? GLBSceneLoader.model(from: wanted.url)

            DispatchQueue.main.async {
                guard let self, self.loadToken == token else { return }
                guard let model, model.height > 0.001 else {
                    self.failureHandler?()
                    return
                }

                let holder = SCNNode()
                holder.name = "outfit-\(wanted.id)"
                holder.addChildNode(model.node)
                let scale = Float(1 / model.height)
                holder.scale = SCNVector3(scale, scale, scale)
                self.modelContainer.addChildNode(holder)
                self.outfitRoot = holder
                self.setNeedsDisplay()
            }
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        updateDisplayLink()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateCamera()
    }

    private func updateCamera() {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let fovY = 30.0 * Double.pi / 180.0
        let aspect = Double(bounds.width / bounds.height)
        let distanceV = 0.78 / tan(fovY / 2)
        let fovX = 2 * atan(tan(fovY / 2) * aspect)
        let distanceH = 0.50 / tan(fovX / 2)
        cameraNode.position = SCNVector3(0, 0, Float(max(distanceV, distanceH)))
        cameraNode.look(at: SCNVector3Zero)
    }

    private func updateDisplayLink() {
        let shouldRun = isActive && window != nil && (!reduceMotion || isDragging)
        if shouldRun, displayLink == nil {
            let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
            link.add(to: .main, forMode: .common)
            displayLink = link
            lastTimestamp = 0
        } else if !shouldRun, displayLink != nil {
            displayLink?.invalidate()
            displayLink = nil
        }
    }

    @objc private func tick(_ link: CADisplayLink) {
        let delta: Float
        if lastTimestamp == 0 {
            delta = 1.0 / 30.0
        } else {
            delta = Float(min(link.targetTimestamp - link.timestamp, 1.0 / 15.0))
        }
        lastTimestamp = link.timestamp

        if !reduceMotion, !isDragging {
            idleTime += Double(delta)
            let target: Float = idleTime > 0.7 ? 0.34 : 0
            idleSpeed += (target - idleSpeed) * min(1, delta * 1.8)
        } else {
            idleSpeed = 0
            if reduceMotion { idleYaw = 0 }
        }
        idleYaw += idleSpeed * delta

        let sway = reduceMotion ? 0 : Float(sin(link.timestamp * 0.48) * 0.016)
        modelContainer.eulerAngles = SCNVector3(
            sway,
            baseYaw + dragYaw + idleYaw,
            0
        )
        setNeedsDisplay()
    }

    @objc private func handlePan(_ pan: UIPanGestureRecognizer) {
        switch pan.state {
        case .began:
            isDragging = true
            idleTime = 0
            updateDisplayLink()
        case .changed:
            let translation = pan.translation(in: self)
            pan.setTranslation(.zero, in: self)
            dragYaw += Float(translation.x) * 0.012
            idleTime = 0
            setNeedsDisplay()
        case .ended, .cancelled, .failed:
            isDragging = false
            idleTime = 0
            updateDisplayLink()
        default:
            break
        }
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer else {
            return super.gestureRecognizerShouldBegin(gestureRecognizer)
        }
        let translation = pan.translation(in: self)
        return abs(translation.x) > abs(translation.y) * 1.15
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }
}

struct OutfitSceneRepresentable: UIViewRepresentable {
    let outfit: WornOutfit
    let reduceMotion: Bool
    let isActive: Bool
    var onFailure: (() -> Void)? = nil

    func makeUIView(context: Context) -> OutfitSceneView {
        let view = OutfitSceneView(frame: .zero)
        view.apply(
            outfit: outfit,
            reduceMotion: reduceMotion,
            isActive: isActive,
            onFailure: onFailure
        )
        return view
    }

    func updateUIView(_ uiView: OutfitSceneView, context: Context) {
        uiView.apply(
            outfit: outfit,
            reduceMotion: reduceMotion,
            isActive: isActive,
            onFailure: onFailure
        )
    }
}
