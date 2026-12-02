#!/usr/bin/env python3
"""Run Along's local feature XCUITests on an iPhone Simulator."""

import argparse
import json
import os
from pathlib import Path
import re
import shlex
import subprocess
import sys
import tempfile


ROOT = Path(__file__).resolve().parents[1]
PROJECT = ROOT / "apps/ios/Along.xcodeproj"
TEST_FILE = ROOT / "apps/ios/AlongUITests/AlongUITests.swift"
OUTPUT = ROOT / ".build/feature-tests"
TARGET = "AlongUITests/AlongUITests"

# Use exact XCTest method names. --list and --dry-run check these against the source.
GROUPS = {
    "setup": ("Onboarding, resume and the local preview", [
        "testFullSetupStopsAtPaywallAndCanOpenExplicitDesignPreview",
        "testSetupWithoutWeightGoalSkipsWeightScreens",
        "testIncompleteSetupResumesAtSavedStep",
        "testSetupSupportsDarkModeAndLargestAccessibilityText",
    ]),
    "home": ("Today's doses, planned days and dose corrections", [
        "testNextDoseOpensItsPlannedDay",
        "testOneTapDoseShowsActualTimeAndAppearsInCalendarWithoutANote",
        "testSavedHomeDoseReopensAndPreservesChangesAfterRelaunch",
        "testTodayLogsDosesAndDoseSheetSavesDetails",
    ]),
    "vault": ("Manual vial and bac water inventory", [
        "testVaultAddsMixesUpdatesAndFinishesAVial",
        "testVaultAddsAndOpensBacWater",
        "testLoggingADoseLeavesVaultAmountsUnchanged",
    ]),
    "progress": ("History, weight logging, site review and journal notes", [
        "testProgressSwitchesBetweenAllFourSegments",
        "testHistoryScopesByMonthAndPeptideAndOpensArchivedDay",
        "testWeightPreferenceHidesAndRestoresSetupWeight",
    ]),
    "peptides": ("Library, schedules, editing, colours and missing-peptide requests", [
        "testEmptyHomeOpensPeptideEditorDirectly",
        "testHomeAddsAnotherPeptideFromTheFullLibrary",
        "testProtocolAddsAndEditsPeptide",
        "testPeptideColourPersistsAfterEditing",
        "testRequestMissingPeptideFromHome",
    ]),
    "settings": ("Reminder controls, backup access and unpaid data controls", [
        "testBackupAndReminderScreensAreAvailableInPreview",
        "testUnpaidDataControlsRemainAvailable",
        "testSignInCanOpenBackupFromSetupAndSettings",
    ]),
    "appearance": ("Review captures for light, dark, largest text and peptide colours", [
        "testMainTabsExposeControlsAndReadableText",
        "testVaultReviewScreensLight",
        "testVaultReviewScreensDark",
        "testVaultReviewScreensLargestText",
        "testPeptideColoursReview",
    ]),
    "syringe": ("Fixed sample in the developer-only syringe prototype", [
        "testSyringePrototypeConvertsSampleAndRespondsToDrag",
    ]),
}


def simulator(requested, env):
    data = subprocess.check_output(
        ["xcrun", "simctl", "list", "devices", "available", "-j"], env=env, text=True
    )
    candidates = []
    for runtime, devices in json.loads(data)["devices"].items():
        version = re.fullmatch(r".*\.SimRuntime\.iOS-(\d+(?:-\d+)*)", runtime)
        if not version:
            continue
        parts = tuple(int(part) for part in version[1].split("-"))
        if parts < (17,):  # Along's deployment target is iOS 17.
            continue
        for device in devices:
            if not device.get("deviceTypeIdentifier", "").split(".")[-1].startswith("iPhone-"):
                continue
            if requested and requested.lower() != device["udid"].lower():
                continue
            candidates.append((device["state"] == "Booted", parts, device["name"], device["udid"]))
    if not candidates:
        raise ValueError("No matching iPhone Simulator with iOS 17 or later. "
                         "Use 'xcrun simctl list devices available' to see installed devices.")
    _, _, name, udid = max(candidates)
    print(f"Simulator: {name} ({udid})", flush=True)
    return udid


