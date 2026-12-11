import Foundation
import OtageiMotion
import SwiftUI
import UniformTypeIdentifiers

struct MotionSequenceEditor: View {
    @ObservedObject var camera: OtageiCamera
    @Environment(\.dismiss) private var dismiss
    @State private var importing = false
    @State private var exporting = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section("技連") {
                    Button("技連を再生", systemImage: "play.fill") { play(camera.sequence) }
                    Stepper("BPM \(camera.sequence.bpm)", value: Binding(
                        get: { camera.sequence.bpm },
                        set: { bpm in edit { $0.bpm = bpm } }
                    ), in: 40...240)
                    ForEach(camera.sequence.techniques.indices, id: \.self) { index in
                        Text(name(camera.sequence.techniques[index]))
                    }
                    .onDelete { offsets in
                        guard offsets.count < camera.sequence.techniques.count else { return }
                        edit { $0.techniques.remove(atOffsets: offsets) }
                    }
                    .onMove { offsets, destination in
                        edit { $0.techniques.move(fromOffsets: offsets, toOffset: destination) }
                    }
                }
                Section("技 \(camera.catalog?.techniques.count ?? 0)種") {
                    ForEach(camera.catalog?.techniques ?? []) { technique in
                        HStack {
                            Text(technique.name)
                            Spacer()
                            Button("再生", systemImage: "play.fill") {
                                play(MotionSequence(bpm: camera.sequence.bpm, techniques: [technique.id]))
                            }
                            Button("技連に追加", systemImage: "plus") {
                                edit { $0.techniques.append(technique.id) }
                            }
                        }
                        .buttonStyle(.borderless)
                        .labelStyle(.iconOnly)
                    }
                }
                Section {
                    Button("技連を読み込む") { importing = true }
                    Button("技連を書き出す") { exporting = true }
                }
                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
            }
            .navigationTitle("技連")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .confirmationAction) {
                    Button("閉じる") { dismiss() }
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                do {
                    let url = try result.get()
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    let sequence = try JSONDecoder().decode(MotionSequence.self, from: Data(contentsOf: url))
                    try camera.setSequence(sequence)
                    errorMessage = nil
                } catch { errorMessage = error.localizedDescription }
            }
            .fileExporter(isPresented: $exporting, document: SequenceDocument(sequence: camera.sequence),
                          contentType: .json, defaultFilename: "otagei-sequence.json") { result in
                if case .failure(let error) = result { errorMessage = error.localizedDescription }
            }
        }
    }

    private func name(_ id: String) -> String {
        camera.catalog?.techniques.first { $0.id == id }?.name ?? id
    }

    private func edit(_ change: (inout MotionSequence) -> Void) {
        var next = camera.sequence
        change(&next)
        do {
            try camera.setSequence(next)
            errorMessage = nil
        } catch { errorMessage = error.localizedDescription }
    }

    private func play(_ sequence: MotionSequence) {
        do {
            try camera.play(sequence)
            dismiss()
        } catch { errorMessage = error.localizedDescription }
    }
}

private struct SequenceDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    let sequence: MotionSequence

    init(sequence: MotionSequence) {
        self.sequence = sequence
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw MotionError.invalidSequence }
        sequence = try JSONDecoder().decode(MotionSequence.self, from: data)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return FileWrapper(regularFileWithContents: try encoder.encode(sequence))
    }
}
