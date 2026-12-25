"""Generate the small native Xcode project without a third-party build generator."""
from pathlib import Path
import hashlib
import plistlib

root = Path(__file__).resolve().parent
along = root / "Along"
project = root / "Along.xcodeproj"
project.mkdir(exist_ok=True)

def ident(value):
    return hashlib.sha1(value.encode()).hexdigest()[:24].upper()

excluded_sources = {"HealthKitStore.swift", "HealthDashboardView.swift", "HealthModel.swift"}
files = sorted(f for f in along.glob("*.swift") if f.name not in excluded_sources)
widget_dir = root / "AlongWidget"
widget_files = sorted(widget_dir.glob("*.swift")) if widget_dir.is_dir() else []
has_widget = widget_dir.is_dir() and bool(widget_files)
secrets_xcconfig = along / "Secrets.xcconfig"
has_secrets_xcconfig = secrets_xcconfig.exists()
google_plist = along / "GoogleService-Info.plist"
reversed_client_id = None
if google_plist.exists():
    with google_plist.open("rb") as handle:
        info = plistlib.load(handle)
    reversed_client_id = info.get("REVERSED_CLIENT_ID")

lines = ["// !$*UTF8*$!", "{", "archiveVersion = 1;", "classes = {};", "objectVersion = 56;", "objects = {"]

def obj(key, content):
    lines.append(f"{ident(key)} = {{ {content} }};")

for file in files:
    obj("build:" + file.name, f'isa = PBXBuildFile; fileRef = {ident("file:" + file.name)};')
    obj("file:" + file.name, f'isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = "{file.name}"; sourceTree = "<group>";')

obj("product", "isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = Along.app; sourceTree = BUILT_PRODUCTS_DIR;")
obj("assets", "isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = Assets.xcassets; sourceTree = \"<group>\";")
obj("assetbuild", f'isa = PBXBuildFile; fileRef = {ident("assets")};')
obj("privacy", "isa = PBXFileReference; lastKnownFileType = text.xml; path = PrivacyInfo.xcprivacy; sourceTree = \"<group>\";")
obj("privacybuild", f'isa = PBXBuildFile; fileRef = {ident("privacy")};')
obj("storekit", "isa = PBXFileReference; lastKnownFileType = text; path = Along.storekit; sourceTree = \"<group>\";")
obj("entitlements", "isa = PBXFileReference; lastKnownFileType = text.plist.entitlements; path = Along.entitlements; sourceTree = \"<group>\";")
obj("authservice", "isa = PBXFileReference; lastKnownFileType = wrapper.framework; name = AuthenticationServices.framework; path = System/Library/Frameworks/AuthenticationServices.framework; sourceTree = SDKROOT;")
obj("authservicebuild", f'isa = PBXBuildFile; fileRef = {ident("authservice")};')

resource_builds = [ident("assetbuild"), ident("privacybuild")]
source_children = [ident("file:" + f.name) for f in files] + [ident("assets"), ident("privacy"), ident("storekit"), ident("entitlements")]
if has_secrets_xcconfig:
    obj("secretsxcconfig", 'isa = PBXFileReference; lastKnownFileType = text.xcconfig; path = "Secrets.xcconfig"; sourceTree = "<group>";')
    source_children.append(ident("secretsxcconfig"))
if google_plist.exists():
    obj("googleplist", 'isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = "GoogleService-Info.plist"; sourceTree = "<group>";')
    obj("googleplistbuild", f'isa = PBXBuildFile; fileRef = {ident("googleplist")};')
    resource_builds.append(ident("googleplistbuild"))
    source_children.append(ident("googleplist"))

