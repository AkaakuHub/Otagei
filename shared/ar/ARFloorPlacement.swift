import ARKit
import CoreGraphics
import simd

public enum ARFloorPlacement {
    public struct Surface {
        public let pose: simd_float4x4
        public let extent: SIMD2<Float>
        public let boundary: [SIMD4<Float>]?
    }

    public struct Candidate {
        public let pose: simd_float4x4
        public let guide: Surface
    }

    @MainActor
    public static func worldTrackingConfiguration() -> ARWorldTrackingConfiguration {
        let configuration = ARWorldTrackingConfiguration()
        configuration.planeDetection = [.horizontal]
        configuration.videoHDRAllowed = false
        configuration.isLightEstimationEnabled = true
        return configuration
    }

    @MainActor
    public static func candidate(in frame: ARFrame, session: ARSession) -> Candidate? {
        let center = CGPoint(x: 0.5, y: 0.5)
        let known = frame.raycastQuery(from: center, allowing: .existingPlaneGeometry, alignment: .horizontal)
        let camera = frame.camera.transform
        if let floor = candidate(in: session.raycast(known), camera: camera) { return floor }
        let estimated = frame.raycastQuery(from: center, allowing: .estimatedPlane, alignment: .horizontal)
        return candidate(in: session.raycast(estimated), camera: camera)
    }

    private static func candidate(in results: [ARRaycastResult], camera: simd_float4x4) -> Candidate? {
        let cameraPosition = position(camera.columns.3)
        for result in results {
            let hit = result.worldTransform
            let origin = position(hit.columns.3)
            var up = simd_normalize(position(hit.columns.1))
            if up.y < 0 { up = -up }
            guard up.y >= 0.7, cameraPosition.y > origin.y else { continue }

            let plane = result.anchor as? ARPlaneAnchor
            if let plane, plane.classification != .floor, plane.classification != .none { continue }

            let offset = cameraPosition - origin
            var forwardOnPlane = offset - simd_dot(offset, up) * up
            if simd_length_squared(forwardOnPlane) <= 0.01 {
                forwardOnPlane = simd_cross(position(camera.columns.0), up)
            }
            guard simd_length_squared(forwardOnPlane) > 0.01 else { continue }
            let forward = simd_normalize(forwardOnPlane)
            let right = simd_normalize(simd_cross(up, forward))
            let pose = simd_float4x4(
                SIMD4(right, 0), SIMD4(up, 0), SIMD4(forward, 0), SIMD4(origin, 1)
            )
            if let plane {
                let extent = plane.planeExtent
                var guide = plane.transform * simd_float4x4(
                    simd_quatf(angle: extent.rotationOnYAxis, axis: SIMD3(0, 1, 0))
                )
                guide.columns.3 = plane.transform * SIMD4(plane.center, 1)
                let boundary = plane.geometry.boundaryVertices.map { plane.transform * SIMD4($0, 1) }
                return Candidate(pose: pose, guide: Surface(
                    pose: guide, extent: SIMD2(extent.width, extent.height), boundary: boundary
                ))
            }
            return Candidate(pose: pose, guide: Surface(pose: pose, extent: SIMD2(1.2, 1.2), boundary: nil))
        }
        return nil
    }

    private static func position(_ column: SIMD4<Float>) -> SIMD3<Float> {
        SIMD3(column.x, column.y, column.z)
    }
}
