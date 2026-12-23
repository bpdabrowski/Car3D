import simd

/// Smooth curve through (position, value) points that never overshoots them.
struct Curve: Sendable {
    private let x: [Float], y: [Float], slope: [Float]

    init(_ points: [(Float, Float)]) {
        let x = points.map(\.0), y = points.map(\.1)
        let secants = (0..<(x.count - 1)).map { (y[$0 + 1] - y[$0]) / (x[$0 + 1] - x[$0]) }
        slope = x.indices.map { i in
            guard i > 0, i < x.count - 1 else { return i == 0 ? secants[0] : secants[i - 1] }
            let a = secants[i - 1], b = secants[i]
            return a * b <= 0 ? 0 : 2 * a * b / (a + b)
        }
        self.x = x
        self.y = y
    }

    func callAsFunction(_ position: Float) -> Float {
        let p = simd_clamp(position, x[0], x[x.count - 1])
        let i = max(0, (x.firstIndex { $0 >= p } ?? 1) - 1)
        let h = x[i + 1] - x[i], t = (p - x[i]) / h
        let t2 = t * t, t3 = t2 * t
        return (2 * t3 - 3 * t2 + 1) * y[i] + (t3 - 2 * t2 + t) * h * slope[i]
            + (3 * t2 - 2 * t3) * y[i + 1] + (t3 - t2) * h * slope[i + 1]
    }
}
