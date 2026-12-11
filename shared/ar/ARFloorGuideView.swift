import UIKit
import simd

@MainActor
public final class ARFloorGuideView: UIView {
    private let boundaryMask = CAShapeLayer()
    private let bands = (0..<8).map { _ in CAShapeLayer() }
    private var surface: ARFloorPlacement.Surface?
    private var visibleSince: CFTimeInterval?
    private var hiddenSince: CFTimeInterval?

    public init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        clipsToBounds = true
        for (index, band) in bands.enumerated() {
            band.fillColor = nil
            band.strokeColor = UIColor(red: 0.73, green: 0.92, blue: 1, alpha: 1).cgColor
            band.lineWidth = index == bands.count - 1 ? 1.3 : 0.8
            band.opacity = 0
            layer.addSublayer(band)
        }
    }

    public required init?(coder: NSCoder) { nil }

    public func show(_ surface: ARFloorPlacement.Surface) {
        self.surface = surface
        if visibleSince == nil || hiddenSince != nil { visibleSince = CACurrentMediaTime() }
        hiddenSince = nil
    }

    public func hide() {
        if visibleSince != nil && hiddenSince == nil { hiddenSince = CACurrentMediaTime() }
    }

    public func reset() {
        surface = nil
        visibleSince = nil
        hiddenSince = nil
        layer.mask = nil
        for band in bands { band.path = nil; band.opacity = 0 }
    }

    public func display(clipFromWorld: simd_float4x4, viewport: CGSize, now: CFTimeInterval) {
        guard !isHidden, let surface, let visibleSince, surface.extent.x.isFinite, surface.extent.y.isFinite,
              surface.extent.x > 0, surface.extent.y > 0 else { return }
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        let elapsed = now - visibleSince
        let fade = hiddenSince.map { max(0, 1 - (now - $0) / (reduceMotion ? 0.001 : 0.3)) } ?? 1
        if fade == 0 { reset(); return }
        let clip = clipFromWorld * surface.pose
        let count = SIMD2(min(16, max(2, Int(ceil(surface.extent.x / 0.15)))),
                          min(16, max(2, Int(ceil(surface.extent.y / 0.15)))))
        let step = surface.extent / SIMD2(Float(count.x), Float(count.y))
        let origin = -surface.extent / 2
        func project(_ v: SIMD4<Float>) -> CGPoint {
            CGPoint(x: CGFloat(v.x / v.w + 1) * viewport.width / 2,
                    y: CGFloat(1 - v.y / v.w) * viewport.height / 2)
        }
        func point(_ x: Int, _ z: Int) -> CGPoint? {
            let p = origin + SIMD2(Float(x), Float(z)) * step
            let v = clip * SIMD4(p.x, 0, p.y, 1)
            return v.w > 0.025 && v.w.isFinite ? project(v) : nil
        }
        let rows = (0...count.y).map { z in (0...count.x).map { point($0, z) } }
        let paths = bands.map { _ in CGMutablePath() }
        func line(_ from: CGPoint?, _ to: CGPoint?, _ band: Int) {
            guard let from, let to else { return }
            paths[band].move(to: from)
            paths[band].addLine(to: to)
        }
        for z in 0...count.y {
            for x in 0...count.x {
                let band = min(bands.count - 1, x * bands.count / max(1, count.x + 1))
                let a = rows[z][x]
                if x < count.x { line(a, rows[z][x + 1], band) }
                if z < count.y { line(a, rows[z + 1][x], band) }
                if x < count.x, z < count.y { line(a, rows[z + 1][x + 1], band) }
            }
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let boundary = surface.boundary, !boundary.isEmpty {
            let polygon = boundary.map { clipFromWorld * $0 }
            let path = CGMutablePath()
            let level: Float = 0.025
            var projected: [CGPoint] = []
            for index in polygon.indices {
                let begin = polygon[index]
                let end = polygon[(index + 1) % polygon.count]
                if begin.w >= level { projected.append(project(begin)) }
                if (begin.w < level) != (end.w < level) {
                    projected.append(project(begin + (end - begin) * ((level - begin.w) / (end.w - begin.w))))
                }
            }
            if projected.count >= 3 { path.addLines(between: projected); path.closeSubpath() }
            boundaryMask.frame = bounds
            boundaryMask.path = path
            layer.mask = boundaryMask
        } else {
            layer.mask = nil
        }
        let measured = surface.boundary != nil
        for (index, band) in bands.enumerated() {
            let reveal = reduceMotion ? 1 : min(1, max(0, (elapsed - Double(index) * 0.036) / 0.23))
            let edge = 0.66 + 0.34 * sin(Double(index) / Double(bands.count - 1) * .pi)
            band.path = paths[index]
            band.lineDashPattern = measured ? nil : [3, 3]
            band.opacity = Float(reveal * fade * edge * (measured ? 0.65 : 0.43))
        }
        CATransaction.commit()
    }
}
