import SwiftUI

/// The app's mark: a vial of liquid with the check that every logged dose gets.
/// The home screen icon is rendered from this same drawing.
struct AlongMark: View {
    enum Tone { case cobalt, dark, tinted }
    var size: CGFloat
    var tone: Tone = .cobalt
    /// iOS cuts the corners of the icon itself, so the export is square.
    var rounded = true

    var body: some View {
        ZStack {
            background
            vial
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: rounded ? size * 0.2237 : 0, style: .continuous))
        .accessibilityHidden(true)
    }

    @ViewBuilder private var background: some View {
        switch tone {
        case .cobalt:
            LinearGradient(colors: [Color(red: 0.26, green: 0.44, blue: 1.0), Color(red: 0.10, green: 0.20, blue: 0.70)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        case .dark:
            LinearGradient(colors: [Color(red: 0.11, green: 0.14, blue: 0.21), Color(red: 0.04, green: 0.05, blue: 0.09)],
                           startPoint: .top, endPoint: .bottom)
        case .tinted: Color.black
        }
    }

    private var glass: Color { tone == .tinted ? Color(white: 0.94) : .white }
    private var stamp: Color {
        switch tone {
        case .cobalt: Color(red: 0.13, green: 0.27, blue: 0.84)
        case .dark: Color(red: 0.17, green: 0.35, blue: 0.95)
        case .tinted: Color(white: 0.12)
        }
    }

    /// Laid out on a 100-point square, so every size keeps the same proportions.
    private var vial: some View {
        let unit = size / 100
        return ZStack {
            // Flip-off cap over an aluminium crimp.
            RoundedRectangle(cornerRadius: 3 * unit, style: .continuous).fill(glass)
                .frame(width: 25 * unit, height: 7.6 * unit).offset(y: -33.4 * unit)
            RoundedRectangle(cornerRadius: 2 * unit, style: .continuous).fill(glass.opacity(0.62))
                .frame(width: 29 * unit, height: 8.4 * unit).offset(y: -24 * unit)
            // Glass, then the liquid it holds.
            VialBody().fill(glass.opacity(0.24)).frame(width: 48 * unit, height: 57 * unit).offset(y: 10.2 * unit)
            VialLiquid().fill(glass).frame(width: 48 * unit, height: 57 * unit).offset(y: 10.2 * unit)
            StampCheck().stroke(stamp, style: StrokeStyle(lineWidth: 6.4 * unit, lineCap: .round, lineJoin: .round))
                .frame(width: 20.5 * unit, height: 14.6 * unit).offset(y: 20.2 * unit)
        }
        .rotationEffect(.degrees(-8))
    }
}

/// Round shoulders under the crimp, straight sides and a soft base.
private struct VialBody: Shape {
    func path(in rect: CGRect) -> Path {
        let neck = rect.width * 0.27, shoulder = rect.height * 0.235, corner = rect.width * 0.23
        var path = Path()
        path.move(to: CGPoint(x: rect.midX - neck, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX + neck, y: rect.minY))
        path.addCurve(to: CGPoint(x: rect.maxX, y: rect.minY + shoulder),
                      control1: CGPoint(x: rect.midX + neck, y: rect.minY + shoulder * 0.42),
                      control2: CGPoint(x: rect.maxX, y: rect.minY + shoulder * 0.34))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - corner))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - corner, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + corner, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - corner), control: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + shoulder))
        path.addCurve(to: CGPoint(x: rect.midX - neck, y: rect.minY),
                      control1: CGPoint(x: rect.minX, y: rect.minY + shoulder * 0.34),
                      control2: CGPoint(x: rect.midX - neck, y: rect.minY + shoulder * 0.42))
        path.closeSubpath()
        return path
    }
}

/// The lower part of the vial, with a level that swells like liquid at rest.
private struct VialLiquid: Shape {
    func path(in rect: CGRect) -> Path {
        let corner = rect.width * 0.23, level = rect.minY + rect.height * 0.37, swell = rect.height * 0.055
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: level))
        path.addCurve(to: CGPoint(x: rect.maxX, y: level),
                      control1: CGPoint(x: rect.minX + rect.width * 0.32, y: level + swell * 2),
                      control2: CGPoint(x: rect.minX + rect.width * 0.66, y: level - swell * 2))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - corner))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - corner, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + corner, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - corner), control: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct StampCheck: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.54))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.36, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return path
    }
}

#Preview("Mark") {
    HStack(spacing: 16) {
        AlongMark(size: 120)
        AlongMark(size: 60, tone: .dark)
        AlongMark(size: 38)
        AlongMark(size: 24)
    }
    .padding(30).background(Daybook.paper)
}
