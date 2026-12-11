import ARKit
import AVFoundation
import OtageiARCore
import OtageiMotion
import QuartzCore
import RealityKit
import SwiftUI
import UIKit
import simd

struct OtageiCameraView: UIViewRepresentable {
    let camera: OtageiCamera

    func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
        let guide = camera.floorGuide
        view.addSubview(guide)
        guide.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            guide.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            guide.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            guide.topAnchor.constraint(equalTo: view.topAnchor),
            guide.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        camera.attach(to: view)
        return view
    }

    func updateUIView(_ uiView: ARView, context: Context) {}
}

@MainActor
final class OtageiCamera: NSObject, ObservableObject, ARSessionDelegate {
    enum Phase: Equatable {
        case idle, preparing, findingFloor, floorAvailable, placed
        case failed(String)
    }

    @Published private(set) var phase = Phase.idle
    @Published private(set) var sequence = MotionSequence(bpm: 120, techniques: [])
    @Published var isPlaying = true

    let floorGuide = ARFloorGuideView()
    private(set) var catalog: MotionCatalog?
    private var track: MotionTrack?
    private weak var view: ARView?
    private var configuration: ARWorldTrackingConfiguration?
    private var dancer: OtageiDancer?
    private var anchor: AnchorEntity?
    private var displayLink: CADisplayLink?
    private var startTask: Task<Void, Never>?
    private var lastFloorQuery = -Double.infinity
    private var lastMotionTimestamp: CFTimeInterval?
    private var motionTime = 0.0
    private var active = true

    override init() {
        super.init()
        do {
            let catalog = try MotionCatalog()
            self.catalog = catalog
            if let saved = UserDefaults.standard.data(forKey: "otagei.sequence") {
                let decoded = try JSONDecoder().decode(MotionSequence.self, from: saved)
                try setSequence(decoded)
            } else {
                try setSequence(MotionSequence(bpm: 120, techniques: catalog.techniques.map(\.id)))
            }
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    func setSequence(_ sequence: MotionSequence) throws {
        guard let catalog else { throw MotionError.invalidCatalog }
        let next = try catalog.track(sequence)
        UserDefaults.standard.set(try JSONEncoder().encode(sequence), forKey: "otagei.sequence")
        self.sequence = sequence
        installTrack(next)
    }

    func play(_ sequence: MotionSequence) throws {
        guard let catalog else { throw MotionError.invalidCatalog }
        installTrack(try catalog.track(sequence))
        isPlaying = true
    }

    private func installTrack(_ next: MotionTrack) {
        track = next
        motionTime = 0
        lastMotionTimestamp = nil
        dancer?.pose(next.pose(at: 0))
    }

    func attach(to view: ARView) {
        self.view = view
        view.session.delegate = self
    }

    func start() {
        guard startTask == nil else { return }
        guard track != nil else {
            phase = .failed(MotionError.invalidCatalog.localizedDescription)
            return
        }
        guard ARWorldTrackingConfiguration.isSupported else {
            phase = .failed("この端末はARの床配置に対応していません。")
            return
        }
        phase = .preparing
        startTask = Task { [weak self] in
            let allowed = await AVCaptureDevice.requestAccess(for: .video)
            guard let self, !Task.isCancelled else { return }
            startTask = nil
            guard allowed else {
                phase = .failed("設定でカメラへのアクセスを許可してください。")
                return
            }
            guard let view else {
                phase = .failed("カメラ画面を準備できませんでした。")
                return
            }
            dancer = OtageiDancer()
            let configuration = ARFloorPlacement.worldTrackingConfiguration()
            self.configuration = configuration
            phase = .findingFloor
            lastFloorQuery = -.infinity
            if active { view.session.run(configuration, options: [.resetTracking, .removeExistingAnchors]) }
            let displayLink = CADisplayLink(target: self, selector: #selector(update))
            displayLink.isPaused = !active
            displayLink.add(to: .main, forMode: .common)
            self.displayLink = displayLink
        }
    }

    func setActive(_ active: Bool) {
        guard self.active != active else { return }
        self.active = active
        displayLink?.isPaused = !active
        lastMotionTimestamp = nil
        if active, let configuration {
            lastFloorQuery = -.infinity
            view?.session.run(configuration)
        } else {
            view?.session.pause()
        }
    }

    func stop() {
        startTask?.cancel()
        startTask = nil
        displayLink?.invalidate()
        displayLink = nil
        view?.session.pause()
        floorGuide.reset()
        if let anchor { view?.scene.removeAnchor(anchor) }
        anchor = nil
        configuration = nil
        dancer = nil
        phase = .idle
    }

    func place() {
        guard phase == .floorAvailable, let view, let dancer, let track else { return }
        guard let frame = view.session.currentFrame, case .normal = frame.camera.trackingState,
              let floor = ARFloorPlacement.candidate(in: frame, session: view.session) else {
            phase = .findingFloor
            return
        }
        let anchor = AnchorEntity(world: floor.pose)
        anchor.addChild(dancer.entity)
        motionTime = 0
        lastMotionTimestamp = nil
        dancer.pose(track.pose(at: motionTime))
        view.scene.addAnchor(anchor)
        floorGuide.reset()
        self.anchor = anchor
        isPlaying = true
        phase = .placed
    }

    func removePlacement() {
        if let anchor { view?.scene.removeAnchor(anchor) }
        anchor = nil
        lastFloorQuery = -.infinity
        phase = .findingFloor
    }

    @objc private func update(_ link: CADisplayLink) {
        guard let view, let frame = view.session.currentFrame else { return }
        if phase == .placed {
            let previous = lastMotionTimestamp ?? link.timestamp
            lastMotionTimestamp = link.timestamp
            if isPlaying, let track, case .normal = frame.camera.trackingState {
                motionTime += link.timestamp - previous
                dancer?.pose(track.pose(at: motionTime))
            }
            return
        }
        guard phase == .findingFloor || phase == .floorAvailable else { return }
        if frame.timestamp - lastFloorQuery >= 0.125 {
            lastFloorQuery = frame.timestamp
            let next: Phase
            if case .normal = frame.camera.trackingState,
               let floor = ARFloorPlacement.candidate(in: frame, session: view.session) {
                floorGuide.show(floor.guide)
                next = .floorAvailable
            } else {
                floorGuide.hide()
                next = .findingFloor
            }
            if phase != next { phase = next }
        }
        let size = view.bounds.size
        guard size.width > 0, size.height > 0 else { return }
        let orientation = view.window?.windowScene?.interfaceOrientation ?? .portrait
        let projection = frame.camera.projectionMatrix(for: orientation, viewportSize: size, zNear: 0.01, zFar: 100)
        floorGuide.display(clipFromWorld: projection * frame.camera.viewMatrix(for: orientation),
                           viewport: size, now: CACurrentMediaTime())
    }

    nonisolated func session(_ session: ARSession, didFailWithError error: Error) {
        let message = error.localizedDescription
        Task { @MainActor [weak self] in
            guard let self, configuration != nil else { return }
            stop()
            phase = .failed(message)
        }
    }
}
