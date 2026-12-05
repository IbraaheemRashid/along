import SwiftUI

enum Daybook {
    private static func color(_ day: UInt32, _ night: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? night : day
            return UIColor(red: CGFloat((value >> 16) & 255) / 255,
                           green: CGFloat((value >> 8) & 255) / 255,
                           blue: CGFloat(value & 255) / 255, alpha: 1)
        })
    }

    static let paper = color(0xf6f2e8, 0x192020)
    static let surface = color(0xfffcf4, 0x242e2c)
    static let ink = color(0x172c2c, 0xf3efe3)
    static let muted = color(0x51615a, 0xb8c3bc)
    static let cobalt = color(0x203f9f, 0xb3c6ff)
    static let onCobalt = color(0xffffff, 0x172b54)
    static let sage = color(0xeaf0e1, 0x2c382e)
    static let edge = color(0x524830, 0xffffff).opacity(0.13)
    static let shade = Color(red: 0.24, green: 0.19, blue: 0.12)
}

extension View {
    func daybookCard(fill: Color = Daybook.surface, raised: Bool = true, radius: CGFloat = 22) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(fill, in: shape)
            .overlay(shape.strokeBorder(Daybook.edge, lineWidth: 0.6))
            .shadow(color: Daybook.shade.opacity(raised ? 0.08 : 0.02), radius: 8, y: 4)
            .shadow(color: Daybook.shade.opacity(0.035), radius: 1.25, y: 1)
    }
}

enum DaybookMotif {
    case book, chart, file, stamp
    var right: Bool { self == .chart || self == .stamp }
    var bottom: Bool { self == .file || self == .stamp }
}

struct DaybookArt: View {
    @Environment(\.colorScheme) private var scheme
    var motif: DaybookMotif
    var size: CGFloat = 76
    var body: some View {
        let page = Image("DaybookStationery").resizable()
            .frame(width: size * 2, height: size * 2)
            .offset(x: motif.right ? -size : 0, y: motif.bottom ? -size : 0)
            .frame(width: size, height: size, alignment: .topLeading).clipped()
            .contrast(1.18).brightness(0.06)
            .mask(RadialGradient(colors: [.black, .black, .clear], center: .center,
                                 startRadius: size * 0.28, endRadius: size * 0.6))
        Group {
            if scheme == .dark { page.colorInvert().blendMode(.screen) }
            else { page.blendMode(.multiply) }
        }
        .accessibilityHidden(true)
    }
}

struct DaybookTitle: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var title: String
    var motif: DaybookMotif
    var subtitle: String?
    var titleID: String
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 39
    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: size, weight: .regular, design: .serif))
                    .tracking(-1.6).foregroundStyle(Daybook.ink)
                    .accessibilityAddTraits(.isHeader).accessibilityIdentifier(titleID)
                if let subtitle {
                    Text(subtitle).font(.subheadline).foregroundStyle(Daybook.muted)
                        .accessibilityIdentifier("today.date")
                }
            }
            Spacer(minLength: 0)
            if !typeSize.isAccessibilitySize { DaybookArt(motif: motif) }
        }
        .padding(.top, 4)
    }
}

/// Shared container for journal entries, metrics and inventory.
struct AppCard<Content: View>: View {
    var padding: CGFloat = 18
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(padding).frame(maxWidth: .infinity, alignment: .leading)
            .daybookCard()
    }
}

struct AppSectionTitle: View {
    var title: String
    var trailing: String?
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.system(.headline, weight: .semibold)).foregroundStyle(Daybook.ink).accessibilityAddTraits(.isHeader)
            Spacer()
            if let trailing { Text(trailing).font(.subheadline).foregroundStyle(SetupTheme.muted) }
        }
    }
}

/// A round monogram for a peptide in the colour the person chose for it. The
/// monogram stays so colour is never the only cue.
struct PeptideBadge: View {
    var name: String
    var color: PeptideColor
    var size: CGFloat = 44
    var dimmed = false

    var monogram: String {
        let letters = name.filter { $0.isLetter || $0.isNumber }
        return String(letters.prefix(2)).uppercased()
    }

    var body: some View {
        let tint = color.color
        Text(monogram)
            .font(.system(size: size * 0.34, weight: .bold, design: .rounded))
            .foregroundStyle(dimmed ? SetupTheme.muted : tint)
            .frame(width: size, height: size)
            .background((dimmed ? SetupTheme.tile : tint.opacity(0.14)), in: Circle())
            .accessibilityHidden(true)
    }
}

/// A small dot in a peptide's colour, for chips, calendars and legends.
struct PeptideDot: View {
    var color: PeptideColor
    var size: CGFloat = 8
    var body: some View {
        Circle().fill(color.color).frame(width: size, height: size).accessibilityHidden(true)
    }
}

/// Progress ring. A nil fraction draws a quiet dashed outline: nothing due.
struct DoseRing<Center: View>: View {
    @Environment(\.alongReducedMotion) private var reduceMotion
    var fraction: Double?
    var lineWidth: CGFloat = 8
    var tint: Color = SetupTheme.ink
    @ViewBuilder var center: Center
    var body: some View {
        ZStack {
            if let fraction {
                Circle().stroke(SetupTheme.tile, lineWidth: lineWidth)
                Circle().trim(from: 0, to: min(1, fraction))
                    .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .opacity(fraction > 0 ? 1 : 0)
            } else {
                Circle().stroke(SetupTheme.border, style: StrokeStyle(lineWidth: max(1, lineWidth / 4), dash: [3, 3]))
            }
            center
        }
        .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.85), value: fraction)
    }
}

/// Full-width segmented control in the same style as `SetupUnitToggle`, for
/// any number of segments, with an identifier on each.
struct AppSegmentedPicker<Value: Hashable>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var options: [(value: Value, title: String, identifier: String)]
    @Binding var selection: Value
    var body: some View {
        let vertical = typeSize.isAccessibilitySize
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 0))
        let shape = RoundedRectangle(cornerRadius: vertical ? 16 : 28, style: .continuous)
        layout {
            ForEach(options, id: \.value) { option in
                let active = option.value == selection
                Button { selection = option.value } label: {
                    Text(option.title).font(.system(.subheadline, weight: .semibold))
                        .foregroundStyle(active ? Daybook.cobalt : Daybook.muted)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 4).padding(.vertical, 4)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(active ? Daybook.surface : .clear, in: shape)
                        .overlay(shape.strokeBorder(active ? SetupTheme.border : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityIdentifier(option.identifier)
            }
        }
        .padding(3).background(Daybook.edge.opacity(0.65), in: shape)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// A small count tile: muted caption above a large number.
struct AppCountTile: View {
    var title: String
    var count: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(SetupTheme.muted).lineLimit(2).minimumScaleFactor(0.8)
            Text("\(count)").font(.system(.title2, weight: .bold)).foregroundStyle(SetupTheme.ink)
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .daybookCard(raised: false, radius: 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(count)")
    }
}

/// Dark or light capsule action used on cards ("Update amount", "Finished").
struct AppCapsuleButton: View {
    var title: String
    var primary = false
    var identifier: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(primary ? Daybook.onCobalt : Daybook.ink)
                .lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(primary ? Daybook.cobalt : Daybook.paper, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier(identifier)
    }
}

/// Reserved for internal sandboxes only — shipping screens no longer show preview chrome.
struct PreviewBadge: View {
    var body: some View { EmptyView() }
}

extension View {
    func appBackground() -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity).background(Daybook.paper.ignoresSafeArea())
    }
}