obj("sourcegroup", f'isa = PBXGroup; children = ({",".join(source_children)},); path = Along; sourceTree = "<group>";')
product_children = [ident("product")] + ([ident("widgetproduct")] if has_widget else [])
obj("productgroup", f'isa = PBXGroup; children = ({",".join(product_children)},); name = Products; sourceTree = "<group>";')
root_children = [ident("sourcegroup")] + ([ident("widgetgroup")] if has_widget else []) + [ident("uitestgroup"), ident("productgroup")]
obj("rootgroup", f'isa = PBXGroup; children = ({",".join(root_children)},); sourceTree = "<group>";')
obj("sources", f'isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ({",".join(ident("build:"+f.name) for f in files)},); runOnlyForDeploymentPostprocessing = 0;')

# Packages
obj("superwallpackage", 'isa = XCRemoteSwiftPackageReference; repositoryURL = "https://github.com/superwall/Superwall-iOS.git"; requirement = { kind = exactVersion; version = 4.18.3; };')
obj("superwallproduct", f'isa = XCSwiftPackageProductDependency; package = {ident("superwallpackage")}; productName = SuperwallKit;')
obj("superwallbuild", f'isa = PBXBuildFile; productRef = {ident("superwallproduct")};')

obj("firebasepackage", 'isa = XCRemoteSwiftPackageReference; repositoryURL = "https://github.com/firebase/firebase-ios-sdk.git"; requirement = { kind = upToNextMajorVersion; minimumVersion = 11.6.0; };')
firebase_products = [
    ("FirebaseCore", "firebasecore"),
    ("FirebaseAuth", "firebaseauth"),
    ("FirebaseFirestore", "firebasefirestore"),
    ("FirebaseCrashlytics", "firebasecrashlytics"),
]
for product_name, key in firebase_products:
    obj(key + "product", f'isa = XCSwiftPackageProductDependency; package = {ident("firebasepackage")}; productName = {product_name};')
    obj(key + "build", f'isa = PBXBuildFile; productRef = {ident(key + "product")};')

obj("googlesigninpackage", 'isa = XCRemoteSwiftPackageReference; repositoryURL = "https://github.com/google/GoogleSignIn-iOS.git"; requirement = { kind = upToNextMajorVersion; minimumVersion = 8.0.0; };')
obj("googlesigninproduct", f'isa = XCSwiftPackageProductDependency; package = {ident("googlesigninpackage")}; productName = GoogleSignIn;')
obj("googlesigninbuild", f'isa = PBXBuildFile; productRef = {ident("googlesigninproduct")};')

framework_builds = [
    ident("superwallbuild"),
    ident("authservicebuild"),
    ident("firebasecorebuild"),
    ident("firebaseauthbuild"),
    ident("firebasefirestorebuild"),
    ident("firebasecrashlyticsbuild"),
    ident("googlesigninbuild"),
]
obj("frameworks", f'isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = ({",".join(framework_builds)},); runOnlyForDeploymentPostprocessing = 0;')
obj("resources", f'isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = ({",".join(resource_builds)},); runOnlyForDeploymentPostprocessing = 0;')

info_plist = Path("Along/BuildInfo.plist")
if reversed_client_id:
    # URL types must be a plist array of dictionaries for iOS to register the callback.
    with (root / info_plist).open("rb") as handle:
        build_info = plistlib.load(handle)
    # Keep the app scheme (`along`) and add the Google callback beside it.
    url_types = list(build_info.get("CFBundleURLTypes") or [])
    existing = [scheme for item in url_types for scheme in item.get("CFBundleURLSchemes") or []]
    if reversed_client_id not in existing:
        url_types.append({
            "CFBundleTypeRole": "Editor",
            "CFBundleURLName": "google-sign-in",
            "CFBundleURLSchemes": [reversed_client_id],
        })
    build_info["CFBundleURLTypes"] = url_types
    info_plist = Path(".build/Along-Google-Info.plist")
    (root / info_plist).parent.mkdir(exist_ok=True)
    (root / info_plist).write_bytes(plistlib.dumps(build_info))

package_product_deps = ",".join(
    [ident("superwallproduct")]
    + [ident(key + "product") for _, key in firebase_products]
    + [ident("googlesigninproduct")]
)
package_refs = ",".join([
    ident("superwallpackage"),
    ident("firebasepackage"),
    ident("googlesigninpackage"),
])

