import SceneKit
import simd
import SwiftUI
import UIKit

// MARK: - Asset

/// Areas, camera focus and spot positions exported by tools/body-model/export_asset.py.
struct BodySiteManifest: Decodable {
    struct Area: Decodable, Identifiable {
        struct Spot: Decodable {
            let id: String
            let p: [Float]
            let n: [Float]
        }
        let id: String
        let region: BodyRegion
        let side: BodySide?
        /// Body rotation (degrees about +y) that faces this area to the camera.
        let yaw: Double
        let center: [Float]
        /// Half of the visible height, in metres, when zoomed into this area.
        let halfHeight: Double
        let spots: [Spot]
    }
    struct Zone: Decodable {
        let mesh: String
        let rim: String
        let area: String
        let color: [Double]
    }
    let version: Int
    let areas: [Area]
    let zones: [Zone]
}

enum BodyAsset {
    /// Reads `InjectionBodyMesh` (binary meshes) and `InjectionBodySites` (JSON)
    /// from the asset catalog. Returns nil if either is missing or malformed.
    static func load() -> (meshes: [String: SCNGeometry], manifest: BodySiteManifest)? {
        guard let meshData = NSDataAsset(name: "InjectionBodyMesh")?.data,
              let siteData = NSDataAsset(name: "InjectionBodySites")?.data,
              let manifest = try? JSONDecoder().decode(BodySiteManifest.self, from: siteData),
              let meshes = parseMeshes(meshData), meshes["body"] != nil else { return nil }
        return (meshes, manifest)
    }

    /// "ABM1" | u32 count | count × (u8 nameLen | name | u32 vertexCount | u32 indexCount
    /// | f32 positions[3v] | f32 normals[3v] | u32 indices[i]) — little endian.
    static func parseMeshes(_ raw: Data) -> [String: SCNGeometry]? {
        let data = Data(raw)            // zero-based indices
        var offset = 0
        func read<T: FixedWidthInteger>(_ type: T.Type) -> T? {
            let size = MemoryLayout<T>.size
            guard offset + size <= data.count else { return nil }
            let value = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: T.self) }
            offset += size
            return T(littleEndian: value)
        }
        func bytes(_ count: Int) -> Data? {
            guard count >= 0, offset + count <= data.count else { return nil }
            defer { offset += count }
            return data.subdata(in: offset..<(offset + count))
        }
        guard bytes(4) == Data("ABM1".utf8), let count = read(UInt32.self), count < 256 else { return nil }
        var meshes: [String: SCNGeometry] = [:]
        for _ in 0..<count {
            guard let nameLength = read(UInt8.self), let nameData = bytes(Int(nameLength)),
                  let vertexCount = read(UInt32.self), let indexCount = read(UInt32.self),
                  vertexCount > 0, indexCount % 3 == 0,
                  let positions = bytes(Int(vertexCount) * 12), let normals = bytes(Int(vertexCount) * 12),
                  let indices = bytes(Int(indexCount) * 4) else { return nil }
            let name = String(decoding: nameData, as: UTF8.self)
            let positionSource = SCNGeometrySource(data: positions, semantic: .vertex, vectorCount: Int(vertexCount),
                                                   usesFloatComponents: true, componentsPerVector: 3, bytesPerComponent: 4,
                                                   dataOffset: 0, dataStride: 12)
            let normalSource = SCNGeometrySource(data: normals, semantic: .normal, vectorCount: Int(vertexCount),
                                                 usesFloatComponents: true, componentsPerVector: 3, bytesPerComponent: 4,
                                                 dataOffset: 0, dataStride: 12)
            let element = SCNGeometryElement(data: indices, primitiveType: .triangles,
                                             primitiveCount: Int(indexCount) / 3, bytesPerIndex: 4)
            guard name == "body" else { continue }      // areas are painted on, see BodyZone
            meshes[name] = SCNGeometry(sources: [positionSource, normalSource], elements: [element])
        }
        return offset == data.count ? meshes : nil
    }
}

/// The tappable shapes on the body, in metres, matching tools/body-model/body3d.py.
/// They are painted in the skin's shader, so their edges stay smooth at any zoom.
struct BodyZone {
    enum Shape {
        case ellipsoid(center: SIMD3<Float>, radii: SIMD3<Float>)
        /// One quarter of the ring around the navel.
        case quadrant(x: Float, y: Float)
    }
    let area: String
    /// Spot ids in this zone start with this.
    let prefix: String
    let shape: Shape

