import SwiftUI

/// One of the latest logged sites, numbered from the newest.
struct SitePin: Identifiable, Equatable {
    let id: UUID
    let rank: Int
    let spot: InjectionSpot
    let color: PeptideColor
}

/// Full-screen 3D injection-site picker, shown after a peptide is chosen.
/// Spin the body, tap an area to zoom in, then tap an exact spot. Heat shows
/// past logs only — Along never suggests where to inject.
struct InjectionSitePicker: View {
    var peptideName: String
    var peptideColor: PeptideColor?
    var heat: SpotHeat
    var lastSpot: InjectionSpot?
    var initial: InjectionSpot?
    /// Interactive teaching surface in setup — same 3D body, no log/save chrome.
    var isDemo = false
    /// Read-only history in Progress: count badges per area, no Skip or Save,
    /// and nothing that suggests where to inject next.
    var isReview = false
    /// Numbered markers instead of counts and shading. Review only.
    var pins: [SitePin]?
    /// Called with the chosen spot, or nil when the person skips the site.
    var onFinish: (InjectionSpot?) -> Void
    var onCancel: () -> Void

    @Environment(\.alongReducedMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var model = BodySceneModel()
    @State private var selected: InjectionSpot?
    @State private var side: BodySide = .left

    /// Ink for anything drawn over the 3D body, which stays light in dark mode.
    static let onBody = Color(red: 0.08, green: 0.12, blue: 0.12)

    private var focusedRegion: BodyRegion? { model.focusedArea?.region }
    /// Pins say where and when, so the areas themselves stay unshaded.
    private var shownHeat: SpotHeat { pins == nil ? heat : SpotHeat() }

    var body: some View {
        VStack(spacing: 0) {
            if isDemo {
                Text("Try the body map").font(.headline).foregroundStyle(Daybook.ink)
                    .padding(.vertical, 14).accessibilityAddTraits(.isHeader)
            } else if !isReview {
                AlongSheetHeader(title: "Injection site", closeTitle: "Back", closeID: "site.cancel", close: onCancel) {
                    Button(initial == nil ? "Skip" : "Clear") { onFinish(nil) }
                        .font(.body.weight(.medium)).foregroundStyle(Daybook.cobalt)
                        .frame(minWidth: 44, minHeight: 44, alignment: .trailing).contentShape(Rectangle())
                        .accessibilityHint(initial == nil ? "Log this dose without a site" : "Removes the site from this dose")
                        .accessibilityIdentifier(initial == nil ? "site.skip" : "site.clear")
                }
                .padding(.bottom, 6)
            }
            tile.padding(.horizontal, isReview ? 12 : 16).padding(.top, isReview ? 12 : 0)
            areaChips.padding(.top, 10)
            footer
                .animation(reduceMotion ? .easeOut(duration: 0.2) : DaybookMotion.out(0.22), value: model.focusedArea?.id)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Read-only history sits inside a card, so it takes the card's surface.
        .background((isReview ? Color.clear : Daybook.paper).ignoresSafeArea(edges: isReview ? [] : .all))
        .onAppear {
            model.reduceMotion = reduceMotion
            model.shade(shownHeat)
            if let pins { model.face(pins.map(\.spot), animated: false) }
            if let initial {
                selected = initial
                side = initial.side
            }
        }
        .onChange(of: heat) { model.shade(shownHeat) }
        .onChange(of: pins) { _, value in
            model.shade(shownHeat)
            if let value { model.face(value.map(\.spot), animated: true) }
        }
        .task(id: initial?.id) {
            guard let initial else { return }
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            model.focus(areaID: initial.areaID)
        }
    }

    // MARK: Tile

    private var tile: some View {
        let shape = RoundedRectangle(cornerRadius: isReview ? 18 : 28, style: .continuous)
        return ZStack {
            LinearGradient(colors: [Daybook.tint.opacity(0.75), Daybook.tint], startPoint: .top, endPoint: .bottom)
            if model.isAvailable {
                if model.focusedArea == nil { floorShadow }
                BodySceneView(model: model, background: .clear) { area in
                    if area.side != nil { side = area.side ?? side }
                    model.focus(area)
                }
                spotOverlay
                if pins != nil { sitePins } else if isReview { areaBadges }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "figure.stand").font(.largeTitle).foregroundStyle(Daybook.muted)
                    Text("The 3D body couldn’t load. Pick an area below.").font(.footnote).foregroundStyle(Daybook.muted)
                }
            }
            VStack {
                HStack {
                    if model.focusedArea != nil {
                        tileButton("Whole body", symbol: "chevron.left", identifier: "site.whole-body") {
                            selected = nil
                            model.showWholeBody()
                        }
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
                    } else {
                        Text(model.viewLabel).font(.footnote.weight(.semibold)).foregroundStyle(Daybook.muted)
                            .padding(.leading, 6).frame(minHeight: 44)
                            .accessibilityIdentifier("site.view")
                    }
                    Spacer()
                    if model.focusedArea == nil {
                        tileButton("Turn", symbol: "arrow.trianglehead.2.clockwise.rotate.90", identifier: "site.turn") { model.turnAround() }
                            .accessibilityLabel("Turn the body around")
                    }
                }
                Spacer()
            }
            // These float over the picture, so they stop growing before they cover it.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .padding(10)
            .animation(reduceMotion ? .easeOut(duration: 0.15) : DaybookMotion.out(0.16), value: model.focusedArea?.id)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(shape)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("site.body")
    }

    private var floorShadow: some View {
        GeometryReader { proxy in
            // The figure stands 0.86 m below the camera centre in a 1.9 m tall view.
            let scale = proxy.size.height / 1.9
            Ellipse().fill(Daybook.shade.opacity(0.22)).blur(radius: 7)
                .frame(width: scale * 0.46, height: scale * 0.05)
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2 + scale * 0.865)
        }
        .accessibilityHidden(true)
    }

