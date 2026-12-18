import SwiftUI
import SceneKit
import UIKit

/// The two real character meshes. Debug builds may read `CharacterModels/`;
/// Release builds materialize them from the licensed character vault.
enum HeroCharacterModel: String, CaseIterable, Identifiable, Hashable {
    case rouk
    case sakura

    var id: String { rawValue }

    /// Full name used by VoiceOver and the picker.
    var displayName: String {
        switch self {
        case .rouk: return "ROUK"
        case .sakura: return "GOLDEN SAKURA"
        }
    }

    /// Compact name for the hero switcher.
    var shortName: String {
        switch self {
        case .rouk: return "ROUK"
        case .sakura: return "SAKURA"
        }
    }

    var objectFile: String { "\(rawValue).obj" }

    /// Feed folder materialized into Caches: `CharacterVault/<rawValue>/`.
    /// The sealed source is downloaded after the feed releases the key.
    var objectURL: URL? {
        CharacterVault.modelURL(self)
    }
}

/// Live SceneKit stage for the home hero. The mesh is loaded with SceneKit,
/// normalised to a one-unit height and shown close and softly lit. The stage
/// stays still unless the user drags it.
struct CharacterStageView: UIViewRepresentable {
    let model: HeroCharacterModel
    let reduceMotion: Bool
    let isActive: Bool
    /// Off by default so the hero and body map keep a fixed pose. Pass `true`
    /// only where an idle turn is explicitly wanted.
    var turntable: Bool = false
    /// The selected player's assembled outfit GLB. When present the stage
    /// shows that export as the whole figure instead of the bundled body.
    var outfit: WornOutfit? = nil
    /// Reports an outfit GLB that could not be parsed so the caller can drop
    /// the cached file and offer a fresh download.
    var onOutfitFailure: (() -> Void)? = nil

    func makeUIView(context: Context) -> CharacterSceneView {
        let view = CharacterSceneView(frame: .zero)
        view.apply(
            model: model,
            reduceMotion: reduceMotion,
            isActive: isActive,
            turntable: turntable,
            outfit: outfit,
            onOutfitFailure: onOutfitFailure
        )
        return view
    }

    func updateUIView(_ uiView: CharacterSceneView, context: Context) {
        uiView.apply(
            model: model,
            reduceMotion: reduceMotion,
            isActive: isActive,
            turntable: turntable,
            outfit: outfit,
            onOutfitFailure: onOutfitFailure
        )
    }
}

final class CharacterSceneView: SCNView, UIGestureRecognizerDelegate {
    private let stageScene = SCNScene()
    private let cameraNode = SCNNode()
    private let modelContainer = SCNNode()
    /// The bundled body lives here so the outfit container survives a body
    /// swap and the two can be shown independently.
    private let bodyContainer = SCNNode()
    private let outfitContainer = SCNNode()
    private var bodyRoot: SCNNode?
    private var modelCache: [HeroCharacterModel: SCNNode] = [:]

    private var requestedModel: HeroCharacterModel?
    private var loadToken = UUID()
    private var appliedOutfit: WornOutfit?
    private var outfitToken = UUID()
    private var outfitFailureHandler: (() -> Void)?

    private var displayLink: CADisplayLink?
    private var lastTimestamp: CFTimeInterval = 0
    private var baseYaw: Float = 0
    private var dragYaw: Float = 0
    private var idleYaw: Float = 0
    private var idleSpeed: Float = 0
    private var idleTime: CFTimeInterval = 0
    private var isDragging = false
    private var reduceMotion = false
    private var isActive = false
    private var turntable = false

    override init(frame: CGRect, options: [String: Any]? = nil) {
        super.init(frame: frame, options: options)
        configure()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configure()
    }

