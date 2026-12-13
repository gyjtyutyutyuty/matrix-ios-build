import Foundation
import SceneKit
import SwiftUI
import UIKit

/// Minimal glTF 2.0 binary reader for the bunny the web panel renders.
///
/// It covers what the bundled model emits: float positions, normals and UVs,
/// 16/32-bit indices, one base-colour texture, and node transforms. Skins and
/// animations are ignored, which is fine for a single static character.
enum BunnyModelLoader {
    struct Model {
        let node: SCNNode
        let height: CGFloat
    }

    enum LoadError: Error {
        case badMagic
        case unsupported(String)
        case corrupt
        case missingJSON
        case missingBIN
    }

    static func model(named name: String = "bunny") -> Model? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "glb") else {
            return nil
        }
        return try? load(url)
    }

    static func load(_ url: URL) throws -> Model {
        let data = try Data(contentsOf: url)
        guard data.count > 20, data.prefix(4) == Data("glTF".utf8) else {
            throw LoadError.badMagic
        }
        guard readUInt32(data, 4) == 2 else {
            throw LoadError.unsupported("glTF version")
        }

        var jsonData: Data?
        var binary: Data?
        var offset = 12

        while offset + 8 <= data.count {
            let length = Int(readUInt32(data, offset))
            let type = readUInt32(data, offset + 4)
            offset += 8
            guard length >= 0, offset + length <= data.count else { throw LoadError.corrupt }
            let chunk = data.subdata(in: offset..<(offset + length))
            if type == 0x4E4F534A { jsonData = chunk }
            if type == 0x004E4942 { binary = chunk }
            offset += length
        }

        guard let jsonData else { throw LoadError.missingJSON }
        guard let binary else { throw LoadError.missingBIN }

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
            throw LoadError.unsupported("empty mesh")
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
        guard longest > 0 else { throw LoadError.unsupported("flat mesh") }

        root.position = SCNVector3(-center.x, -center.y, -center.z)

        let container = SCNNode()
        container.addChildNode(root)
        container.scale = SCNVector3(1 / longest, 1 / longest, 1 / longest)

        return Model(node: container, height: CGFloat(size.y / longest))
    }

    // MARK: - Nodes

    private static func makeNode(_ index: Int, gltf: GLTF, binary: Data) throws -> SCNNode {
        guard let nodes = gltf.nodes, index < nodes.count else { throw LoadError.corrupt }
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

    // MARK: - Geometry

    private static func geometry(for primitive: GLTF.Primitive, gltf: GLTF, binary: Data) throws -> SCNGeometry {
        guard let positionIndex = primitive.attributes["POSITION"],
              let accessors = gltf.accessors,
              positionIndex < accessors.count else {
            throw LoadError.corrupt
        }

        let position = accessors[positionIndex]
        guard position.componentType == 5126, position.type == "VEC3" else {
            throw LoadError.unsupported("POSITION format")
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
                throw LoadError.unsupported("index format")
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

    private static func material(index: Int?, gltf: GLTF, binary: Data) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .blinn
        material.isDoubleSided = true
        material.diffuse.contents = UIColor(white: 0.82, alpha: 1)

        guard let index,
              let materials = gltf.materials,
              index < materials.count,
              let definition = materials[index] else {
            return material
        }

        material.isDoubleSided = definition.doubleSided ?? true

        if let pbr = definition.pbrMetallicRoughness {
            if let reference = pbr.baseColorTexture,
               let textures = gltf.textures,
               reference.index < textures.count,
               let source = textures[reference.index].source,
               let images = gltf.images,
               source < images.count,
               let image = image(images[source], gltf: gltf, binary: binary) {
                material.diffuse.contents = image
            }
            if let factor = pbr.baseColorFactor, factor.count >= 4 {
                material.diffuse.contents = UIColor(
                    red: CGFloat(factor[0]),
                    green: CGFloat(factor[1]),
                    blue: CGFloat(factor[2]),
                    alpha: CGFloat(factor[3])
                )
            }
        }

        return material
    }

    private static func image(_ definition: GLTF.ImageDef, gltf: GLTF, binary: Data) -> UIImage? {
        guard let viewIndex = definition.bufferView,
              let views = gltf.bufferViews,
              viewIndex < views.count else {
            return nil
        }
        let view = views[viewIndex]
        let start = view.byteOffset ?? 0
        guard start + view.byteLength <= binary.count else { return nil }
        return UIImage(data: binary.subdata(in: start..<(start + view.byteLength)))
    }

    // MARK: - Accessors

    private static func data(for accessorIndex: Int, gltf: GLTF, binary: Data) throws -> Data {
        guard let accessors = gltf.accessors,
              accessorIndex < accessors.count else {
            throw LoadError.corrupt
        }
        let accessor = accessors[accessorIndex]
        guard let viewIndex = accessor.bufferView,
              let views = gltf.bufferViews,
              viewIndex < views.count else {
            throw LoadError.unsupported("sparse accessor")
        }
        let view = views[viewIndex]
        let components = componentCount(accessor.type)
        let size = componentSize(accessor.componentType)
        let tight = components * size
        let stride = view.byteStride ?? tight
        let start = (view.byteOffset ?? 0) + (accessor.byteOffset ?? 0)
        let length = accessor.count * stride

        guard components > 0, size > 0, start >= 0, length >= 0, start + length <= binary.count else {
            throw LoadError.corrupt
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
            let box = child.boundingBox
            let low = box.min
            let high = box.max
            guard low.x <= high.x, low.y <= high.y, low.z <= high.z else { return }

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

    // MARK: - Bytes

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

    // MARK: - Schema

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

/// SceneKit stage with drag-to-rotate and a slow idle spin.
final class BunnySceneView: SCNView, UIGestureRecognizerDelegate {
    private let stageScene = SCNScene()
    private let cameraNode = SCNNode()
    private let modelContainer = SCNNode()
    private var modelRoot: SCNNode?
    private var yaw: Float = 0
    private var pitch: Float = 0
    private var dragging = false
    private var lastPanTranslation = CGPoint.zero

    private var idleSince = Date.distantPast
    private var displayLink: CADisplayLink?
    private var lastTick = Date()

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
        scene = stageScene
        backgroundColor = .clear
        isOpaque = false
        antialiasingMode = .multisampling4X
        preferredFramesPerSecond = 60
        autoenablesDefaultLighting = false

        let camera = SCNCamera()
        camera.fieldOfView = 34
        camera.zNear = 0.01
        camera.zFar = 40
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, 0.02, 2.35)
        cameraNode.look(at: SCNVector3Zero)
        stageScene.rootNode.addChildNode(cameraNode)

        addLight(type: .omni, color: .white, intensity: 900, position: SCNVector3(2.4, 2.8, 3.4))
        addLight(type: .omni, color: UIColor(red: 0.62, green: 0.78, blue: 1.0, alpha: 1), intensity: 520, position: SCNVector3(-3.0, 1.6, 2.2))
        addLight(type: .omni, color: UIColor(white: 0.5, alpha: 1), intensity: 260, position: SCNVector3(-1.8, -2.6, 2.8))
        addLight(type: .omni, color: UIColor(white: 0.8, alpha: 1), intensity: 380, position: SCNVector3(0, 1.2, -3.2))

        stageScene.rootNode.addChildNode(modelContainer)

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.delegate = self
        pan.cancelsTouchesInView = false
        addGestureRecognizer(pan)

        loadModel()
        startDisplayLink()
    }

    private func addLight(type: SCNLight.LightType, color: UIColor, intensity: CGFloat, position: SCNVector3) {
        let light = SCNLight()
        light.type = type
        light.color = color
        light.intensity = intensity
        light.attenuationStartDistance = 0.5
        light.attenuationEndDistance = 12
        let node = SCNNode()
        node.light = light
        node.position = position
        stageScene.rootNode.addChildNode(node)
    }

    private func loadModel() {
        guard let model = BunnyModelLoader.model() else {
            Diagnostics.log(.app, "bunny: bunny.glb no está en el bundle")
            return
        }
        let holder = SCNNode()
        holder.addChildNode(model.node)
        holder.scale = SCNVector3(1.02, 1.02, 1.02)
        holder.position = SCNVector3(0, -0.06, 0)
        modelContainer.addChildNode(holder)
        modelRoot = holder
    }

    private func startDisplayLink() {
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        displayLink = link
        lastTick = Date()
    }

    @objc private func tick(_ link: CADisplayLink) {
        let now = Date()
        let delta = min(now.timeIntervalSince(lastTick), 0.1)
        lastTick = now
        guard !dragging, now.timeIntervalSince(idleSince) > 0.8 else { return }
        yaw += Float(delta) * 0.38
        applyRotation()
    }

    @objc private func handlePan(_ pan: UIPanGestureRecognizer) {
        switch pan.state {
        case .began:
            dragging = true
            lastPanTranslation = .zero
        case .changed:
            let translation = pan.translation(in: self)
            let dx = Float(translation.x - lastPanTranslation.x)
            let dy = Float(translation.y - lastPanTranslation.y)
            lastPanTranslation = translation
            yaw += dx * 0.012
            pitch = min(0.42, max(-0.42, pitch + dy * 0.006))
            applyRotation()
        default:
            dragging = false
            idleSince = Date()
        }
    }

    private func applyRotation() {
        modelContainer.eulerAngles = SCNVector3(pitch, yaw, 0)
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        true
    }

    /// Horizontal drags rotate; vertical drags belong to the page scroll.
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
        let velocity = pan.velocity(in: self)
        return abs(velocity.x) > abs(velocity.y)
    }
}

/// SwiftUI wrapper. The poster stays behind it until the model loads.
struct BunnyStageView: UIViewRepresentable {
    func makeUIView(context: Context) -> BunnySceneView {
        let view = BunnySceneView(frame: .zero)
        view.isUserInteractionEnabled = true
        return view
    }

    func updateUIView(_ uiView: BunnySceneView, context: Context) {}
}