    static let navel = SIMD2<Float>(0, 1.085)
    static let ring = SIMD2<Float>(0.105, 0.095)

    static let all: [BodyZone] = {
        let sided: [(String, SIMD3<Float>, SIMD3<Float>)] = [
            ("delt", [0.22, 1.32, -0.012], [0.04, 0.05, 0.075]),
            ("tricep", [0.238, 1.19, -0.058], [0.045, 0.075, 0.035]),
            ("flank", [0.135, 1.06, -0.02], [0.04, 0.045, 0.06]),
            ("ventroglute", [0.165, 0.925, 0.012], [0.038, 0.048, 0.05]),
            ("dorsoglute", [0.095, 0.975, -0.13], [0.055, 0.04, 0.05]),
            ("thigh", [0.15, 0.68, 0.05], [0.04, 0.1, 0.06])
        ]
        var zones: [BodyZone] = []
        for (side, sign) in [("left", Float(1)), ("right", Float(-1))] {
            for (region, center, radii) in sided {
                zones.append(BodyZone(area: "\(region).\(side)", prefix: "\(region).\(side).",
                                      shape: .ellipsoid(center: SIMD3(center.x * sign, center.y, center.z), radii: radii)))
            }
        }
        for (vertical, y) in [("upper", Float(1)), ("lower", Float(-1))] {
            for (side, x) in [("left", Float(1)), ("right", Float(-1))] {
                zones.append(BodyZone(area: "abdomen", prefix: "abdomen.\(side).\(vertical).", shape: .quadrant(x: x, y: y)))
            }
        }
        return zones
    }()

    /// Below 1 is inside the shape.
    func distance(to p: SIMD3<Float>) -> Float {
        switch shape {
        case .ellipsoid(let center, let radii): return simd_length((p - center) / radii)
        case .quadrant(let x, let y):
            let d = SIMD2(p.x, p.y) - Self.navel
            guard p.z > 0.02, d.x * x >= 0, d.y * y >= 0 else { return .infinity }
            return simd_length(d / Self.ring)
        }
    }

    /// Paints every zone: pale when unused, deeper cobalt with more logs, and a thin white edge.
    static func shader() -> String {
        func f(_ value: Float) -> String { String(format: "%.4f", value) }
        func value(_ name: String, _ index: Int) -> String { "\(name)\(index / 4).\(["x", "y", "z", "w"][index % 4])" }
        var arguments = "", body = ""
        for group in 0..<4 { arguments += "float4 heat\(group);\nfloat4 glow\(group);\n" }
        for (index, zone) in all.enumerated() {
            let heat = value("heat", index), glow = value("glow", index)
            switch zone.shape {
            case .ellipsoid(let c, let r):
                body += """
                m = length((p - float3(\(f(c.x)), \(f(c.y)), \(f(c.z)))) / float3(\(f(r.x)), \(f(r.y)), \(f(r.z))));
                w = clamp(fwidth(m), 0.0005, 0.2);
                inside = 1.0 - smoothstep(1.0 - w, 1.0 + w, m);
                rim = smoothstep(0.93 - w, 0.93 + w, m);
                tone = mix(mix(pale, strong, \(heat)), edge, rim);
                skin = mix(skin, tone, inside * \(glow));

                """
            case .quadrant(let x, let y):
                body += """
                inside = ring * step(0.0, d.x * \(f(x))) * step(0.0, d.y * \(f(y)));
                tone = mix(mix(pale, strong, \(heat)), edge, ringRim);
                skin = mix(skin, tone, inside * \(glow));

                """
            }
        }
        return """
        #pragma arguments
        \(arguments)
        #pragma body
        float3 p = (scn_node.inverseModelViewTransform * float4(_surface.position, 1.0)).xyz;
        float3 facing = (scn_node.inverseModelViewTransform * float4(_surface.normal, 0.0)).xyz;
        float3 skin = _surface.diffuse.rgb;
        float3 pale = float3(0.560, 0.660, 0.930);
        float3 strong = float3(0.020, 0.070, 0.640);
        float3 edge = float3(1.0, 1.0, 1.0);
        float m, w, inside, rim;
        float3 tone;
        float2 d = p.xy - float2(\(f(navel.x)), \(f(navel.y)));
        float rr = length(d / float2(\(f(ring.x)), \(f(ring.y))));
        float hole = length(d);
        float2 gap = abs(d);
        float wr = clamp(fwidth(rr), 0.0005, 0.2), wh = clamp(fwidth(hole), 0.0001, 0.02);
        float ring = smoothstep(0.30, 0.42, facing.z) * step(0.02, p.z)
            * (1.0 - smoothstep(1.0 - wr, 1.0 + wr, rr)) * smoothstep(0.032 - wh, 0.032 + wh, hole)
            * smoothstep(0.0036 - wh, 0.0036 + wh, gap.x) * smoothstep(0.0036 - wh, 0.0036 + wh, gap.y);
        float ringRim = max(smoothstep(0.95 - wr, 0.95 + wr, rr), 1.0 - smoothstep(0.0352 - wh, 0.0352 + wh, hole));
        \(body)
        _surface.diffuse.rgb = skin;
        """
    }
}