for scope in ["project", "target"]:
    for config in ["Debug", "Release"]:
        settings = "CLANG_ENABLE_MODULES = YES; SDKROOT = iphoneos; IPHONEOS_DEPLOYMENT_TARGET = 17.0; SWIFT_VERSION = 5.0;"
        if scope == "target":
            settings += " ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;"
            settings += (
                ' PRODUCT_NAME = Along; PRODUCT_BUNDLE_IDENTIFIER = dev.along.prototype; TARGETED_DEVICE_FAMILY = "1,2";'
                f" GENERATE_INFOPLIST_FILE = YES; INFOPLIST_FILE = {info_plist}; INFOPLIST_KEY_CFBundleDisplayName = Along;"
                ' INFOPLIST_KEY_LSApplicationCategoryType = "public.app-category.healthcare-fitness";'
                " INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;"
                " INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents = YES;"
                " INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone = UIInterfaceOrientationPortrait;"
                ' INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad = "UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight";'
                " INFOPLIST_KEY_FIREBASE_ANALYTICS_COLLECTION_ENABLED = NO;"
                " CURRENT_PROJECT_VERSION = 6; MARKETING_VERSION = 1.0.0; CODE_SIGN_STYLE = Automatic;"
                " CODE_SIGN_ENTITLEMENTS = Along/Along.entitlements; SWIFT_EMIT_LOC_STRINGS = YES;"
            )
        if config == "Debug":
            settings += ' ONLY_ACTIVE_ARCH = YES; SWIFT_OPTIMIZATION_LEVEL = "-Onone"; DEBUG_INFORMATION_FORMAT = dwarf; SWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG;'
            if scope == "target":
                settings += (
                    ' ALONG_BILLING_ANNUAL_PRODUCT_ID = "dev.along.membership.annual";'
                    ' ALONG_BILLING_MONTHLY_PRODUCT_ID = "dev.along.membership.monthly";'
                    ' ALONG_SUPERWALL_PUBLIC_KEY = "pk_local_storekit";'
                    ' ALONG_BILLING_ENTITLEMENT_ID = "along.membership";'
                    ' ALONG_TERMS_URL = "https://ibraaheemrashid.github.io/along/terms";'
                    ' ALONG_PRIVACY_URL = "https://ibraaheemrashid.github.io/along/privacy";'
                    ' ALONG_EULA_URL = "https://ibraaheemrashid.github.io/along/eula";'
                )
        else:
            settings += ' SWIFT_OPTIMIZATION_LEVEL = "-O"; DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";'
        base_config = f"baseConfigurationReference = {ident('secretsxcconfig')}; " if (scope == "target" and config == "Release" and has_secrets_xcconfig) else ""
        obj(scope + config, f"isa = XCBuildConfiguration; {base_config}buildSettings = {{ {settings} }}; name = {config};")
    obj(
        scope + "configs",
        f"isa = XCConfigurationList; buildConfigurations = ({ident(scope + 'Debug')},{ident(scope + 'Release')},); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;",
    )

target_build_phases = [ident("sources"), ident("frameworks"), ident("resources")]
target_dependencies = []

