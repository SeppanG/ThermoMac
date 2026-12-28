import SwiftUI
import ThermoCore

/// La curva da modificare trascinando i punti. Doppio clic sullo sfondo aggiunge un punto,
/// clic destro su un punto lo elimina.
struct CurveEditor: View {
    @Binding var curve: FanCurve
    let position: CurvePoint?

    private let margins = EdgeInsets(top: 12, leading: 42, bottom: 24, trailing: 14)
    private let space = "curve"

    var body: some View {
        GeometryReader { geometry in
            let plot = CGRect(x: margins.leading, y: margins.top,
                              width: geometry.size.width - margins.leading - margins.trailing,
                              height: geometry.size.height - margins.top - margins.bottom)
            ZStack {
                grid(in: plot)
                area(in: plot).fill(Color.accentColor.opacity(0.14))
                line(in: plot).stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(SpatialTapGesture(count: 2, coordinateSpace: .named(space)).onEnded { tap in
                        curve.insert(point(at: tap.location, in: plot))
                    })
                if let position { marker(position, in: plot) }
                ForEach(curve.points.indices, id: \.self) { index in handle(index, in: plot) }
            }
            .coordinateSpace(name: space)
        }
    }

    private func grid(in plot: CGRect) -> some View {
        ZStack {
            ForEach([0.0, 25, 50, 75, 100], id: \.self) { percent in
                let y = location(CurvePoint(30, percent), in: plot).y
                Path { $0.move(to: CGPoint(x: plot.minX, y: y)); $0.addLine(to: CGPoint(x: plot.maxX, y: y)) }
                    .stroke(Color.secondary.opacity(0.2))
                Text("\(Int(percent))%").font(.caption2).foregroundStyle(.secondary)
                    .position(x: plot.minX - 20, y: y)
            }
            ForEach(Array(stride(from: 30.0, through: 100, by: 10)), id: \.self) { celsius in
                Text("\(Int(celsius))°").font(.caption2).foregroundStyle(.secondary)
                    .position(x: location(CurvePoint(celsius, 0), in: plot).x, y: plot.maxY + 13)
            }
        }
    }

    private func line(in plot: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: plot.minX, y: location(curve.points[0], in: plot).y))
            for point in curve.points { path.addLine(to: location(point, in: plot)) }
            path.addLine(to: CGPoint(x: plot.maxX, y: location(curve.points[curve.points.count - 1], in: plot).y))
        }
    }

    private func area(in plot: CGRect) -> Path {
        var path = line(in: plot)
        path.addLine(to: CGPoint(x: plot.maxX, y: plot.maxY))
        path.addLine(to: CGPoint(x: plot.minX, y: plot.maxY))
        path.closeSubpath()
        return path
    }

    private func marker(_ position: CurvePoint, in plot: CGRect) -> some View {
        let inside = min(max(position.celsius, FanCurve.celsiusRange.lowerBound), FanCurve.celsiusRange.upperBound)
        let spot = location(CurvePoint(inside, position.percent), in: plot)
        return ZStack {
            Path { $0.move(to: CGPoint(x: spot.x, y: plot.minY)); $0.addLine(to: CGPoint(x: spot.x, y: plot.maxY)) }
                .stroke(Color.orange.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            Circle().fill(Color.orange).frame(width: 9, height: 9).position(spot)
        }
        .allowsHitTesting(false)
    }

    private func handle(_ index: Int, in plot: CGRect) -> some View {
        let point = curve.points[index]
        return Circle()
            .fill(Color(nsColor: .controlBackgroundColor))
            .overlay(Circle().stroke(Color.accentColor, lineWidth: 2.5))
            .frame(width: 14, height: 14)
            .padding(6)
            .contentShape(Circle())
            .help("\(Int(point.celsius.rounded()))° → \(Int(point.percent.rounded()))%")
            .contextMenu {
                Button(L("Elimina punto", "Delete point")) { curve.remove(index) }
                    .disabled(curve.points.count <= FanCurve.pointCount.lowerBound)
            }
            .position(location(point, in: plot))
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .named(space)).onChanged { drag in
                curve.move(index, to: self.point(at: drag.location, in: plot))
            })
            .accessibilityLabel(L("Punto \(index + 1)", "Point \(index + 1)"))
            .accessibilityValue("\(Int(point.celsius.rounded()))°, \(Int(point.percent.rounded()))%")
    }

    private func location(_ point: CurvePoint, in plot: CGRect) -> CGPoint {
        let range = FanCurve.celsiusRange
        let x = (point.celsius - range.lowerBound) / (range.upperBound - range.lowerBound)
        return CGPoint(x: plot.minX + x * plot.width, y: plot.maxY - point.percent / 100 * plot.height)
    }

    private func point(at location: CGPoint, in plot: CGRect) -> CurvePoint {
        let range = FanCurve.celsiusRange
        let celsius = range.lowerBound + (location.x - plot.minX) / plot.width * (range.upperBound - range.lowerBound)
        let percent = (plot.maxY - location.y) / plot.height * 100
        return CurvePoint(min(max(celsius, range.lowerBound), range.upperBound).rounded(),
                          min(max(percent, 0), 100).rounded())
    }
}