// MARK: - Scene model

/// Owns the SceneKit scene for the injection-site picker: spinning, tapping
/// an area, zooming the camera to it and projecting its spots to the screen.
@MainActor
@Observable
final class BodySceneModel {
    static let fullCenter = SIMD2<Float>(0, 0.86)
    static let fullHalfHeight: Double = 0.95
    static let focusDuration: Double = 0.42

    private(set) var isAvailable = false
    private(set) var focusedArea: BodySiteManifest.Area?
    /// Spot id → point in the SceneKit view's coordinate space, for the overlay.
    private(set) var spotPoints: [String: CGPoint] = [:]
    private(set) var spotsVisible = false
    private(set) var isAnimating = false
    /// Current body rotation in radians. 0 = front.
    private(set) var yaw: Double = 0
    /// Bumps when the SceneKit view resizes, so overlays re-project.
    private(set) var layoutRevision = 0
    var reduceMotion = false

    let scene = SCNScene()
    private let bodyRoot = SCNNode()
    private let cameraNode = SCNNode()
    @ObservationIgnored private var skin: SCNMaterial?
    @ObservationIgnored private(set) var areas: [String: BodySiteManifest.Area] = [:]
    @ObservationIgnored weak var view: SCNView?
    @ObservationIgnored private var dragStartYaw: Double?
    @ObservationIgnored private var yawBeforeFocus: Double = 0

    init() {
        buildCamera()
        buildLights()
        scene.rootNode.addChildNode(bodyRoot)
        guard let loaded = BodyAsset.load() else { return }
        let meshes = loaded.meshes, manifest = loaded.manifest
        areas = Dictionary(uniqueKeysWithValues: manifest.areas.map { ($0.id, $0) })

        let body = SCNNode(geometry: meshes["body"])
        body.name = "body"
        let skin = Self.skinMaterial()
        skin.shaderModifiers = [.surface: BodyZone.shader()]
        body.geometry?.firstMaterial = skin
        bodyRoot.addChildNode(body)
        self.skin = skin
        shade(SpotHeat())
        highlight(area: nil)
        isAvailable = true
    }

    // MARK: Look

    private func buildCamera() {
        let camera = SCNCamera()
        camera.usesOrthographicProjection = true
        camera.orthographicScale = Self.fullHalfHeight
        camera.zNear = 0.1
        camera.zFar = 10
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(Self.fullCenter.x, Self.fullCenter.y, 3)
        scene.rootNode.addChildNode(cameraNode)
    }

    private func buildLights() {
        func light(_ type: SCNLight.LightType, _ intensity: CGFloat, from position: SCNVector3?) {
            let light = SCNLight()
            light.type = type
            light.intensity = intensity
            light.color = UIColor.white
            let node = SCNNode()
            node.light = light
            if let position {
                node.position = position
                node.look(at: SCNVector3(0, 0.9, 0))
            }
            scene.rootNode.addChildNode(node)
        }
        light(.ambient, 470, from: nil)
        light(.directional, 470, from: SCNVector3(-1.5, 2.4, 2.2))   // key, upper left front
        light(.directional, 90, from: SCNVector3(1.8, 0.9, 1.8))     // fill
        light(.directional, 420, from: SCNVector3(1.6, 1.8, -2.0))   // edges, from behind
        light(.directional, 260, from: SCNVector3(-1.8, 1.4, -1.8))
    }