if has_widget:
    widget_source_builds = []
    widget_group_children = []
    for wf in widget_files:
        obj("widgetbuild:" + wf.name, f'isa = PBXBuildFile; fileRef = {ident("widgetfile:" + wf.name)};')
        obj("widgetfile:" + wf.name, f'isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = "{wf.name}"; sourceTree = "<group>";')
        widget_source_builds.append(ident("widgetbuild:" + wf.name))
        widget_group_children.append(ident("widgetfile:" + wf.name))
    # App files the widget compiles too: the plan it reads, the log action and the drawings.
    for name in ["WidgetSnapshot.swift", "LogDoseIntent.swift", "DaybookPalette.swift", "Postmark.swift", "VaultArt.swift"]:
        if (along / name).exists():
            obj("widgetshared:" + name, f'isa = PBXBuildFile; fileRef = {ident("file:" + name)};')
            widget_source_builds.append(ident("widgetshared:" + name))
    obj("widgetinfoplist", 'isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = "Info.plist"; sourceTree = "<group>";')
    widget_group_children.append(ident("widgetinfoplist"))
    obj("widgetentitlements", 'isa = PBXFileReference; lastKnownFileType = text.plist.entitlements; path = "AlongWidget.entitlements"; sourceTree = "<group>";')
    widget_group_children.append(ident("widgetentitlements"))
    obj("widgetprivacy", 'isa = PBXFileReference; lastKnownFileType = text.xml; path = "PrivacyInfo.xcprivacy"; sourceTree = "<group>";')
    obj("widgetprivacybuild", f'isa = PBXBuildFile; fileRef = {ident("widgetprivacy")};')
    widget_group_children.append(ident("widgetprivacy"))
    obj("widgetgroup", f'isa = PBXGroup; children = ({",".join(widget_group_children)},); path = AlongWidget; sourceTree = "<group>";')
    obj("widgetproduct", 'isa = PBXFileReference; explicitFileType = "wrapper.app-extension"; includeInIndex = 0; path = AlongWidgetExtension.appex; sourceTree = BUILT_PRODUCTS_DIR;')
    obj("widgetkit", 'isa = PBXFileReference; lastKnownFileType = wrapper.framework; name = WidgetKit.framework; path = System/Library/Frameworks/WidgetKit.framework; sourceTree = SDKROOT;')
    obj("widgetkitbuild", f'isa = PBXBuildFile; fileRef = {ident("widgetkit")};')
    obj("swiftui", 'isa = PBXFileReference; lastKnownFileType = wrapper.framework; name = SwiftUI.framework; path = System/Library/Frameworks/SwiftUI.framework; sourceTree = SDKROOT;')
    obj("swiftuibuild", f'isa = PBXBuildFile; fileRef = {ident("swiftui")};')
    obj("widgetsources", f'isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ({",".join(widget_source_builds)},); runOnlyForDeploymentPostprocessing = 0;')
    obj("widgetframeworks", f'isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = ({ident("widgetkitbuild")},{ident("swiftuibuild")},); runOnlyForDeploymentPostprocessing = 0;')
    obj("widgetresources", f'isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = ({ident("widgetprivacybuild")},); runOnlyForDeploymentPostprocessing = 0;')
    for config in ["Debug", "Release"]:
        widget_settings = (
            "CLANG_ENABLE_MODULES = YES; SDKROOT = iphoneos; IPHONEOS_DEPLOYMENT_TARGET = 17.0; SWIFT_VERSION = 5.0;"
            ' PRODUCT_NAME = AlongWidgetExtension; PRODUCT_BUNDLE_IDENTIFIER = dev.along.prototype.widget; TARGETED_DEVICE_FAMILY = "1,2";'
            " GENERATE_INFOPLIST_FILE = YES; INFOPLIST_FILE = AlongWidget/Info.plist; INFOPLIST_KEY_CFBundleDisplayName = Along;"
            " CURRENT_PROJECT_VERSION = 6; MARKETING_VERSION = 1.0.0; CODE_SIGN_STYLE = Automatic; CODE_SIGN_ENTITLEMENTS = AlongWidget/AlongWidget.entitlements; SKIP_INSTALL = YES;"
            ' LD_RUNPATH_SEARCH_PATHS = ("$(inherited)", "@executable_path/Frameworks", "@executable_path/../../Frameworks"); SWIFT_EMIT_LOC_STRINGS = YES;'
        )
        if config == "Debug":
            widget_settings += ' ONLY_ACTIVE_ARCH = YES; SWIFT_OPTIMIZATION_LEVEL = "-Onone"; DEBUG_INFORMATION_FORMAT = dwarf; SWIFT_ACTIVE_COMPILATION_CONDITIONS = "DEBUG WIDGET_EXTENSION";'
        else:
            widget_settings += ' SWIFT_OPTIMIZATION_LEVEL = "-O"; DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym"; SWIFT_ACTIVE_COMPILATION_CONDITIONS = WIDGET_EXTENSION;'
        obj("widget" + config, f"isa = XCBuildConfiguration; buildSettings = {{ {widget_settings} }}; name = {config};")
    obj("widgetconfigs", f'isa = XCConfigurationList; buildConfigurations = ({ident("widgetDebug")},{ident("widgetRelease")},); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
    obj(
        "widgettarget",
        f'isa = PBXNativeTarget; buildConfigurationList = {ident("widgetconfigs")}; buildPhases = ({ident("widgetsources")},{ident("widgetframeworks")},{ident("widgetresources")},); buildRules = (); dependencies = (); name = AlongWidgetExtension; productName = AlongWidgetExtension; productReference = {ident("widgetproduct")}; productType = "com.apple.product-type.app-extension";',
    )
    obj("widgetproxy", f'isa = PBXContainerItemProxy; containerPortal = {ident("project")}; proxyType = 1; remoteGlobalIDString = {ident("widgettarget")}; remoteInfo = AlongWidgetExtension;')
    obj("widgetdependency", f'isa = PBXTargetDependency; target = {ident("widgettarget")}; targetProxy = {ident("widgetproxy")};')
    obj("widgetembedfile", f'isa = PBXBuildFile; fileRef = {ident("widgetproduct")}; settings = {{ ATTRIBUTES = (RemoveHeadersOnCopy, ); }};')
    obj("widgetembedphase", f'isa = PBXCopyFilesBuildPhase; buildActionMask = 2147483647; dstPath = ""; dstSubfolderSpec = 13; files = ({ident("widgetembedfile")},); name = "Embed Foundation Extensions"; runOnlyForDeploymentPostprocessing = 0;')
    target_build_phases.append(ident("widgetembedphase"))
    target_dependencies.append(ident("widgetdependency"))

obj(
    "target",
    f'isa = PBXNativeTarget; buildConfigurationList = {ident("targetconfigs")}; buildPhases = ({",".join(target_build_phases)},); buildRules = (); dependencies = ({",".join(target_dependencies)}{"," if target_dependencies else ""}); name = Along; productName = Along; packageProductDependencies = ({package_product_deps},); productReference = {ident("product")}; productType = "com.apple.product-type.application";',
)

obj("uitestfile", "isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = AlongUITests.swift; sourceTree = \"<group>\";")
obj("uitestbuildfile", f'isa = PBXBuildFile; fileRef = {ident("uitestfile")};')
obj("uitestgroup", f'isa = PBXGroup; children = ({ident("uitestfile")},); path = AlongUITests; sourceTree = "<group>";')
obj("uitestproduct", "isa = PBXFileReference; explicitFileType = wrapper.cfbundle; path = AlongUITests.xctest; sourceTree = BUILT_PRODUCTS_DIR;")
obj("uitestsources", f'isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ({ident("uitestbuildfile")},); runOnlyForDeploymentPostprocessing = 0;')
obj("uitestframeworks", "isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;")
obj("uiteststorekit", f'isa = PBXBuildFile; fileRef = {ident("storekit")};')
obj("uitestresources", f'isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = ({ident("uiteststorekit")},); runOnlyForDeploymentPostprocessing = 0;')
obj("uitestproxy", f'isa = PBXContainerItemProxy; containerPortal = {ident("project")}; proxyType = 1; remoteGlobalIDString = {ident("target")}; remoteInfo = Along;')
obj("uitestdependency", f'isa = PBXTargetDependency; target = {ident("target")}; targetProxy = {ident("uitestproxy")};')
for config in ["Debug", "Release"]:
    obj(
        "uitest" + config,
        'isa = XCBuildConfiguration; buildSettings = { SDKROOT = iphoneos; IPHONEOS_DEPLOYMENT_TARGET = 17.0; SWIFT_VERSION = 5.0; GENERATE_INFOPLIST_FILE = YES; PRODUCT_NAME = AlongUITests; PRODUCT_BUNDLE_IDENTIFIER = dev.along.prototype.UITests; TARGETED_DEVICE_FAMILY = "1,2"; TEST_TARGET_NAME = Along; CODE_SIGN_STYLE = Automatic; }; name = '
        + config
        + ";",
    )
obj("uitestconfigs", f'isa = XCConfigurationList; buildConfigurations = ({ident("uitestDebug")},{ident("uitestRelease")},); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
obj(
    "uitesttarget",
    f'isa = PBXNativeTarget; buildConfigurationList = {ident("uitestconfigs")}; buildPhases = ({ident("uitestsources")},{ident("uitestframeworks")},{ident("uitestresources")},); buildRules = (); dependencies = ({ident("uitestdependency")},); name = AlongUITests; productName = AlongUITests; productReference = {ident("uitestproduct")}; productType = "com.apple.product-type.bundle.ui-testing";',
)
project_targets = [ident("target")] + ([ident("widgettarget")] if has_widget else []) + [ident("uitesttarget")]
obj(
    "project",
    f'isa = PBXProject; attributes = {{ BuildIndependentTargetsInParallel = YES; LastSwiftUpdateCheck = 2630; LastUpgradeCheck = 2630; TargetAttributes = {{ {ident("uitesttarget")} = {{ TestTargetID = {ident("target")}; }}; }}; }}; buildConfigurationList = {ident("projectconfigs")}; compatibilityVersion = "Xcode 14.0"; developmentRegion = en; hasScannedForEncodings = 0; knownRegions = (en,Base,); mainGroup = {ident("rootgroup")}; packageReferences = ({package_refs},); productRefGroup = {ident("productgroup")}; projectDirPath = ""; projectRoot = ""; targets = ({",".join(project_targets)},);',
)

lines += ["};", f'rootObject = {ident("project")};', "}"]
(project / "project.pbxproj").write_text("\n".join(lines) + "\n")

schemes = project / "xcshareddata/xcschemes"
schemes.mkdir(parents=True, exist_ok=True)
reference = f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{ident("target")}" BuildableName="Along.app" BlueprintName="Along" ReferencedContainer="container:Along.xcodeproj"/>'
(schemes / "Along.xcscheme").write_text(
    f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2630" version="1.3">
 <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{reference}</BuildActionEntry></BuildActionEntries></BuildAction>
 <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables><TestableReference skipped="NO"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{ident('uitesttarget')}" BuildableName="AlongUITests.xctest" BlueprintName="AlongUITests" ReferencedContainer="container:Along.xcodeproj"/></TestableReference></Testables></TestAction>
 <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{reference}</BuildableProductRunnable><StoreKitConfigurationFileReference identifier = "../../Along/Along.storekit"/></LaunchAction>
 <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{reference}</BuildableProductRunnable></ProfileAction>
 <AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
'''
)
extra = " + GoogleService-Info.plist" if google_plist.exists() else " (no GoogleService-Info.plist yet)"
widget_extra = f" + AlongWidgetExtension ({len(widget_files)} Swift files)" if has_widget else ""
secrets_extra = " + Secrets.xcconfig (Release)" if has_secrets_xcconfig else ""
print(f"Generated {project} ({len(files)} Swift files{widget_extra}{extra}{secrets_extra})")
if not has_secrets_xcconfig:
    print(
        "WARNING: Along/Secrets.xcconfig is missing. Release/TestFlight archives will leave "
        "ALONG_BILLING_*, ALONG_SUPERWALL_PUBLIC_KEY, and ALONG_*_URL empty (purchases disabled). "
        "Copy Along/Secrets.example.xcconfig → Along/Secrets.xcconfig and fill production values "
        "(never commit Secrets.xcconfig)."
    )
