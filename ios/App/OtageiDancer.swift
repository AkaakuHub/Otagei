import RealityKit
import UIKit
import simd

@MainActor
final class OtageiDancer {
    @MainActor
    private struct Arm {
        let shoulder: Entity
        let elbow: Entity

        init(side: Float, body: Entity, color: UIColor) {
            shoulder = Entity()
            shoulder.position = [0.23 * side, 0.18, 0]
            body.addChild(shoulder)
            let upper = OtageiDancer.part(size: [0.12, 0.30, 0.12], color: color)
            upper.position.y = -0.15
            shoulder.addChild(upper)
            elbow = Entity()
            elbow.position.y = -0.30
            shoulder.addChild(elbow)
            let lower = OtageiDancer.part(size: [0.10, 0.26, 0.10], color: color)
            lower.position.y = -0.13
            elbow.addChild(lower)
            let light = ModelEntity(mesh: .generateBox(size: [0.045, 0.23, 0.045]),
                                    materials: [UnlitMaterial(color: side < 0 ? .systemMint : .systemPink)])
            light.position = [0, -0.33, 0.075]
            elbow.addChild(light)
        }

        func pose(lift: Float, outward: Float, bend: Float) {
            shoulder.orientation = simd_quatf(angle: lift, axis: [1, 0, 0]) *
                simd_quatf(angle: outward, axis: [0, 0, 1])
            elbow.orientation = simd_quatf(angle: bend, axis: [1, 0, 0])
        }
    }

    let entity: Entity
    private let body: Entity
    private let left: Arm
    private let right: Arm

    init() {
        let entity = Entity()
        let body = Entity()
        self.entity = entity
        self.body = body
        let color = UIColor(red: 0.20, green: 0.31, blue: 0.46, alpha: 1)
        let chest = Self.part(size: [0.33, 0.44, 0.21], color: color)
        let head = ModelEntity(mesh: .generateSphere(radius: 0.13),
                               materials: [SimpleMaterial(color: .white, isMetallic: false)])
        head.position.y = 0.36
        body.addChild(chest)
        body.addChild(head)
        body.position.y = 1.1
        entity.addChild(body)
        for x in [Float(-0.15), 0.15] {
            let leg = Self.part(size: [0.14, 0.88, 0.15], color: color)
            leg.position = [x, 0.47, 0]
            entity.addChild(leg)
            let foot = Self.part(size: [0.17, 0.08, 0.25], color: .white)
            foot.position = [x, 0.04, 0.045]
            entity.addChild(foot)
        }
        left = Arm(side: -1, body: body, color: color)
        right = Arm(side: 1, body: body, color: color)
    }

    func pose(_ angles: [Float]) {
        body.orientation = simd_quatf(angle: angles[0], axis: [0, 1, 0])
        left.pose(lift: angles[1], outward: angles[2], bend: angles[3])
        right.pose(lift: angles[4], outward: angles[5], bend: angles[6])
    }

    private static func part(size: SIMD3<Float>, color: UIColor) -> ModelEntity {
        ModelEntity(mesh: .generateBox(size: size), materials: [SimpleMaterial(color: color, isMetallic: false)])
    }
}