    /// A cool porcelain figure: nobody's skin, and quiet enough for the areas to read.
    private static func skinMaterial() -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .blinn
        m.diffuse.contents = UIColor(red: 0.90, green: 0.915, blue: 0.965, alpha: 1)
        m.specular.contents = UIColor(white: 0.16, alpha: 1)
        m.shininess = 0.22
        return m
    }

    /// Shades each zone by how often it appears in the person's own logs.
    func shade(_ heat: SpotHeat) {
        let totals = BodyZone.all.map { zone in
            heat.counts.reduce(0) { $0 + ($1.key.id.hasPrefix(zone.prefix) ? $1.value : 0) }
        }
        let most = Double(max(totals.max() ?? 0, 1))
        setZoneValues("heat", totals.map { $0 == 0 ? 0 : Float(0.3 + 0.7 * Double($0) / most) })
    }

    /// Fades every zone except the one being looked at. Nil shows them all.
    private func highlight(area: String?) {
        setZoneValues("glow", BodyZone.all.map { area == nil || $0.area == area ? 1 : 0.16 })
    }

    private func setZoneValues(_ name: String, _ values: [Float]) {
        for group in 0..<4 {
            let v = Array(values[(group * 4)..<(group * 4 + 4)])
            skin?.setValue(NSValue(scnVector4: SCNVector4(v[0], v[1], v[2], v[3])), forKey: "\(name)\(group)")
        }
    }

    // MARK: Spin

    /// Front / Back / Left side / Right side, from the person's perspective.
    var viewLabel: String {
        var degrees = (yaw * 180 / .pi).truncatingRemainder(dividingBy: 360)
        if degrees < 0 { degrees += 360 }
        if degrees < 45 || degrees > 315 { return "Front" }
        if degrees > 135 && degrees < 225 { return "Back" }
        return degrees > 180 ? "Left side" : "Right side"
    }

    func drag(translation: CGFloat) {
        guard focusedArea == nil, !isAnimating else { return }
        if dragStartYaw == nil {
            // A coast may still be in flight. Start from the on-screen angle, not the target.
            let presented = Double(bodyRoot.presentation.eulerAngles.y)
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0
            bodyRoot.eulerAngles.y = Float(presented)
            SCNTransaction.commit()
            dragStartYaw = presented
            yaw = presented
        }
        setYaw((dragStartYaw ?? 0) + Double(translation) * 0.012)
    }

    func endDrag(velocity: CGFloat) {
        guard dragStartYaw != nil else { return }
        dragStartYaw = nil
        guard !reduceMotion, abs(velocity) >= 120 else { return }
        let target = yaw + Double(velocity) * 0.012 * 0.22
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.35
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(controlPoints: 0.23, 1, 0.32, 1)
        bodyRoot.eulerAngles.y = Float(target)
        SCNTransaction.commit()
        yaw = target
    }

    /// Shows the other side, for people who can't or don't want to drag.
    func turnAround() {
        guard focusedArea == nil, !isAnimating else { return }
        let facingFront = cos(yaw) >= 0
        let target = Self.nearestAngle(to: facingFront ? .pi : 0, from: yaw)
        animate { self.bodyRoot.eulerAngles.y = Float(target) } completion: { self.yaw = target }
    }

    private func setYaw(_ value: Double) {
        yaw = value
        bodyRoot.eulerAngles.y = Float(value)
    }

    // MARK: Tap

    /// The area under a tap in the SceneKit view, if any.
    func area(at point: CGPoint) -> BodySiteManifest.Area? {
        guard let view else { return nil }
        guard let hit = view.hitTest(point, options: [.searchMode: SCNHitTestSearchMode.closest.rawValue]).first else { return nil }
        let local = SIMD3<Float>(Float(hit.localCoordinates.x), Float(hit.localCoordinates.y), Float(hit.localCoordinates.z))
        // A little generous around the smaller shapes, so they are easy to tap.
        let nearest = BodyZone.all.map { (zone: $0, distance: $0.distance(to: local)) }.min { $0.distance < $1.distance }
        guard let nearest, nearest.distance < (nearest.zone.area == "abdomen" ? 1.1 : 1.4) else { return nil }
        return areas[nearest.zone.area]
    }

    // MARK: Focus

    func focus(areaID: String) {
        guard let area = areas[areaID] else { return }
        focus(area)
    }

    func focus(_ area: BodySiteManifest.Area) {
        guard !isAnimating, focusedArea?.id != area.id else { return }
        if focusedArea == nil { yawBeforeFocus = yaw }
        focusedArea = area
        spotsVisible = false
        spotPoints = [:]
        let targetYaw = Self.nearestAngle(to: area.yaw * .pi / 180, from: yaw)
        let center = Self.rotate(SIMD3(area.center[0], area.center[1], area.center[2]), by: targetYaw)
        animate {
            self.bodyRoot.eulerAngles.y = Float(targetYaw)
            self.cameraNode.position = SCNVector3(center.x, center.y, 3)
            self.cameraNode.camera?.orthographicScale = area.halfHeight
            self.highlight(area: area.id)
        } completion: {
            self.yaw = targetYaw
            self.refreshSpotPoints()
            self.spotsVisible = true
        }
    }

    func showWholeBody() {
        guard focusedArea != nil, !isAnimating else { return }
        focusedArea = nil
        spotsVisible = false
        spotPoints = [:]
        let targetYaw = Self.nearestAngle(to: yawBeforeFocus, from: yaw)
        animate {
            self.bodyRoot.eulerAngles.y = Float(targetYaw)
            self.cameraNode.position = SCNVector3(Self.fullCenter.x, Self.fullCenter.y, 3)
            self.cameraNode.camera?.orthographicScale = Self.fullHalfHeight
            self.highlight(area: nil)
        } completion: {
            self.yaw = targetYaw
        }
    }

    private func animate(_ changes: @escaping () -> Void, completion: @escaping @MainActor () -> Void) {
        isAnimating = true
        SCNTransaction.begin()
        SCNTransaction.animationDuration = reduceMotion ? 0 : Self.focusDuration
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(controlPoints: 0.77, 0, 0.175, 1)
        SCNTransaction.completionBlock = {
            Task { @MainActor in
                self.isAnimating = false
                completion()
            }
        }
        changes()
        SCNTransaction.commit()
    }

    func viewDidResize() {
        layoutRevision += 1
        refreshSpotPoints()
    }

    /// Where an area's centre sits in the view in the whole-body view, or nil
    /// if it faces away from the camera. Reads `yaw` and `layoutRevision` so a
    /// SwiftUI overlay follows spins and resizes.
    func areaPoint(_ areaID: String) -> CGPoint? {
        _ = layoutRevision
        guard let view, view.bounds.width > 0, focusedArea == nil, let area = areas[areaID] else { return nil }
        let facing = cos(yaw - area.yaw * .pi / 180)
        guard facing > 0.35 else { return nil }
        let p = Self.rotate(SIMD3(area.center[0], area.center[1], area.center[2]), by: yaw)
        let projected = view.projectPoint(SCNVector3(p.x, p.y, p.z))
        return CGPoint(x: CGFloat(projected.x), y: CGFloat(projected.y))
    }

    /// Where one spot sits in the whole-body view, or nil while it faces away.
    func spotPoint(_ spot: InjectionSpot) -> CGPoint? {
        _ = layoutRevision
        guard let view, view.bounds.width > 0, focusedArea == nil, let raw = rawSpot(spot) else { return nil }
        guard Self.rotate(SIMD3(raw.n[0], raw.n[1], raw.n[2]), by: yaw).z > 0.12 else { return nil }
        let p = Self.rotate(SIMD3(raw.p[0], raw.p[1], raw.p[2]), by: yaw)
        let projected = view.projectPoint(SCNVector3(p.x, p.y, p.z))
        return CGPoint(x: CGFloat(projected.x), y: CGFloat(projected.y))
    }

    private func rawSpot(_ spot: InjectionSpot) -> BodySiteManifest.Area.Spot? {
        areas[spot.areaID]?.spots.first { $0.id == spot.id }
    }

    /// Turns the whole body to the side that shows these spots best, newest first.
    func face(_ spots: [InjectionSpot], animated: Bool) {
        guard focusedArea == nil, !isAnimating, !spots.isEmpty else { return }
        let views: [Double] = [0, .pi, .pi / 5, -.pi / 5, .pi * 0.8, -.pi * 0.8, .pi / 2, -.pi / 2]
        func score(_ angle: Double) -> Float {
            spots.enumerated().reduce(0) { total, item in
                guard let raw = rawSpot(item.element) else { return total }
                let facing = Self.rotate(SIMD3(raw.n[0], raw.n[1], raw.n[2]), by: angle).z
                return total + (facing > 0.3 ? 1 / Float(item.offset + 1) : 0)
            }
        }
        // Straight on wins a tie, so the body only turns when it shows more.
        let scores = views.map(score)
        guard let best = scores.max(), let index = scores.firstIndex(where: { $0 > best - 0.01 }) else { return }
        let target = Self.nearestAngle(to: views[index], from: yaw)
        guard animated else { return setYaw(target) }
        animate { self.bodyRoot.eulerAngles.y = Float(target) } completion: { self.yaw = target }
    }

    /// Re-projects the focused area's spots; call after the camera settles or the view resizes.
    func refreshSpotPoints() {
        guard let view, let area = focusedArea else { return }
        var points: [String: CGPoint] = [:]
        for spot in area.spots {
            let p = Self.rotate(SIMD3(spot.p[0], spot.p[1], spot.p[2]), by: yaw)
            let n = Self.rotate(SIMD3(spot.n[0], spot.n[1], spot.n[2]), by: yaw)
            guard n.z > 0.05 else { continue }      // facing away from the camera
            let projected = view.projectPoint(SCNVector3(p.x, p.y, p.z))
            points[spot.id] = CGPoint(x: CGFloat(projected.x), y: CGFloat(projected.y))
        }
        spotPoints = points
    }

    // MARK: Math

    /// SceneKit rotation about +y: x' = x cos θ + z sin θ, z' = −x sin θ + z cos θ.
    static func rotate(_ p: SIMD3<Float>, by yaw: Double) -> SIMD3<Float> {
        let c = Float(cos(yaw)), s = Float(sin(yaw))
        return SIMD3(p.x * c + p.z * s, p.y, -p.x * s + p.z * c)
    }

    /// `target` shifted by whole turns to be as close as possible to `current`.
    static func nearestAngle(to target: Double, from current: Double) -> Double {
        let turn = 2 * Double.pi
        return target + (((current - target) / turn).rounded()) * turn
    }
}

