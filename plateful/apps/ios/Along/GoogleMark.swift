import SwiftUI

/// Google's four-colour "G", which its sign-in buttons are required to use as is.
struct GoogleMark: View {
    var size: CGFloat = 20

    var body: some View {
        Canvas { context, canvas in
            context.scaleBy(x: canvas.width / 24, y: canvas.height / 24)
            context.fill(Self.blue, with: .color(Color(red: 0.259, green: 0.522, blue: 0.957)))
            context.fill(Self.green, with: .color(Color(red: 0.204, green: 0.659, blue: 0.325)))
            context.fill(Self.yellow, with: .color(Color(red: 0.984, green: 0.737, blue: 0.020)))
            context.fill(Self.red, with: .color(Color(red: 0.918, green: 0.263, blue: 0.208)))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private static func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private static let blue = Path { p in
        p.move(to: point(23.745, 12.27))
        p.addCurve(to: point(23.555, 10), control1: point(23.745, 11.48), control2: point(23.675, 10.73))
        p.addLine(to: point(12.255, 10)); p.addLine(to: point(12.255, 14.51)); p.addLine(to: point(18.725, 14.51))
        p.addCurve(to: point(16.325, 18.09), control1: point(18.435, 15.99), control2: point(17.585, 17.24))
        p.addLine(to: point(16.325, 21.09)); p.addLine(to: point(20.185, 21.09))
        p.addCurve(to: point(23.745, 12.27), control1: point(22.445, 19), control2: point(23.745, 15.92))
        p.closeSubpath()
    }
    private static let green = Path { p in
        p.move(to: point(12.255, 24))
        p.addCurve(to: point(20.185, 21.09), control1: point(15.495, 24), control2: point(18.205, 22.92))
        p.addLine(to: point(16.325, 18.09))
        p.addCurve(to: point(12.255, 19.25), control1: point(15.245, 18.81), control2: point(13.875, 19.25))
        p.addCurve(to: point(5.525, 14.29), control1: point(9.125, 19.25), control2: point(6.475, 17.14))
        p.addLine(to: point(1.545, 14.29)); p.addLine(to: point(1.545, 17.38))
        p.addCurve(to: point(12.255, 24), control1: point(3.515, 21.3), control2: point(7.565, 24))
        p.closeSubpath()
    }
    private static let yellow = Path { p in
        p.move(to: point(5.525, 14.29))
        p.addCurve(to: point(5.145, 12), control1: point(5.275, 13.57), control2: point(5.145, 12.8))
        p.addCurve(to: point(5.525, 9.71), control1: point(5.145, 11.2), control2: point(5.285, 10.43))
        p.addLine(to: point(5.525, 6.62)); p.addLine(to: point(1.545, 6.62))
        p.addCurve(to: point(1.545, 17.38), control1: point(-0.176, 10), control2: point(-0.176, 14))
        p.closeSubpath()
    }
    private static let red = Path { p in
        p.move(to: point(12.255, 4.75))
        p.addCurve(to: point(16.855, 6.55), control1: point(14.025, 4.75), control2: point(15.605, 5.36))
        p.addLine(to: point(20.275, 3.13))
        p.addCurve(to: point(12.255, 0), control1: point(18.205, 1.19), control2: point(15.495, 0))
        p.addCurve(to: point(1.545, 6.62), control1: point(7.565, 0), control2: point(3.515, 2.7))
        p.addLine(to: point(5.525, 9.71))
        p.addCurve(to: point(12.255, 4.75), control1: point(6.475, 6.86), control2: point(9.125, 4.75))
        p.closeSubpath()
    }
}
