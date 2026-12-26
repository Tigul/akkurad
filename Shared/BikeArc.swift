import BikeKit
import SwiftUI
import WidgetKit

/// The battery as a half circle above the bike. All sizes derive from the width.
struct BikeArc: View {
    let snapshot: BikeSnapshot
    let width: CGFloat

    private var line: CGFloat { width * 0.07 }

    var body: some View {
        ZStack(alignment: .bottom) {
            HalfCircle(fraction: 1)
                .stroke(Color.primary.opacity(0.15), style: StrokeStyle(lineWidth: line, lineCap: .round))
            if snapshot.batteryFraction > 0 {
                HalfCircle(fraction: snapshot.batteryFraction)
                    .stroke(snapshot.batteryColor, style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .widgetAccentable()
            }
            VStack(spacing: width * 0.01) {
                Text(snapshot.batteryText)
                    .font(.system(size: width * 0.115, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .fixedSize()
                BikeDrawing().frame(width: width * 0.46, height: width * 0.26)
            }
        }
        .frame(width: width, height: width / 2 + line / 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Battery \(snapshot.batteryText)")
    }
}

private struct HalfCircle: Shape {
    var fraction: Double

    func path(in rect: CGRect) -> Path {
        let line = rect.width * 0.07
        var path = Path()
        path.addArc(center: CGPoint(x: rect.midX, y: rect.minY + rect.width / 2),
                    radius: (rect.width - line) / 2,
                    startAngle: .degrees(180), endAngle: .degrees(180 + 180 * min(max(fraction, 0), 1)),
                    clockwise: false)
        return path
    }
}

private struct BikeDrawing: View {
    var body: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width / 100, geo.size.height / 60)
            let x = (geo.size.width - 100 * scale) / 2
            let y = geo.size.height - 60 * scale
            let place = CGAffineTransform(translationX: x, y: y).scaledBy(x: scale, y: scale)
            let round = StrokeStyle(lineWidth: 3.4 * scale, lineCap: .round, lineJoin: .round)

            Self.wheels.applying(place).stroke(Color.primary, lineWidth: 3 * scale)
            Self.tubes.applying(place).stroke(Color(red: 0.16, green: 0.6, blue: 0.4), style: round)
            Self.parts.applying(place).stroke(Color.primary, style: round)
        }
    }

    // Drawn on a 100 x 60 canvas.
    private static let wheels = Path { p in
        p.addEllipse(in: CGRect(x: 3, y: 23, width: 35, height: 35))
        p.addEllipse(in: CGRect(x: 62, y: 23, width: 35, height: 35))
    }

    private static let tubes = Path { p in
        p.addLines([CGPoint(x: 20.5, y: 40.5), CGPoint(x: 46, y: 42), CGPoint(x: 70, y: 21),
                    CGPoint(x: 39.5, y: 20), CGPoint(x: 20.5, y: 40.5)])
        p.move(to: CGPoint(x: 46, y: 42))
        p.addLine(to: CGPoint(x: 38, y: 14))
        p.move(to: CGPoint(x: 68, y: 13))
        p.addLine(to: CGPoint(x: 79.5, y: 40.5))
    }

    private static let parts = Path { p in
        p.move(to: CGPoint(x: 31, y: 12))
        p.addLine(to: CGPoint(x: 44, y: 12))
        p.move(to: CGPoint(x: 67.5, y: 11))
        p.addLine(to: CGPoint(x: 61, y: 7))
        p.move(to: CGPoint(x: 46, y: 42))
        p.addLine(to: CGPoint(x: 50, y: 50))
    }
}
