# Along

**Your first peptide protocol, without the spreadsheet.** Along is a SwiftUI iOS app for people running 1–3 peptides who aren't biohackers. It sets up your week, reminds you, logs a dose in one tap and, after 4 weeks, shows how your own check-ins have changed. It never gives dosing or medical advice.

## Run it

Open [`plateful/apps/ios/Along.xcodeproj`](plateful/apps/ios/Along.xcodeproj) in Xcode, select the **Along** scheme and an iPhone Simulator, then Run. Along is free for one peptide. Along Plus adds unlimited peptides, the 4-week summary, backup, export and vials. In a Debug build, **Open design preview** on the paywall explores Plus without a subscription.

- [Open the iPhone walkthrough and simulator download](plateful/docs/iphone-walkthrough.md)
- [Full setup and development guide](plateful/README.md)
- [Build plan](plateful/docs/peptide-tracker-plan.md)
- [Current implementation and verification](plateful/docs/progress.md)

## Status

Local development build. A paid release still requires Apple signing, App Store Connect products, Superwall configuration, published legal pages and signed-device purchase testing. The yearly plan offers a 7-day trial when the App Store reports one. Sample data and development previews are labelled and never grant a real subscription.

Source code lives in `plateful/`; the folder name is historical.
