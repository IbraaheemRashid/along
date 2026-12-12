"""Check the shipping project's optional Google callback and App Group entitlements without using account credentials."""
import plistlib
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path


def check_project_settings():
    ios = Path(__file__).resolve().parents[2] / "apps/ios"

    # Verify both targets' checked-in entitlements declare the matching App Group and only the app reads weight.
    expected_group = "group.dev.along.prototype"
    app_entitlements = plistlib.loads((ios / "Along/Along.entitlements").read_bytes())
    widget_entitlements = plistlib.loads((ios / "AlongWidget/AlongWidget.entitlements").read_bytes())
    assert expected_group in app_entitlements.get("com.apple.security.application-groups", [])
    assert expected_group in widget_entitlements.get("com.apple.security.application-groups", [])
    assert app_entitlements.get("com.apple.developer.healthkit") is True
    assert "com.apple.developer.healthkit" not in widget_entitlements
    health = (ios / "Along/AppleWeightImport.swift").read_text()
    assert "requestAuthorization(toShare: [], read: [type])" in health and "HKQuantityType(.bodyMass)" in health
    assert "Default" in app_entitlements.get("com.apple.developer.applesignin", [])
    widget_snapshot = (ios / "Along/WidgetSnapshot.swift").read_text()
    assert f'static let appGroupID = "{expected_group}"' in widget_snapshot

    # Verify export compliance flag is declared on both targets.
    app_build_info = plistlib.loads((ios / "Along/BuildInfo.plist").read_bytes())
    assert "weigh-ins" in app_build_info["NSHealthShareUsageDescription"]
    assert "NSHealthUpdateUsageDescription" not in app_build_info
    widget_info = plistlib.loads((ios / "AlongWidget/Info.plist").read_bytes())
    assert app_build_info.get("ITSAppUsesNonExemptEncryption") is False
    assert widget_info.get("ITSAppUsesNonExemptEncryption") is False

    # Verify PrivacyInfo.xcprivacy on both targets declares required API reasons.
    app_privacy = plistlib.loads((ios / "Along/PrivacyInfo.xcprivacy").read_bytes())
    widget_privacy = plistlib.loads((ios / "AlongWidget/PrivacyInfo.xcprivacy").read_bytes())
    assert app_privacy.get("NSPrivacyTracking") is False
    assert widget_privacy.get("NSPrivacyTracking") is False
    app_apis = {entry["NSPrivacyAccessedAPIType"]: set(entry["NSPrivacyAccessedAPITypeReasons"]) for entry in app_privacy.get("NSPrivacyAccessedAPITypes", [])}
    widget_apis = {entry["NSPrivacyAccessedAPIType"]: set(entry["NSPrivacyAccessedAPITypeReasons"]) for entry in widget_privacy.get("NSPrivacyAccessedAPITypes", [])}
    assert {"CA92.1", "1C8F.1"}.issubset(app_apis.get("NSPrivacyAccessedAPICategoryUserDefaults", set()))
    assert "35F9.1" in app_apis.get("NSPrivacyAccessedAPICategorySystemBootTime", set())
    assert {"CA92.1", "1C8F.1"}.issubset(widget_apis.get("NSPrivacyAccessedAPICategoryUserDefaults", set()))
    app_data_types = {entry["NSPrivacyCollectedDataType"] for entry in app_privacy.get("NSPrivacyCollectedDataTypes", [])}
    assert {
        "NSPrivacyCollectedDataTypeEmailAddress",
        "NSPrivacyCollectedDataTypeName",
        "NSPrivacyCollectedDataTypeUserID",
        "NSPrivacyCollectedDataTypeHealth",
        "NSPrivacyCollectedDataTypeOtherUserContent",
        "NSPrivacyCollectedDataTypePurchaseHistory",
        "NSPrivacyCollectedDataTypeProductInteraction",
        "NSPrivacyCollectedDataTypeCrashData",
    }.issubset(app_data_types)
    assert widget_privacy.get("NSPrivacyCollectedDataTypes") == []

    with tempfile.TemporaryDirectory() as directory:
        root = Path(directory)
        (root / "Along").mkdir()
        (root / "AlongWidget").mkdir()
        generator = root / "generate_project.py"
        shutil.copyfile(ios / generator.name, generator)
        shutil.copyfile(ios / "Along/BuildInfo.plist", root / "Along/BuildInfo.plist")
        shutil.copyfile(ios / "Along/Along.entitlements", root / "Along/Along.entitlements")
        shutil.copyfile(ios / "Along/PrivacyInfo.xcprivacy", root / "Along/PrivacyInfo.xcprivacy")
        shutil.copyfile(ios / "Along/WidgetSnapshot.swift", root / "Along/WidgetSnapshot.swift")
        shutil.copyfile(ios / "Along/HealthKitStore.swift", root / "Along/HealthKitStore.swift")
        shutil.copyfile(ios / "AlongWidget/AlongWidget.swift", root / "AlongWidget/AlongWidget.swift")
        shutil.copyfile(ios / "AlongWidget/Info.plist", root / "AlongWidget/Info.plist")
        shutil.copyfile(ios / "AlongWidget/AlongWidget.entitlements", root / "AlongWidget/AlongWidget.entitlements")
        shutil.copyfile(ios / "AlongWidget/PrivacyInfo.xcprivacy", root / "AlongWidget/PrivacyInfo.xcprivacy")
        project = root / "Along.xcodeproj/project.pbxproj"

        # A configured build registers a typed URL-scheme array while retaining its billing settings,
        # and optionally attaches Secrets.xcconfig on Release when present.
        fixture = root / "Along/GoogleService-Info.plist"
        scheme = "com.googleusercontent.apps.0123-fixture"
        fixture.write_bytes(plistlib.dumps({"REVERSED_CLIENT_ID": scheme}))
        secrets = root / "Along/Secrets.xcconfig"
        secrets.write_text("ALONG_BILLING_ENTITLEMENT_ID = along.membership\n")
        subprocess.run([sys.executable, generator], check=True, stdout=subprocess.DEVNULL)
        generated = project.read_text()
        assert "INFOPLIST_FILE = .build/Along-Google-Info.plist;" in generated
        assert "INFOPLIST_KEY_CFBundleDisplayName = Along;" in generated
        assert "MARKETING_VERSION = 1.0.0;" in generated
        assert "CURRENT_PROJECT_VERSION = 6;" in generated
        assert generated.count("CODE_SIGN_ENTITLEMENTS = Along/Along.entitlements;") == 2
        assert generated.count("CODE_SIGN_ENTITLEMENTS = AlongWidget/AlongWidget.entitlements;") == 2
        assert "HealthKit.framework" not in generated
        assert "HealthKitStore.swift" not in generated
        assert generated.count("PrivacyInfo.xcprivacy") == 2
        assert 'path = "Secrets.xcconfig";' in generated
        assert "baseConfigurationReference =" in generated
        info = plistlib.loads((root / ".build/Along-Google-Info.plist").read_bytes())
        schemes = [item for entry in info["CFBundleURLTypes"] for item in entry["CFBundleURLSchemes"]]
        assert schemes == ["along", scheme]
        assert info["ITSAppUsesNonExemptEncryption"] is False
        assert info["ALONG_BILLING_ANNUAL_PRODUCT_ID"] == "$(ALONG_BILLING_ANNUAL_PRODUCT_ID)"
        assert info["ALONG_ANALYTICS_URL"] == "$(ALONG_ANALYTICS_URL)"
        assert info["ALONG_EVENTS_URL"] == "$(ALONG_EVENTS_URL)"
        assert info["ALONG_ASK_URL"] == "$(ALONG_ASK_URL)"

        # Removing the private configuration switches both build configurations back to the public plist.
        fixture.unlink()
        secrets.unlink()
        subprocess.run([sys.executable, generator], check=True, stdout=subprocess.DEVNULL)
        plain = project.read_text()
        assert plain.count("INFOPLIST_FILE = Along/BuildInfo.plist;") == 2
        assert "GoogleService-Info.plist" not in plain
        assert "Secrets.xcconfig" not in plain
        assert "baseConfigurationReference =" not in plain
        assert "HealthKit.framework" not in plain
        assert "HealthKitStore.swift" not in plain
        assert plain.count("PrivacyInfo.xcprivacy") == 2
        assert "INFOPLIST_KEY_CFBundleDisplayName = Along;" in plain
        assert "MARKETING_VERSION = 1.0.0;" in plain
        assert "CURRENT_PROJECT_VERSION = 6;" in plain
        assert plain.count("CODE_SIGN_ENTITLEMENTS = Along/Along.entitlements;") == 2
        assert plain.count("CODE_SIGN_ENTITLEMENTS = AlongWidget/AlongWidget.entitlements;") == 2
        public = plistlib.loads((root / "Along/BuildInfo.plist").read_bytes())
        assert public["CFBundleURLTypes"][0]["CFBundleURLSchemes"] == ["along"]
        assert public["ITSAppUsesNonExemptEncryption"] is False

    # Verify the checked-in project also wires both targets' entitlements, privacy manifests, and only the read-only weight importer.
    checked_in = (ios / "Along.xcodeproj/project.pbxproj").read_text()
    assert checked_in.count("CODE_SIGN_ENTITLEMENTS = Along/Along.entitlements;") == 2
    assert checked_in.count("CODE_SIGN_ENTITLEMENTS = AlongWidget/AlongWidget.entitlements;") == 2
    assert "HealthKit.framework" not in checked_in
    assert "AppleWeightImport.swift" in checked_in
    assert "HealthKitStore.swift" not in checked_in
    assert checked_in.count("PrivacyInfo.xcprivacy") == 2
    print("Configured and unconfigured iOS project settings + compliance checks passed")


if __name__ == "__main__":
    check_project_settings()