    private func configure() {
        let constrained = AppPerformance.isConstrained
        backgroundColor = .clear
        isOpaque = false
        // A 2–3 GB phone fills the hero at 60 fps with 4x MSAA, HDR and PBR.
        // The lean path keeps the silhouette and drops the per-pixel work.
        antialiasingMode = constrained ? .none : .multisampling4X
        preferredFramesPerSecond = constrained ? 30 : 60
        contentScaleFactor = constrained ? min(UIScreen.main.scale, 2) : UIScreen.main.scale
        rendersContinuously = false
        // On-demand rendering: SceneKit redraws when the scene graph changes.
        // Leaving isPlaying false meant a fixed pose (or a stage whose display
        // link had not started yet) could keep an added mesh off screen.
        isPlaying = true
        allowsCameraControl = false
        autoenablesDefaultLighting = false
        scene = stageScene

        stageScene.background.contents = UIColor.clear
        stageScene.lightingEnvironment.contents = UIColor(
            red: 0.25,
            green: 0.31,
            blue: 0.43,
            alpha: 1
        )
        stageScene.lightingEnvironment.intensity = 0.72
        stageScene.rootNode.addChildNode(cameraNode)
        stageScene.rootNode.addChildNode(modelContainer)

        let camera = SCNCamera()
        camera.fieldOfView = 30
        camera.zNear = 0.01
        camera.zFar = 100
        camera.wantsHDR = !constrained
        camera.wantsExposureAdaptation = false
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, 0, 2.2)
        pointOfView = cameraNode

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

        // The updated hero has no copy over the stage, so the character stays
        // centred and the switcher lives in the top-right corner.
        modelContainer.position = SCNVector3Zero
        modelContainer.addChildNode(bodyContainer)
        modelContainer.addChildNode(outfitContainer)

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.delegate = self
        pan.cancelsTouchesInView = false
        addGestureRecognizer(pan)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(bundleKeyDidChange),
            name: .patchBundleKeyDidChange,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(vaultDidChange),
            name: .characterVaultDidChange,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func addLight(type: SCNLight.LightType, color: UIColor, intensity: CGFloat, position: SCNVector3?) {
        let light = SCNLight()
        light.type = type
        light.color = color
        light.intensity = intensity
        light.castsShadow = false
        let node = SCNNode()
        node.light = light
        if let position = position {
            node.position = position
            node.look(at: SCNVector3Zero)
        }
        stageScene.rootNode.addChildNode(node)
    }

    func apply(
        model: HeroCharacterModel,
        reduceMotion: Bool,
        isActive: Bool,
        turntable: Bool = false,
        outfit: WornOutfit? = nil,
        onOutfitFailure: (() -> Void)? = nil
    ) {
        self.reduceMotion = reduceMotion
        self.isActive = isActive
        self.turntable = turntable
        self.outfitFailureHandler = onOutfitFailure

        if requestedModel != model {
            requestedModel = model
            load(model)
        }

        if outfit != appliedOutfit {
            appliedOutfit = outfit
            rebuildOutfit()
        }

        if reduceMotion || !turntable {
            idleYaw = 0
            idleSpeed = 0
        }
        updateDisplayLink()
    }

    // MARK: Outfit

    /// Parses the assembled FFHub export off the main thread and stands it in
    /// for the bundled character. The export is already fitted to its own body,
    /// so it is scaled uniformly to the stage's one-unit height.
    private func rebuildOutfit() {
        let token = UUID()
        outfitToken = token

        outfitContainer.childNodes.forEach { $0.removeFromParentNode() }
        updateBodyVisibility()

        guard let wanted = appliedOutfit else {
            setNeedsDisplay()
            return
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let model = try? GLBSceneLoader.model(from: wanted.url)

            DispatchQueue.main.async {
                guard let self, self.outfitToken == token else { return }
                guard let model, model.height > 0.001 else {
                    // Keep the bundled body on stage and let the caller drop
                    // the cached file instead of passing the body off as the GLB.
                    self.outfitFailureHandler?()
                    return
                }

                let holder = SCNNode()
                holder.name = "outfit-\(wanted.id)"
                holder.addChildNode(model.node)
                let scale = 1 / model.height
                holder.scale = SCNVector3(Float(scale), Float(scale), Float(scale))
                self.outfitContainer.addChildNode(holder)
                self.updateBodyVisibility()
                self.setNeedsDisplay()
            }
        }
    }

    /// The bundled body only shows while no assembled outfit is on stage.
    private func updateBodyVisibility() {
        bodyRoot?.isHidden = !outfitContainer.childNodes.isEmpty
        bodyContainer.isHidden = !outfitContainer.childNodes.isEmpty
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
        // The imported meshes are normalised to 1 unit tall. Leave comfortable
        // head/foot margin inside the square card instead of filling the frame.
        let distanceV = 0.76 / tan(fovY / 2)
        let fovX = 2 * atan(tan(fovY / 2) * aspect)
        let distanceH = 0.48 / tan(fovX / 2)
        cameraNode.position = SCNVector3(0, 0, Float(max(distanceV, distanceH)))
        cameraNode.look(at: SCNVector3Zero)
    }