    private func tileButton(_ title: String, symbol: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.caption.weight(.bold))
                Text(title).font(.footnote.weight(.semibold))
            }
            .foregroundStyle(Daybook.ink)
            .padding(.horizontal, 13).frame(minHeight: 36)
            .background(Daybook.surface, in: Capsule())
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier(identifier)
    }

    /// Spots sit closer together in the smaller review tile, so their marks shrink to stay apart.
    private var spotSize: CGFloat {
        let points = Array(model.spotPoints.values)
        var nearest = CGFloat.infinity
        for a in points.indices {
            for b in points.indices where b > a { nearest = min(nearest, hypot(points[a].x - points[b].x, points[a].y - points[b].y)) }
        }
        return min(32, max(20, nearest - 3))
    }

    private var spotOverlay: some View {
        ZStack {
            if model.spotsVisible, let area = model.focusedArea {
                let size = spotSize
                if area.region == .abdomen { quadrantLabels(area) }
                ForEach(area.spots, id: \.id) { raw in
                    if let spot = InjectionSpot(id: raw.id), let point = model.spotPoints[raw.id] {
                        Button { selected = spot } label: {
                            if let pin = pins?.first(where: { $0.spot == spot }), spot != selected {
                                SitePinMark(rank: pin.rank, color: pin.color, size: size + 2).frame(width: size * 1.5, height: size * 1.5).contentShape(Circle())
                            } else {
                                SpotDot(count: shownHeat.count(for: spot), isLast: spot == lastSpot, isSelected: spot == selected, size: size)
                            }
                        }
                        .buttonStyle(SetupPressStyle())
                        .accessibilityAddTraits(spot == selected ? .isSelected : [])
                        .accessibilityLabel(spot.title)
                        .accessibilityValue(heat.historyText(for: spot) + (spot == lastSpot ? ", used last time" : ""))
                        .accessibilityIdentifier("site.spot.\(spot.id)")
                        .position(point)
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
                    }
                }
            }
        }
        .animation(reduceMotion ? .easeOut(duration: 0.15) : DaybookMotion.out(0.2), value: model.spotsVisible)
    }

    /// A count on each area with logs in the window; none on unused areas.
    private var areaBadges: some View {
        ZStack {
            if model.focusedArea == nil {
                ForEach(heat.areas) { use in
                    if let point = model.areaPoint(use.areaID) {
                        Text("\(use.count)")
                            .font(.footnote.weight(.bold)).monospacedDigit().foregroundStyle(Self.onBody)
                            .padding(.horizontal, 7).frame(minWidth: 26, minHeight: 26)
                            .background(.white, in: Capsule())
                            .shadow(color: .black.opacity(0.28), radius: 4, y: 2)
                            .position(point)
                            .allowsHitTesting(false)
                            .accessibilityLabel("\(use.title), \(use.count) \(use.count == 1 ? "log" : "logs")")
                            .accessibilityIdentifier("site.badge.\(use.areaID)")
                    }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    /// The latest sites on the whole body. Close neighbours are nudged apart so
    /// every number stays readable; zooming in shows the exact spots.
    private var sitePins: some View {
        let placed = spread((pins ?? []).compactMap { pin in model.spotPoint(pin.spot).map { (pin, $0) } })
        return ZStack {
            ForEach(placed.reversed(), id: \.0.id) { pin, point in
                SitePinMark(rank: pin.rank, color: pin.color, size: pin.rank == 1 ? 32 : 26)
                    .position(point)
                    .allowsHitTesting(false)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(pin.rank == 1 ? "Latest site" : "Site \(pin.rank)"), \(pin.spot.title)")
                    .accessibilityIdentifier("site.pin.\(pin.rank)")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func spread(_ pins: [(SitePin, CGPoint)]) -> [(SitePin, CGPoint)] {
        var result = pins
        let gap: CGFloat = 29
        for _ in 0..<8 {
            for a in result.indices {
                for b in result.indices where b > a {
                    var dx = result[b].1.x - result[a].1.x
                    let dy = result[b].1.y - result[a].1.y
                    if abs(dx) + abs(dy) < 0.5 { dx = 1 }
                    let distance = max(hypot(dx, dy), 0.5)
                    guard distance < gap else { continue }
                    // The newest pin keeps its exact place.
                    let push = (gap - distance) * (a == 0 ? 1 : 0.5)
                    result[b].1.x += dx / distance * push
                    result[b].1.y += dy / distance * push
                    if a > 0 {
                        result[a].1.x -= dx / distance * push
                        result[a].1.y -= dy / distance * push
                    }
                }
            }
        }
        return result
    }

    private func quadrantLabels(_ area: BodySiteManifest.Area) -> some View {
        ForEach(AbdomenQuadrant.allCases) { quadrant in
            ForEach(BodySide.allCases) { side in
                let ids = area.spots.map(\.id).filter { $0.hasPrefix("abdomen.\(side.rawValue).\(quadrant.rawValue).") }
                let points = ids.compactMap { model.spotPoints[$0] }
                if !points.isEmpty {
                    let x = points.map(\.x).reduce(0, +) / CGFloat(points.count)
                    let y = quadrant == .upper ? (points.map(\.y).min() ?? 0) - 44 : (points.map(\.y).max() ?? 0) + 44
                    Text("\(quadrant.title) \(side.rawValue)")
                        .font(.caption.weight(.bold)).foregroundStyle(Self.onBody.opacity(0.7))
                        .position(x: x, y: y)
                        .accessibilityHidden(true)
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    // MARK: Areas

    private var areaChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(BodyRegion.allCases) { region in
                    AlongChip(title: region.title, selected: focusedRegion == region, identifier: "site.area.\(region.rawValue)") {
                        selected = nil
                        model.focus(areaID: region.isSided ? "\(region.rawValue).\(side.rawValue)" : region.rawValue)
                    }
                }
            }
            .padding(.horizontal, isReview ? 12 : 16)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled(!isReview)
    }

    // MARK: Footer

    @ViewBuilder private var footer: some View {
        if let area = model.focusedArea {
            card(area)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        } else {
            VStack(alignment: .leading, spacing: 10) {
                if let lastSpot, !isReview {
                    Label("Last time: \(lastSpot.shortTitle)", systemImage: "clock.arrow.circlepath")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                        .accessibilityIdentifier("site.last")
                }
                if pins == nil {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 14) { legend; Spacer(minLength: 0); if !isReview { Text("Tap an area").font(.footnote).foregroundStyle(Daybook.muted) } }
                        VStack(alignment: .leading, spacing: 8) { legend }
                    }
                }
                Text(note).font(.footnote).foregroundStyle(Daybook.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, isReview ? 16 : 22).padding(.vertical, 14)
        }
    }

    private var note: String {
        if isDemo { return "The same map you’ll use when logging a dose. It fills in from your own history and never picks a site for you." }
        guard let pins else { return "From your own logs. Along never picks a site for you." }
        return pins.isEmpty ? "Sites you log are marked here. Along never picks one for you."
            : "1 is your latest site. Tap an area to look closer."
    }

    /// One hue: the darker the spot, the more often it was logged.
    private var legend: some View {
        HStack(spacing: 5) {
            Text("Fewer logs").padding(.trailing, 2)
            ForEach(0..<4, id: \.self) { step in
                Circle().fill(SpotDot.fill(step)).frame(width: 13, height: 13)
                    .overlay(Circle().strokeBorder(Daybook.action.opacity(step == 0 ? 0.45 : 0), lineWidth: 1))
            }
            Text("More").padding(.leading, 2)
        }
        .font(.footnote).foregroundStyle(Daybook.muted)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Darker spots were logged more often")
    }

    private func card(_ area: BodySiteManifest.Area) -> some View {
        let title = selected.map { s in s.region == .abdomen ? "Abdomen: \(s.quadrantTitle ?? "")" : "\(s.region.title), \(s.side.title.lowercased())" }
            ?? (area.side.map { "\(area.region.title), \($0.title.lowercased())" } ?? area.region.title)
        let subtitle = isReview
            ? (selected.map { "Spot \($0.index): \(reviewText(for: $0))" } ?? reviewText(forArea: area.id))
            : (selected.map { "Spot \($0.index). \(heat.historyText(for: $0))" } ?? "Tap the spot you used.")
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        return VStack(alignment: .leading, spacing: 14) {
            layout {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.title3.weight(.bold)).foregroundStyle(Daybook.ink)
                        .accessibilityIdentifier("site.card.title")
                    Text(subtitle).font(.subheadline).foregroundStyle(Daybook.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                if area.region.isSided { sideToggle(area.region) }
            }
            if !isDemo && !isReview {
                SetupPrimaryButton(title: selected == nil ? "Choose a spot" : "Use this spot", enabled: selected != nil,
                                   identifier: "site.use") {
                    if let selected { onFinish(selected) }
                }
            }
        }
        .padding(.horizontal, isReview ? 16 : 20).padding(.top, 14).padding(.bottom, isReview ? 16 : 10)
    }

    /// History only: how often and when a spot was last logged.
    private func reviewText(for spot: InjectionSpot) -> String {
        let count = heat.count(for: spot)
        guard count > 0, let last = heat.lastUsed[spot] else { return "no logs in this window" }
        return "\(count) \(count == 1 ? "log" : "logs"), last \(DayIdentity.short(key: nil, rawDate: last))"
    }

    private func reviewText(forArea id: String) -> String {
        let count = heat.count(inArea: id)
        return count == 0 ? "No logs in this window" : "\(count) \(count == 1 ? "log" : "logs"). Tap a spot for its last date."
    }

    private func sideToggle(_ region: BodyRegion) -> some View {
        AppSegmentedPicker(options: BodySide.allCases.map { (value: $0, title: $0.title, identifier: "site.side.\($0.rawValue)") },
                           selection: Binding(get: { side }, set: { value in
            guard side != value else { return }
            side = value
            selected = nil
            model.focus(areaID: "\(region.rawValue).\(value.rawValue)")
        }))
        .frame(maxWidth: 170)
    }
}

/// A numbered marker in the peptide's colour, matching its row in the list.
struct SitePinMark: View {
    var rank: Int
    var color: PeptideColor
    var size: CGFloat
    var body: some View {
        Text("\(rank)").font(.system(size: size * 0.46, weight: .heavy)).foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color.cap, in: Circle())
            .overlay(Circle().strokeBorder(.white, lineWidth: 2))
            .shadow(color: .black.opacity(0.24), radius: 3, y: 1.5)
    }
}

/// One tappable spot: outlined when unused lately, then darker with each log.
private struct SpotDot: View {
    var count: Int
    var isLast: Bool
    var isSelected: Bool
    var size: CGFloat
    @Environment(\.alongReducedMotion) private var reduceMotion

    static func fill(_ count: Int) -> Color {
        switch count {
        case ...0: .white
        case 1: Color(red: 0.72, green: 0.79, blue: 0.98)
        case 2: Color(red: 0.43, green: 0.55, blue: 0.93)
        default: Color(red: 0.12, green: 0.26, blue: 0.78)
        }
    }

    var body: some View {
        let onLight = count < 2
        ZStack {
            if isLast && !isSelected {
                Circle().strokeBorder(InjectionSitePicker.onBody, style: StrokeStyle(lineWidth: 1.8, dash: [3.5, 2.5])).frame(width: size + 10, height: size + 10)
            }
            Circle().fill(isSelected ? InjectionSitePicker.onBody : Self.fill(count))
                .overlay(Circle().strokeBorder(count == 0 && !isSelected ? Self.fill(3).opacity(0.55) : .white, lineWidth: 1.8))
                .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
                .frame(width: size, height: size)
            if isSelected {
                Circle().strokeBorder(InjectionSitePicker.onBody, lineWidth: 2).frame(width: size + 12, height: size + 12)
                Image(systemName: "checkmark").font(.system(size: size * 0.44, weight: .bold)).foregroundStyle(.white)
            } else if count > 0 {
                Text("\(count)").font(.system(size: size * 0.42, weight: .bold)).foregroundStyle(onLight ? InjectionSitePicker.onBody : .white)
            }
        }
        .scaleEffect(reduceMotion || !isSelected ? 1 : 1.06)
        .frame(width: size * 1.5, height: size * 1.5)
        .contentShape(Circle())
        .animation(reduceMotion ? nil : DaybookMotion.out(0.16), value: isSelected)
        .sensoryFeedback(.selection, trigger: isSelected)
    }
}
