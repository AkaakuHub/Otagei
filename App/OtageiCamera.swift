import ARKit
import AVFoundation
import OtageiARCore
import QuartzCore
import RealityKit
import SwiftUI

struct OtageiCameraView: UIViewRepresentable {
    let camera: OtageiCamera

    func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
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
    @Published var technique = OtageiTechnique.cross {
        didSet {
            guard technique != oldValue else { return }
            motionTime = 0
            dancer?.pose(technique, at: 0)
        }
    }
    @Published var isPlaying = true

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

    func attach(to view: ARView) {
        self.view = view
        view.session.delegate = self
    }

    func start() {
        guard startTask == nil else { return }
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
        if let anchor { view?.scene.removeAnchor(anchor) }
        anchor = nil
        configuration = nil
        dancer = nil
        phase = .idle
    }

    func place() {
        guard phase == .floorAvailable, let view, let dancer else { return }
        guard let frame = view.session.currentFrame, case .normal = frame.camera.trackingState,
              let floor = ARFloorPlacement.candidate(in: frame, session: view.session) else {
            phase = .findingFloor
            return
        }
        let anchor = AnchorEntity(world: floor.pose)
        anchor.addChild(dancer.entity)
        motionTime = 0
        lastMotionTimestamp = nil
        dancer.pose(technique, at: motionTime)
        view.scene.addAnchor(anchor)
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
        guard let session = view?.session, let frame = session.currentFrame else { return }
        if phase == .placed {
            let previous = lastMotionTimestamp ?? link.timestamp
            lastMotionTimestamp = link.timestamp
            if isPlaying, case .normal = frame.camera.trackingState {
                motionTime += link.timestamp - previous
                dancer?.pose(technique, at: motionTime)
            }
            return
        }
        guard phase == .findingFloor || phase == .floorAvailable,
              frame.timestamp - lastFloorQuery >= 0.125 else { return }
        lastFloorQuery = frame.timestamp
        let next: Phase
        if case .normal = frame.camera.trackingState,
           ARFloorPlacement.candidate(in: frame, session: session) != nil {
            next = .floorAvailable
        } else {
            next = .findingFloor
        }
        if phase != next { phase = next }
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
