import SwiftUI

/// Shown in place of a Plus feature on the free plan. Opens the paywall; never
/// hides or changes anything already saved.
struct PlusLockedCard: View {
    let feature: AlongPlus.Feature
    var note: String?
    @State private var showPlus = false

    var body: some View {
        Button { showPlus = true } label: {
            VStack(alignment: .leading, spacing: 10) {
                Label(feature.title, systemImage: feature.symbol)
                    .font(.headline).foregroundStyle(Daybook.ink)
                Text(feature.detail)
                    .font(.subheadline).foregroundStyle(Daybook.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if let note {
                    Text(note).font(.footnote).foregroundStyle(Daybook.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    Text("Included in Along Plus").font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Daybook.muted)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .daybookCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier("plus.locked.\(String(describing: feature))")
        .sheet(isPresented: $showPlus) { MembershipView(canClose: true) }
    }
}
