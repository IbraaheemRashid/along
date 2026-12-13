import SwiftUI

/// A peptide vial whose liquid height is the fraction the person entered.
/// Purely a picture of their own number — never an estimate.
struct VialDrawing: View {
    /// 0…1, or nil for an unmixed (dry) vial.
    var fraction: Double?
    var tint: Color
    var coloredCap = false

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            let capH = h * 0.14, neckH = h * 0.07
            let bodyH = h - capH - neckH
            let radius = w * 0.2
            VStack(spacing: 0) {
                RoundedRectangle(cornerRadius: w * 0.1, style: .continuous)
                    .fill(coloredCap ? tint : VaultArt.cap)
                    .frame(width: w * 0.78, height: capH)
                Rectangle().fill(VaultArt.neck).frame(width: w * 0.6, height: neckH)
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: radius, style: .continuous).fill(VaultArt.glass)
                    if let fraction {
                        Rectangle().fill(tint.opacity(0.85))
                            .frame(height: bodyH * min(1, max(0, fraction)))
                            .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.35)).frame(height: max(1, h * 0.012)) }
                    }
                    RoundedRectangle(cornerRadius: w * 0.06, style: .continuous)
                        .fill(.white.opacity(0.85))
                        .frame(width: w * 0.5, height: bodyH * 0.28)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .padding(.top, bodyH * 0.16)
                }
                .frame(width: w, height: bodyH)
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(VaultArt.outline, lineWidth: max(1, w * 0.035)))
            }
            .frame(width: w, height: h)
        }
        .aspectRatio(0.56, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// A bac water bottle: wider than a vial, blue flip-off cap and a "BAC" label.
struct BacBottleDrawing: View {
    /// 0…1, or nil for a sealed bottle shown full.
    var fraction: Double?

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            let capH = h * 0.11, neckH = h * 0.07
            let bodyH = h - capH - neckH
            let radius = w * 0.14
            VStack(spacing: 0) {
                RoundedRectangle(cornerRadius: w * 0.06, style: .continuous)
                    .fill(VaultArt.bacCap)
                    .frame(width: w * 0.62, height: capH)
                Rectangle().fill(VaultArt.neck).frame(width: w * 0.46, height: neckH)
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: radius, style: .continuous).fill(VaultArt.glass)
                    Rectangle().fill(VaultArt.bacLiquid)
                        .frame(height: bodyH * min(1, max(0, fraction ?? 1)))
                    Text("BAC")
                        .font(.system(size: max(6, w * 0.15), weight: .bold))
                        .foregroundStyle(Color(white: 0.35))
                        .minimumScaleFactor(0.5)
                        .frame(width: w * 0.68, height: max(8, bodyH * 0.26))
                        .background(.white.opacity(0.92), in: RoundedRectangle(cornerRadius: w * 0.05, style: .continuous))
                        .frame(maxHeight: .infinity, alignment: .top)
                        .padding(.top, bodyH * 0.2)
                }
                .frame(width: w, height: bodyH)
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(VaultArt.outline, lineWidth: max(1, w * 0.025)))
            }
            .frame(width: w, height: h)
        }
        .aspectRatio(0.66, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// Fixed colours: the drawings are objects, so they look the same in dark mode.
enum VaultArt {
    static let cap = Color(red: 0.07, green: 0.07, blue: 0.09)
    static let neck = Color(red: 0.84, green: 0.84, blue: 0.86)
    static let glass = Color(red: 0.97, green: 0.97, blue: 0.98)
    static let outline = Color(red: 0.80, green: 0.80, blue: 0.83)
    static let bacCap = Color(red: 0.36, green: 0.55, blue: 0.93)
    static let bacLiquid = Color(red: 0.73, green: 0.83, blue: 0.97)
}
