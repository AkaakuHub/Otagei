import Foundation

public struct Technique: Codable, Identifiable, Sendable {
    public struct Key: Codable, Sendable {
        public let beat: Double
        public let pose: [Double]
    }

    public let id: String
    public let name: String
    public let beats: Double
    public let keys: [Key]
}

public struct MotionSequence: Codable, Sendable {
    public var bpm: Int
    public var techniques: [String]

    public init(bpm: Int, techniques: [String]) {
        self.bpm = bpm
        self.techniques = techniques
    }
}

public enum MotionError: LocalizedError {
    case invalidCatalog, invalidSequence

    public var errorDescription: String? {
        switch self {
        case .invalidCatalog: "技データを読み込めませんでした。"
        case .invalidSequence: "技連のBPMまたは技を確認してください。"
        }
    }
}

public struct MotionCatalog: Sendable {
    public let techniques: [Technique]
    private let byID: [String: Technique]

    public init() throws {
        guard let url = Bundle.module.url(forResource: "techniques", withExtension: "json") else {
            throw MotionError.invalidCatalog
        }
        let entries = try JSONDecoder().decode([Technique].self, from: Data(contentsOf: url))
        var indexed: [String: Technique] = [:]
        for entry in entries {
            guard !entry.id.isEmpty, !entry.name.isEmpty, entry.beats.isFinite, entry.beats > 0,
                  entry.keys.count >= 2, entry.keys.first?.beat == 0, indexed[entry.id] == nil else {
                throw MotionError.invalidCatalog
            }
            var previous = -Double.infinity
            for key in entry.keys {
                guard key.beat > previous, key.beat < entry.beats, key.pose.count == 7,
                      key.pose.allSatisfy({ $0.isFinite }) else { throw MotionError.invalidCatalog }
                previous = key.beat
            }
            indexed[entry.id] = entry
        }
        guard !entries.isEmpty else { throw MotionError.invalidCatalog }
        techniques = entries
        byID = indexed
    }

    public func validate(_ sequence: MotionSequence) throws {
        guard (40...240).contains(sequence.bpm), !sequence.techniques.isEmpty,
              sequence.techniques.allSatisfy({ byID[$0] != nil }) else { throw MotionError.invalidSequence }
    }

    public func track(_ sequence: MotionSequence) throws -> MotionTrack {
        try validate(sequence)
        return MotionTrack(bpm: sequence.bpm, techniques: sequence.techniques.compactMap { byID[$0] })
    }
}

public struct MotionTrack: Sendable {
    let bpm: Int
    let techniques: [Technique]

    public func pose(at seconds: Double) -> [Float] {
        let length = techniques.reduce(0) { $0 + $1.beats }
        let elapsed = seconds.isFinite ? max(seconds, 0) : 0
        var beat = elapsed.truncatingRemainder(dividingBy: length * 60 / Double(bpm)) * Double(bpm) / 60
        for (index, technique) in techniques.enumerated() {
            if beat >= technique.beats, index < techniques.count - 1 {
                beat -= technique.beats
                continue
            }
            let next = techniques[(index + 1) % techniques.count]
            let upper = technique.keys.firstIndex { $0.beat > beat } ?? technique.keys.count
            let left = technique.keys[upper - 1]
            let right = upper < technique.keys.count
                ? technique.keys[upper]
                : Technique.Key(beat: technique.beats, pose: next.keys[0].pose)
            let fraction = (beat - left.beat) / (right.beat - left.beat)
            let mix = fraction * fraction * (3 - 2 * fraction)
            return zip(left.pose, right.pose).map { pair in
                let (a, b) = pair
                return Float((a + (b - a) * mix) * .pi / 180)
            }
        }
        return techniques[0].keys[0].pose.map { Float($0 * .pi / 180) }
    }
}
