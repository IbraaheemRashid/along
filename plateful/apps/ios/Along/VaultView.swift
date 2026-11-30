import SwiftUI

/// Vault: the vials and bac water the person has on hand, with amounts they
/// enter themselves. Storage only — nothing here is calculated from doses.
struct VaultView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Vault").font(.system(size: 30, weight: .bold)).tracking(-0.6).foregroundStyle(SetupTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("vault.title")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 8)
            }
            .padding(.horizontal, 20).padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .appBackground()
    }
}
