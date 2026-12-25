#!/usr/bin/env python3
"""Every iOS app test, pass or fail, spread over several simulators at once.

    python3 scripts/check-ui.py                  every test
    python3 scripts/check-ui.py testA testB      only these

The first run makes its own simulators, "Along Test 1" to 4. Set ALONG_SIM_COUNT for
fewer, ALONG_SIM_IDS to use ones you already have, or ALONG_BUILD_DIR to reuse a build
folder. Logs and results: .build/ui/.

A failed test runs once more on its own, so a slow moment and a real fault read differently.
"""
import concurrent.futures
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent
IOS, OUT = ROOT / "apps/ios", ROOT / ".build/ui"
XCODE = ["xcodebuild", "-project", "Along.xcodeproj", "-scheme", "Along", "-derivedDataPath", os.environ.get("ALONG_BUILD_DIR", str(OUT / "build"))]
TIMES = OUT / "times.json"


def simctl(*arguments):
    return subprocess.run(["xcrun", "simctl", *arguments], capture_output=True, text=True, check=True).stdout


def live_tests():
    source = (IOS / "AlongUITests/AlongUITests.swift").read_text()
    parts = re.split(r"\n    (?:@MainActor )?func (test\w+)\(\)[^\n]*\{\n", source)
    return [name for name, body in zip(parts[1::2], parts[2::2]) if not body.lstrip().startswith("throw XCTSkip")]


def devices():
    listing = json.loads(simctl("list", "devices", "available", "-j"))["devices"].values()
    return {device["name"]: device for group in listing for device in group}


def simulators():
    if ids := os.environ.get("ALONG_SIM_IDS"):
        return ids.split()
    kinds = [kind["name"] for kind in json.loads(simctl("list", "devicetypes", "-j"))["devicetypes"]]
    newest = max((kind for kind in kinds if re.fullmatch(r"iPhone \d+ Pro", kind)), key=lambda kind: int(kind.split()[1]))
    have = devices()
    names = [f"Along Test {number + 1}" for number in range(int(os.environ.get("ALONG_SIM_COUNT", 4)))]
    return [have[name]["udid"] if name in have else simctl("create", name, newest).strip() for name in names]


def build():
    command = XCODE + ["-configuration", "Debug", "-destination", "generic/platform=iOS Simulator", "ONLY_ACTIVE_ARCH=YES",
                       "ARCHS=arm64", "CODE_SIGN_IDENTITY=-", "DEVELOPMENT_TEAM=ALONGUITST",
                       "COMPILER_INDEX_STORE_ENABLE=NO", "DEBUG_INFORMATION_FORMAT=dwarf", "build-for-testing"]
    with (OUT / "build.log").open("w") as log:
        if subprocess.run(command, cwd=IOS, stdout=log, stderr=subprocess.STDOUT).returncode == 0:
            return
    errors = sorted({line for line in (OUT / "build.log").read_text().splitlines() if "error:" in line})
    sys.exit("The app didn't build:\n" + "\n".join(errors[:10]))


def share(tests, limit):
    """Longest first, each to whichever simulator has least to do.

    Starting a simulator costs about a minute, so a short list gets fewer of them.
    """
    known = json.loads(TIMES.read_text()) if TIMES.exists() else {}
    count = min(limit, max(1, round(sum(known.get(name, 30) for name in tests) / 90)))
    piles = [[] for _ in range(count)]
    for test in sorted(tests, key=lambda name: -known.get(name, 30)):
        min(piles, key=lambda pile: sum(known.get(name, 30) for name in pile)).append(test)
    return [pile for pile in piles if pile]


def run(name, simulator, tests):
    log, bundle = OUT / f"{name}.log", OUT / f"{name}.xcresult"
    shutil.rmtree(bundle, ignore_errors=True)
    command = XCODE + ["test-without-building", "-destination", f"platform=iOS Simulator,id={simulator}", "-resultBundlePath", str(bundle)]
    with log.open("w") as file:
        subprocess.run(command + [f"-only-testing:AlongUITests/AlongUITests/{test}" for test in tests],
                       cwd=IOS, stdout=file, stderr=subprocess.STDOUT)
    text = log.read_text(errors="ignore")
    ended = {test: (state, float(seconds)) for test, state, seconds in
             re.findall(r"AlongUITests (\w+)\]' (passed|failed|skipped) \(([\d.]+) seconds\)", text)}
    reasons = {}
    for line, test, reason in re.findall(r"AlongUITests\.swift:(\d+): error: -\[AlongUITests\.AlongUITests (\w+)\] : (.*)", text):
        reasons.setdefault(test, f"line {line}: {reason[:200]}")
    for test, reason in re.findall(r"-\[AlongUITests\.AlongUITests (\w+)\] : Test skipped - (.*)", text):
        reasons.setdefault(test, reason[:200])
    return {test: (*ended.get(test, ("failed", 0.0)), reasons.get(test, "" if test in ended else "never finished")) for test in tests}


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    started, tests = time.time(), sys.argv[1:] or live_tests()
    build()
    print(f"built in {time.time() - started:.0f}s", flush=True)
    available = simulators()
    piles = share(tests, len(available))
    chosen = available[:len(piles)]
    booted = {device["udid"] for device in devices().values() if device["state"] == "Booted"}
    try:
        for simulator in chosen:  # one at a time: starting several at once swamps the Mac
            simctl("bootstatus", simulator, "-b")
        with concurrent.futures.ThreadPoolExecutor(len(piles)) as pool:
            jobs = [pool.submit(run, f"run-{number + 1}", chosen[number], pile) for number, pile in enumerate(piles)]
            results = {test: outcome for job in jobs for test, outcome in job.result().items()}
        failed = [test for test, outcome in results.items() if outcome[0] == "failed"]
        again = run("again", chosen[0], failed) if failed else {}
    finally:
        for simulator in set(chosen) - booted:
            subprocess.run(["xcrun", "simctl", "shutdown", simulator], capture_output=True)
    known = json.loads(TIMES.read_text()) if TIMES.exists() else {}
    TIMES.write_text(json.dumps(known | {test: outcome[1] for test, outcome in results.items() if outcome[0] == "passed"}, indent=1))
    broken = [test for test in failed if again[test][0] != "passed"]
    for test in failed:
        print(f"{'FAIL' if test in broken else 'passed on a second try'}  {test}  {results[test][2]}")
    skipped = sorted(test for test, outcome in results.items() if outcome[0] == "skipped")
    for test in skipped:
        print(f"skipped  {test}  {results[test][2]}")
    good = len(results) - len(broken) - len(skipped)
    print(f"{'FAIL' if broken else 'PASS'}: {good} of {len(results) - len(skipped)} app tests in {(time.time() - started) / 60:.1f} minutes")
    sys.exit(1 if broken else 0)


main()