def main():
    parser = argparse.ArgumentParser(description=__doc__, epilog=(
        "Each test uses a fresh UUID journal. Combine groups in one invocation. "
        "'all' selects these local suites only. Live account tests run separately."
    ))
    parser.add_argument("groups", nargs="*", metavar="GROUP", help="one or more group names, or all")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--list", action="store_true", help="show groups and exact test names")
    mode.add_argument("--dry-run", action="store_true", help="print the selection and command without starting Xcode")
    parser.add_argument("--device", metavar="UDID", help="select an available iPhone Simulator (default: prefer a booted iPhone)")
    parser.add_argument("--derived-data", type=Path, help="reuse an existing local Xcode build directory")
    args = parser.parse_args()
    for group in args.groups:
        if group != "all" and group not in GROUPS:
            parser.error(f"unknown group {group!r}; choose from {', '.join(GROUPS)} or all")
    if not args.groups and not args.list:
        parser.error("choose a group or pass --list")
    groups = list(GROUPS) if not args.groups or "all" in args.groups else list(dict.fromkeys(args.groups))
    available = set(re.findall(r"\bfunc\s+(test\w+)\s*\(\s*\)", TEST_FILE.read_text(encoding="utf-8")))
    tests = []
    for group in groups:
        description, methods = GROUPS[group]
        missing = set(methods) - available
        if missing:
            parser.error(f"{group} references missing XCUITest methods: {', '.join(sorted(missing))}")
        print(f"{group} — {description} ({len(methods)})")
        if args.list:
            for name in methods:
                print(f"  {TARGET}/{name}")
        tests.extend(methods)
    if args.list:
        return 0
    tests = list(dict.fromkeys(tests))
    env = os.environ.copy()
    if args.dry_run:
        device = args.device or "<available-iPhone-UDID>"
        run = OUTPUT / "runs/<new-run>"
    else:
        # Respect custom Xcode installations; use standard Xcode when only CLI tools are selected.
        default = Path("/Applications/Xcode.app/Contents/Developer")
        if "DEVELOPER_DIR" not in env and default.is_dir():
            selected = subprocess.check_output(["xcode-select", "-p"], text=True).strip()
            if selected.endswith("/CommandLineTools"):
                env["DEVELOPER_DIR"] = str(default)
        device = simulator(args.device, env)
        (OUTPUT / "runs").mkdir(parents=True, exist_ok=True)
        run = Path(tempfile.mkdtemp(prefix="-".join(groups) + "-", dir=OUTPUT / "runs"))

    bundle = run / "Along.xcresult"
    command = [
        "xcodebuild", "-project", str(PROJECT), "-scheme", "Along", "-configuration", "Debug",
        "-destination", f"platform=iOS Simulator,id={device}", "-parallel-testing-enabled", "NO",
        "-derivedDataPath", str(args.derived_data or OUTPUT / "DerivedData" / device), "-resultBundlePath", str(bundle),
        *[f"-only-testing:{TARGET}/{name}" for name in tests],
        "CODE_SIGN_IDENTITY=-", "DEVELOPMENT_TEAM=ALONGUITST", "test",
    ]
    print(f"{len(tests)} unique tests\n{shlex.join(command)}", flush=True)
    if args.dry_run:
        return 0
    print(f"Result bundle: {bundle}", flush=True)
    subprocess.run(command, check=True, env=env)
    result = json.loads(subprocess.check_output([
        "xcrun", "xcresulttool", "get", "test-results", "summary", "--path", str(bundle)
    ], env=env, text=True))
    if (result.get("passedTests"), result.get("failedTests"), result.get("skippedTests")) != (len(tests), 0, 0):
        raise ValueError(f"Expected {len(tests)} passes and zero skips or failures. See {bundle}.")
    print(f"{len(tests)} passed. Result bundle: {bundle}")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except subprocess.CalledProcessError as error:
        sys.exit(error.returncode)
    except (OSError, ValueError) as error:
        sys.exit(str(error))