// MARK: - View

/// SceneKit view hosting the body. Drag spins it; tapping an area calls `onTapArea`.
struct BodySceneView: UIViewRepresentable {
    var model: BodySceneModel
    var background: UIColor
    var onTapArea: (BodySiteManifest.Area) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> SCNView {
        let view = LayoutAwareSCNView(frame: .zero)
        // Re-project spots once the view has its new bounds (rotation, resize);
        // SwiftUI's size change arrives before SceneKit's viewport updates.
        view.onResize = { [weak model] in model?.viewDidResize() }
        view.scene = model.scene
        view.backgroundColor = background
        view.antialiasingMode = .multisampling4X
        view.allowsCameraControl = false
        view.rendersContinuously = false
        view.isPlaying = true
        view.preferredFramesPerSecond = 60
        view.isAccessibilityElement = false
        model.view = view
        view.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap(_:))))
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan(_:)))
        pan.delegate = context.coordinator
        view.addGestureRecognizer(pan)
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.parent = self
        view.backgroundColor = background
    }

    final class LayoutAwareSCNView: SCNView {
        var onResize: (() -> Void)?
        private var lastSize: CGSize = .zero

        override func layoutSubviews() {
            super.layoutSubviews()
            guard bounds.size != lastSize else { return }
            lastSize = bounds.size
            onResize?()
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: BodySceneView
        /// Recent drag samples, so a pause before lift does not coast.
        private var samples: [(time: TimeInterval, x: CGFloat)] = []
        init(_ parent: BodySceneView) { self.parent = parent }

        @objc func tap(_ recognizer: UITapGestureRecognizer) {
            guard let view = recognizer.view else { return }
            if let area = parent.model.area(at: recognizer.location(in: view)) { parent.onTapArea(area) }
        }

        /// Only sideways drags spin the body, so a page that contains it still scrolls.
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y)
        }

        @objc func pan(_ recognizer: UIPanGestureRecognizer) {
            guard let view = recognizer.view else { return }
            switch recognizer.state {
            case .began:
                samples.removeAll()
            case .changed:
                let x = recognizer.translation(in: view).x
                samples.append((ProcessInfo.processInfo.systemUptime, x))
                if samples.count > 6 { samples.removeFirst(samples.count - 6) }
                parent.model.drag(translation: x)
            case .ended:
                parent.model.endDrag(velocity: releaseVelocity())
                samples.removeAll()
            case .cancelled, .failed:
                parent.model.endDrag(velocity: 0)
                samples.removeAll()
            default:
                break
            }
        }

        /// Points per second from the last 80ms. Zero after a rest, and zero for a tiny lift.
        private func releaseVelocity() -> CGFloat {
            guard let last = samples.last else { return 0 }
            let now = ProcessInfo.processInfo.systemUptime
            if now - last.time > 0.08 { return 0 }
            let window = samples.filter { last.time - $0.time <= 0.08 }
            guard let first = window.first, last.time - first.time > 0.008 else { return 0 }
            let velocity = (last.x - first.x) / (last.time - first.time)
            return abs(velocity) < 120 ? 0 : velocity
        }
    }
}
