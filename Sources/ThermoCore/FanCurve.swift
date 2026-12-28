import Foundation

public struct CurvePoint: Codable, Equatable {
    public var celsius: Double
    /// 0 = velocità minima della ventola, 100 = velocità massima.
    public var percent: Double

    public init(_ celsius: Double, _ percent: Double) {
        self.celsius = celsius
        self.percent = percent
    }
}

/// La curva temperatura → velocità. I punti sono sempre in ordine di temperatura
/// e la velocità non scende mai al salire della temperatura.
public struct FanCurve: Codable, Equatable {
    public static let celsiusRange = 30.0...100.0
    public static let pointCount = 2...8
    private static let minimumGap = 1.0

    public private(set) var points: [CurvePoint]

    /// Restituisce nil se i punti sono troppo pochi, troppi, fuori scala o non crescenti.
    public init?(points: [CurvePoint]) {
        guard Self.isValid(points) else { return nil }
        self.points = points
    }

    private init(preset: [CurvePoint]) { points = preset }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decoded = try container.decode([CurvePoint].self, forKey: .points)
        guard Self.isValid(decoded) else {
            throw DecodingError.dataCorruptedError(forKey: .points, in: container, debugDescription: "curva non valida")
        }
        points = decoded
    }

    private static func isValid(_ points: [CurvePoint]) -> Bool {
        pointCount.contains(points.count)
            && points.allSatisfy { celsiusRange.contains($0.celsius) && (0...100).contains($0.percent) }
            && zip(points, points.dropFirst()).allSatisfy { $0.celsius < $1.celsius && $0.percent <= $1.percent }
    }

    public static let quiet = FanCurve(preset: [.init(60, 0), .init(75, 25), .init(88, 65), .init(95, 100)])
    public static let balanced = FanCurve(preset: [.init(50, 0), .init(65, 25), .init(80, 65), .init(90, 100)])
    public static let cool = FanCurve(preset: [.init(40, 10), .init(55, 40), .init(70, 75), .init(80, 100)])

    /// Interpolazione lineare tra i punti, costante oltre gli estremi.
    public func percent(at celsius: Double) -> Double {
        guard celsius > points[0].celsius else { return points[0].percent }
        for (low, high) in zip(points, points.dropFirst()) where celsius <= high.celsius {
            let position = (celsius - low.celsius) / (high.celsius - low.celsius)
            return low.percent + position * (high.percent - low.percent)
        }
        return points[points.count - 1].percent
    }

    /// Sposta un punto senza superare i vicini.
    public mutating func move(_ index: Int, to target: CurvePoint) {
        guard points.indices.contains(index) else { return }
        let previous = index > 0 ? points[index - 1] : nil
        let next = index < points.count - 1 ? points[index + 1] : nil
        let coldest = previous.map { $0.celsius + Self.minimumGap } ?? Self.celsiusRange.lowerBound
        let warmest = next.map { $0.celsius - Self.minimumGap } ?? Self.celsiusRange.upperBound
        if coldest <= warmest {
            points[index].celsius = min(max(target.celsius, coldest), warmest)
        }
        points[index].percent = min(max(target.percent, previous?.percent ?? 0), next?.percent ?? 100)
    }

    /// Aggiunge un punto. Non fa nulla se la curva è piena o se il punto è troppo vicino a un altro.
    public mutating func insert(_ point: CurvePoint) {
        guard points.count < Self.pointCount.upperBound, Self.celsiusRange.contains(point.celsius),
              points.allSatisfy({ abs($0.celsius - point.celsius) >= Self.minimumGap }) else { return }
        let index = points.firstIndex { $0.celsius > point.celsius } ?? points.count
        points.insert(point, at: index)
        move(index, to: point)
    }

    public mutating func remove(_ index: Int) {
        guard points.count > Self.pointCount.lowerBound, points.indices.contains(index) else { return }
        points.remove(at: index)
    }
}

/// Ammorbidisce la temperatura prima di applicare la curva: segue in pochi secondi le salite
/// e lentamente le discese, così le ventole non cambiano velocità di continuo.
public struct TemperatureSmoother {
    static let riseSeconds = 3.0
    static let fallSeconds = 20.0

    private var value: Double?

    public init() {}

    public mutating func next(_ celsius: Double, elapsed: TimeInterval) -> Double {
        guard let current = value else {
            value = celsius
            return celsius
        }
        let timeConstant = celsius > current ? Self.riseSeconds : Self.fallSeconds
        let updated = current + (celsius - current) * (1 - exp(-max(elapsed, 0) / timeConstant))
        value = updated
        return updated
    }
}
