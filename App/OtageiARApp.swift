import SwiftUI

@main
struct OtageiARApp: App {
    var body: some Scene {
        WindowGroup { OtageiCameraScreen() }
    }
}

private struct OtageiCameraScreen: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var camera = OtageiCamera()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            OtageiCameraView(camera: camera).ignoresSafeArea()
            if camera.phase == .findingFloor || camera.phase == .floorAvailable {
                Image(systemName: "viewfinder")
                    .font(.system(size: 48, weight: .light))
                    .foregroundStyle(camera.phase == .floorAvailable ? .mint : .white)
                    .accessibilityHidden(true)
            }
            VStack {
                Spacer()
                controls
                    .padding(20)
                    .background(.regularMaterial, in: .rect(cornerRadius: 20))
                    .padding()
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: scenePhase) { _, phase in camera.setActive(phase == .active) }
        .onDisappear { camera.stop() }
    }

    @ViewBuilder private var controls: some View {
        switch camera.phase {
        case .idle:
            Button("ARを開始", systemImage: "camera") { camera.start() }
        case .preparing:
            ProgressView("カメラを準備中")
        case .findingFloor, .floorAvailable:
            Button("床に配置", systemImage: "viewfinder") { camera.place() }
                .disabled(camera.phase != .floorAvailable)
        case .placed:
            HStack {
                Picker("技", selection: $camera.technique) {
                    ForEach(OtageiTechnique.allCases) { technique in
                        Text(technique.title).tag(technique)
                    }
                }
                .pickerStyle(.menu)
                Button(camera.isPlaying ? "一時停止" : "再生",
                       systemImage: camera.isPlaying ? "pause.fill" : "play.fill") {
                    camera.isPlaying.toggle()
                }
                Button("床を選び直す", systemImage: "viewfinder") { camera.removePlacement() }
            }
            .labelStyle(.iconOnly)
        case .failed(let message):
            VStack(spacing: 12) {
                Text(message)
                Button("再試行") { camera.start() }
            }
        }
    }
}
