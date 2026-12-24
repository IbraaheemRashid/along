import SwiftUI

/// A peptide vial: coloured flip-off cap, crimped collar, glass and a paper label.
/// The liquid height is the fraction the person entered, never an estimate.
struct VialDrawing: View, Animatable {
    /// 0…1, or nil for an unmixed vial, which shows its dry powder.
    var fraction: Double?
    var tint: Color
    /// Kept for callers that show a list of colours; every vial wears its colour now.
    var coloredCap = true
    /// Two letters printed on the label.
    var monogram: String?

    var animatableData: Double {
        get { fraction ?? 0 }
        set { if fraction != nil { fraction = newValue } }
    }

    static let ratio: CGFloat = 100 / 190

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 100, size.height / 190)
            context.translateBy(x: (size.width - 100 * scale) / 2, y: (size.height - 190 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            draw(in: &context)
        }
        .aspectRatio(Self.ratio, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func draw(in context: inout GraphicsContext) {
        let body = VaultArt.vialBody
        // Glass
        context.fill(body, with: .linearGradient(
            Gradient(colors: [Color(red: 0.86, green: 0.90, blue: 0.95), .white, Color(red: 0.95, green: 0.97, blue: 0.99), Color(red: 0.80, green: 0.85, blue: 0.91)]),
            startPoint: CGPoint(x: 6, y: 0), endPoint: CGPoint(x: 94, y: 0)))

        var inside = context
        inside.clip(to: body)
        if let fraction {
            let level = min(1, max(0, fraction))
            if level > 0 {
                let top = 186 - 128 * level
                let liquid = Path(CGRect(x: 0, y: top, width: 100, height: 190 - top))
                inside.fill(liquid, with: .linearGradient(
                    Gradient(colors: [tint.opacity(0.52), tint.opacity(0.30), tint.opacity(0.62)]),
                    startPoint: CGPoint(x: 6, y: 0), endPoint: CGPoint(x: 94, y: 0)))
                inside.fill(Path(ellipseIn: CGRect(x: 4, y: top - 4, width: 92, height: 8)), with: .color(tint.opacity(0.42)))
                inside.stroke(Path(ellipseIn: CGRect(x: 4, y: top - 4, width: 92, height: 8)), with: .color(.white.opacity(0.7)), lineWidth: 1.2)
            }
        } else {
            // Freeze-dried powder: a small uneven cake on the floor of the vial.
            var cake = Path()
            cake.move(to: CGPoint(x: 0, y: 190))
            cake.addLine(to: CGPoint(x: 0, y: 168))
            cake.addCurve(to: CGPoint(x: 52, y: 163), control1: CGPoint(x: 18, y: 160), control2: CGPoint(x: 34, y: 168))
            cake.addCurve(to: CGPoint(x: 100, y: 166), control1: CGPoint(x: 70, y: 158), control2: CGPoint(x: 86, y: 169))
            cake.addLine(to: CGPoint(x: 100, y: 190))
            cake.closeSubpath()
            inside.fill(cake, with: .linearGradient(Gradient(colors: [.white, Color(red: 0.88, green: 0.89, blue: 0.92)]),
                                                    startPoint: CGPoint(x: 0, y: 160), endPoint: CGPoint(x: 0, y: 190)))
            inside.stroke(cake, with: .color(Color(red: 0.70, green: 0.74, blue: 0.80)), lineWidth: 1.4)
        }

        // Label
        let label = Path(roundedRect: CGRect(x: 17, y: 88, width: 66, height: 64), cornerRadius: 5, style: .continuous)
        inside.fill(label, with: .linearGradient(Gradient(colors: [Color(white: 0.96), .white, Color(white: 0.93)]),
                                                 startPoint: CGPoint(x: 17, y: 0), endPoint: CGPoint(x: 83, y: 0)))
        var band = inside
        band.clip(to: label)
        band.fill(Path(CGRect(x: 17, y: 88, width: 66, height: 13)), with: .color(tint))
        band.fill(Path(roundedRect: CGRect(x: 26, y: 136, width: 48, height: 3.4), cornerRadius: 1.7), with: .color(Color(white: 0.78)))
        band.fill(Path(roundedRect: CGRect(x: 26, y: 142.6, width: 30, height: 3.4), cornerRadius: 1.7), with: .color(Color(white: 0.85)))
        if let monogram {
            context.draw(Text(monogram).font(.system(size: 23, weight: .heavy)).foregroundColor(Color(red: 0.08, green: 0.13, blue: 0.13)),
                         at: CGPoint(x: 50, y: 118))
        } else {
            band.fill(Path(roundedRect: CGRect(x: 26, y: 110, width: 48, height: 8), cornerRadius: 3), with: .color(Color(white: 0.62)))
            band.fill(Path(roundedRect: CGRect(x: 26, y: 123, width: 36, height: 5), cornerRadius: 2.5), with: .color(Color(white: 0.78)))
        }
        inside.stroke(label, with: .color(Color(white: 0.55).opacity(0.35)), lineWidth: 0.8)

        // Glass edge and highlights
        context.stroke(body, with: .color(Color(red: 0.42, green: 0.50, blue: 0.60).opacity(0.75)), lineWidth: 2.4)
        inside.fill(Path(roundedRect: CGRect(x: 10.5, y: 66, width: 4, height: 108), cornerRadius: 2), with: .color(.white.opacity(0.85)))
        inside.fill(Path(roundedRect: CGRect(x: 88, y: 72, width: 2.4, height: 92), cornerRadius: 1.2), with: .color(.white.opacity(0.6)))

        VaultArt.drawCollar(in: context, x: 24, width: 52, top: 14, height: 20)
        // Flip-off cap
        let cap = Path(roundedRect: CGRect(x: 21, y: 1, width: 58, height: 17), cornerRadius: 5, style: .continuous)
        context.fill(cap, with: .color(tint))
        context.fill(cap, with: .linearGradient(Gradient(colors: [.white.opacity(0.30), .white.opacity(0.06), .black.opacity(0.20)]),
                                                startPoint: CGPoint(x: 21, y: 0), endPoint: CGPoint(x: 79, y: 0)))
        context.fill(Path(roundedRect: CGRect(x: 26, y: 3, width: 48, height: 3), cornerRadius: 1.5), with: .color(.white.opacity(0.42)))
    }
}

/// A bac water bottle: wider than a vial, blue flip-off cap and a "BAC" label.
struct BacBottleDrawing: View, Animatable {
    /// 0…1, or nil for a sealed bottle shown full.
    var fraction: Double?

    var animatableData: Double {
        get { fraction ?? 1 }
        set { if fraction != nil { fraction = newValue } }
    }

    static let ratio: CGFloat = 126 / 190

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 126, size.height / 190)
            context.translateBy(x: (size.width - 126 * scale) / 2, y: (size.height - 190 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            draw(in: &context)
        }
        .aspectRatio(Self.ratio, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func draw(in context: inout GraphicsContext) {
        let body = VaultArt.bottleBody
        context.fill(body, with: .linearGradient(
            Gradient(colors: [Color(red: 0.86, green: 0.90, blue: 0.95), .white, Color(red: 0.80, green: 0.85, blue: 0.91)]),
            startPoint: CGPoint(x: 5, y: 0), endPoint: CGPoint(x: 121, y: 0)))
        var inside = context
        inside.clip(to: body)
        let level = min(1, max(0, fraction ?? 1))
        if level > 0 {
            let top = 186 - 124 * level
            inside.fill(Path(CGRect(x: 0, y: top, width: 126, height: 190 - top)), with: .linearGradient(
                Gradient(colors: [VaultArt.bacLiquid.opacity(0.95), VaultArt.bacLiquid.opacity(0.6), VaultArt.bacLiquid]),
                startPoint: CGPoint(x: 5, y: 0), endPoint: CGPoint(x: 121, y: 0)))
            let surface = Path(ellipseIn: CGRect(x: 4, y: top - 4.5, width: 118, height: 9))
            inside.fill(surface, with: .color(VaultArt.bacLiquid))
            inside.stroke(surface, with: .color(.white.opacity(0.8)), lineWidth: 1.2)
        }
        let label = Path(roundedRect: CGRect(x: 19, y: 84, width: 88, height: 68), cornerRadius: 6, style: .continuous)
        inside.fill(label, with: .color(.white))
        var band = inside
        band.clip(to: label)
        band.fill(Path(CGRect(x: 19, y: 84, width: 88, height: 12)), with: .color(VaultArt.bacCap))
        context.draw(Text("BAC").font(.system(size: 26, weight: .heavy)).foregroundColor(Color(red: 0.08, green: 0.13, blue: 0.13)),
                     at: CGPoint(x: 63, y: 115))
        context.draw(Text("WATER").font(.system(size: 11.5, weight: .bold)).foregroundColor(Color(white: 0.45)),
                     at: CGPoint(x: 63, y: 137))
        inside.stroke(label, with: .color(Color(white: 0.55).opacity(0.35)), lineWidth: 0.8)
        context.stroke(body, with: .color(Color(red: 0.42, green: 0.50, blue: 0.60).opacity(0.75)), lineWidth: 2.4)
        inside.fill(Path(roundedRect: CGRect(x: 10, y: 66, width: 4.4, height: 108), cornerRadius: 2.2), with: .color(.white.opacity(0.85)))

        VaultArt.drawCollar(in: context, x: 33, width: 60, top: 14, height: 19)
        let cap = Path(roundedRect: CGRect(x: 30, y: 1, width: 66, height: 17), cornerRadius: 5, style: .continuous)
        context.fill(cap, with: .color(VaultArt.bacCap))
        context.fill(cap, with: .linearGradient(Gradient(colors: [.white.opacity(0.30), .white.opacity(0.06), .black.opacity(0.18)]),
                                                startPoint: CGPoint(x: 30, y: 0), endPoint: CGPoint(x: 96, y: 0)))
        context.fill(Path(roundedRect: CGRect(x: 36, y: 3, width: 54, height: 3), cornerRadius: 1.5), with: .color(.white.opacity(0.42)))
    }
}

/// Fixed colours: the drawings are objects, so they look the same in dark mode.
enum VaultArt {
    /// The two letters printed on a peptide's badge and vial.
    static func monogram(for name: String) -> String {
        String(name.filter { $0.isLetter || $0.isNumber }.prefix(2)).uppercased()
    }

    /// BAC water has no peptide colour, so everything about it shares the cap's blue.
    static let bacRGB = (red: 0.16, green: 0.45, blue: 0.92)
    static let bacCap = Color(red: bacRGB.red, green: bacRGB.green, blue: bacRGB.blue)
    static let bacLiquid = Color(red: 0.70, green: 0.84, blue: 0.99)

    static let vialBody = body(left: 6, right: 94, neckLeft: 31, neckRight: 69, shoulder: 62)
    static let bottleBody = body(left: 5, right: 121, neckLeft: 40, neckRight: 86, shoulder: 62)

    private static func body(left: CGFloat, right: CGFloat, neckLeft: CGFloat, neckRight: CGFloat, shoulder: CGFloat) -> Path {
        Path { path in
            path.move(to: CGPoint(x: neckLeft, y: 32))
            path.addLine(to: CGPoint(x: neckLeft, y: 41))
            path.addCurve(to: CGPoint(x: left, y: shoulder), control1: CGPoint(x: neckLeft, y: 50), control2: CGPoint(x: left, y: 48))
            path.addLine(to: CGPoint(x: left, y: 174))
            path.addQuadCurve(to: CGPoint(x: left + 14, y: 188), control: CGPoint(x: left, y: 188))
            path.addLine(to: CGPoint(x: right - 14, y: 188))
            path.addQuadCurve(to: CGPoint(x: right, y: 174), control: CGPoint(x: right, y: 188))
            path.addLine(to: CGPoint(x: right, y: shoulder))
            path.addCurve(to: CGPoint(x: neckRight, y: 41), control1: CGPoint(x: right, y: 48), control2: CGPoint(x: neckRight, y: 50))
            path.addLine(to: CGPoint(x: neckRight, y: 32))
            path.closeSubpath()
        }
    }

    /// The crimped aluminium collar under the cap.
    static func drawCollar(in context: GraphicsContext, x: CGFloat, width: CGFloat, top: CGFloat, height: CGFloat) {
        let collar = Path(roundedRect: CGRect(x: x, y: top, width: width, height: height), cornerRadius: 3.5, style: .continuous)
        context.fill(collar, with: .linearGradient(
            Gradient(colors: [Color(white: 0.66), Color(white: 0.95), Color(white: 0.76), Color(white: 0.90), Color(white: 0.58)]),
            startPoint: CGPoint(x: x, y: 0), endPoint: CGPoint(x: x + width, y: 0)))
        context.fill(Path(CGRect(x: x, y: top + height - 5.5, width: width, height: 1.4)), with: .color(.black.opacity(0.16)))
        context.stroke(collar, with: .color(.black.opacity(0.18)), lineWidth: 0.9)
    }
}

#if !WIDGET_EXTENSION
#Preview("Vials") {
    HStack(alignment: .bottom, spacing: 14) {
        VialDrawing(fraction: 0.7, tint: PeptideColor.green.color, monogram: "BP").frame(height: 190)
        VialDrawing(fraction: nil, tint: PeptideColor.pink.color, monogram: "GH").frame(height: 120)
        VialDrawing(fraction: 0.2, tint: PeptideColor.blue.color).frame(height: 50)
        BacBottleDrawing(fraction: 0.6).frame(height: 190)
    }
    .padding(30).background(Daybook.paper)
}
#endif