    /// The first launch can draw the home stage before the feed releases the
    /// vault key. Retry the mesh once the key lands instead of leaving an
    /// empty stage until the next app launch.
    @objc private func bundleKeyDidChange() {
        DispatchQueue.main.async { [weak self] in
            guard let self, let model = self.requestedModel,
                  self.modelCache[model] == nil else { return }
            self.requestedModel = nil
            self.load(model)
            self.requestedModel = model
        }
    }

    /// The vault arrives after the bundle key on a fresh install. Reload the
    /// hero once the sealed blobs have landed.
    @objc private func vaultDidChange() {
        bundleKeyDidChange()
    }

    private func load(_ model: HeroCharacterModel) {
        if let cached = modelCache[model] {
            install(cached)
            return
        }

        guard let url = model.objectURL else {
            log("hero: \(model.objectFile) missing from the bundle")
            return
        }

        let token = UUID()
        loadToken = token
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let folder = url.deletingLastPathComponent()
            let textures = Self.materialTextures(for: url)
            let imported: SCNScene
            do {
                // The OBJ keeps its texture references relative to the .mtl.
                // Handing the loader the asset folder covers archives where the
                // working directory is not the model directory.
                imported = try SCNScene(
                    url: url,
                    options: [.assetDirectoryURLs: [folder]]
                )
            } catch {
                log("hero: \(model.objectFile) could not be imported — \(error.localizedDescription)")
                return
            }
            DispatchQueue.main.async {
                guard let self = self, self.loadToken == token else { return }
                let root = SCNNode()
                for child in imported.rootNode.childNodes {
                    root.addChildNode(child)
                }
                guard root.childNodes.isEmpty == false else {
                    log("hero: \(model.objectFile) produced no renderable nodes")
                    return
                }
                self.prepare(root, textures: textures)
                self.modelCache[model] = root
                self.install(root)
            }
        }
    }

    /// SceneKit resolves `map_Kd` most of the time, but the resolution happens
    /// at render time and a miss silently paints the mesh white. Reading the
    /// companion `.mtl` up front pins every material name to its texture URL.
    private static func materialTextures(for objectURL: URL) -> [String: URL] {
        let folder = objectURL.deletingLastPathComponent()
        let mtlURL = folder
            .appendingPathComponent(objectURL.deletingPathExtension().lastPathComponent)
            .appendingPathExtension("mtl")
        guard let data = try? Data(contentsOf: mtlURL) else { return [:] }
        let text = String(decoding: data, as: UTF8.self)

        var current: String?
        var map: [String: URL] = [:]
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("newmtl ") {
                current = String(line.dropFirst("newmtl ".count))
            } else if line.hasPrefix("map_Kd "), let name = current {
                let file = String(line.dropFirst("map_Kd ".count))
                let texture = folder.appendingPathComponent(file)
                if FileManager.default.fileExists(atPath: texture.path) {
                    map[name] = texture
                }
            }
        }
        return map
    }

    private func prepare(_ root: SCNNode, textures: [String: URL]) {
        let constrained = AppPerformance.isConstrained
        root.enumerateHierarchy { node, _ in
            guard let geometry = node.geometry else { return }
            for material in geometry.materials {
                if let name = material.name, let texture = textures[name] {
                    material.diffuse.contents = texture
                    material.diffuse.wrapS = .repeat
                    material.diffuse.wrapT = .repeat
                    material.diffuse.mipFilter = .linear
                }
                material.isDoubleSided = true
                material.lightingModel = constrained ? .blinn : .physicallyBased
                material.diffuse.intensity = 1.0
                material.metalness.contents = NSNumber(value: constrained ? 0 : 0.03)
                material.roughness.contents = NSNumber(value: 0.68)
            }
        }

        guard let (minimum, maximum) = geometryBounds(of: root) else {
            log("hero: character geometry has no bounds")
            return
        }
        let height = maximum.y - minimum.y
        guard height > 0 else {
            log("hero: character geometry has zero height")
            return
        }
        let scale = 1.0 / height
        root.scale = SCNVector3(scale, scale, scale)
        root.position = SCNVector3(
            -(minimum.x + maximum.x) * 0.5 * scale,
            -(minimum.y + maximum.y) * 0.5 * scale,
            -(minimum.z + maximum.z) * 0.5 * scale
        )
    }

    /// `SCNNode.boundingBox` only covers the node's own geometry, so the union
    /// is built from every mesh and mapped into the root's space. The OBJ
    /// exports keep the body parts in sibling nodes, not one merged mesh.
    private func geometryBounds(
        of root: SCNNode
    ) -> (minimum: SCNVector3, maximum: SCNVector3)? {
        var minimum = SCNVector3(Float.greatestFiniteMagnitude,
                                 Float.greatestFiniteMagnitude,
                                 Float.greatestFiniteMagnitude)
        var maximum = SCNVector3(-Float.greatestFiniteMagnitude,
                                 -Float.greatestFiniteMagnitude,
                                 -Float.greatestFiniteMagnitude)
        var found = false

        root.enumerateHierarchy { node, _ in
            guard node.geometry != nil else { return }
            let (localMin, localMax) = node.boundingBox
            let corners = [
                SCNVector3(localMin.x, localMin.y, localMin.z),
                SCNVector3(localMin.x, localMin.y, localMax.z),
                SCNVector3(localMin.x, localMax.y, localMin.z),
                SCNVector3(localMin.x, localMax.y, localMax.z),
                SCNVector3(localMax.x, localMin.y, localMin.z),
                SCNVector3(localMax.x, localMin.y, localMax.z),
                SCNVector3(localMax.x, localMax.y, localMin.z),
                SCNVector3(localMax.x, localMax.y, localMax.z)
            ]
            for corner in corners {
                let point = node.convertPosition(corner, to: root)
                minimum.x = min(minimum.x, point.x)
                minimum.y = min(minimum.y, point.y)
                minimum.z = min(minimum.z, point.z)
                maximum.x = max(maximum.x, point.x)
                maximum.y = max(maximum.y, point.y)
                maximum.z = max(maximum.z, point.z)
                found = true
            }
        }

        return found ? (minimum, maximum) : nil
    }

    private func install(_ root: SCNNode) {
        bodyContainer.childNodes.forEach { $0.removeFromParentNode() }
        baseYaw = turntable ? -0.20 : 0
        dragYaw = 0
        idleYaw = 0
        idleSpeed = 0
        idleTime = 0
        root.eulerAngles = SCNVector3Zero

        // Opacity 0 plus an implicit fade only works while the renderer is
        // advancing scene time. A fixed-pose stage keeps `isPlaying` false, so
        // the mesh stayed transparent forever. Be visible first, fade only when
        // the display link is actually running.
        root.opacity = 1
        bodyRoot = root
        bodyContainer.addChildNode(root)
        updateBodyVisibility()
        if displayLink != nil {
            root.opacity = 0
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.42
            root.opacity = 1
            SCNTransaction.commit()
        }

        updateDisplayLink()
        setNeedsDisplay()
    }

    private func updateDisplayLink() {
        // A fixed pose (the patch body map) only needs frames while a finger is
        // turning it. The old link kept rendering a still image at 60 fps.
        let isAnimating = turntable && !reduceMotion
        let shouldRun = isActive && window != nil && (isAnimating || isDragging)
        if shouldRun, displayLink == nil {
            let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
            link.preferredFramesPerSecond = AppPerformance.isConstrained ? 30 : 60
            link.add(to: .main, forMode: .common)
            displayLink = link
            lastTimestamp = 0
            rendersContinuously = true
        } else if !shouldRun, displayLink != nil {
            displayLink?.invalidate()
            displayLink = nil
            rendersContinuously = false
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

        if !reduceMotion, turntable, !isDragging {
            idleTime += Double(delta)
            let target: Float = idleTime > 0.7 ? 0.34 : 0
            idleSpeed += (target - idleSpeed) * min(1, delta * 1.8)
        } else {
            idleSpeed = 0
            if reduceMotion || !turntable { idleYaw = 0 }
        }
        idleYaw += idleSpeed * delta

        let gentleSway = reduceMotion || !turntable ? 0 : Float(sin(link.timestamp * 0.48) * 0.016)
        modelContainer.eulerAngles = SCNVector3(
            gentleSway,
            baseYaw + dragYaw + idleYaw,
            0
        )
        let bob = reduceMotion || !turntable ? 0 : Float(sin(link.timestamp * 0.9) * 0.0035)
        modelContainer.position.y = bob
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
        case .ended, .cancelled, .failed:
            isDragging = false
            idleTime = 0
            updateDisplayLink()
        default:
            break
        }
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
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
