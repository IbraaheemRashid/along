#!/usr/bin/env python3
"""Fails if user-visible Swift copy says "Daybook" or "journal".

The product is called Along. Internal names (JournalStore, DaybookStationery,
journal.preview identifiers, file names) are fine: they never reach the screen.

A string literal counts as copy when, after removing interpolations, it contains
whitespace or is a single capitalised word. Identifiers and keys such as
"journal.toast", "--test-journal" or "journalBase64" have no spaces and are
skipped. Comments are ignored.
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
SOURCES = [ROOT / "apps/ios/Along", ROOT / "apps/ios/AlongWidget"]
WORD = re.compile(r"journal|daybook", re.IGNORECASE)

# (file name, exact literal) pairs that are allowed to stay.
ALLOW: set[tuple[str, str]] = set()


def strip_comments(line: str) -> str:
    out, in_string, i = [], False, 0
    while i < len(line):
        ch = line[i]
        if ch == "\\" and in_string:
            out.append(line[i:i + 2]); i += 2; continue
        if ch == '"':
            in_string = not in_string
        if not in_string and line.startswith("//", i):
            break
        out.append(ch); i += 1
    return "".join(out)


def literals(line: str):
    """Yield the text of each "..." literal with \\( ... ) interpolations removed."""
    i = 0
    while i < len(line):
        if line[i] != '"':
            i += 1; continue
        i += 1
        text, depth = [], 0
        while i < len(line):
            ch = line[i]
            if depth == 0 and ch == "\\" and line[i + 1:i + 2] == "(":
                depth = 1; i += 2; continue
            if depth:
                if ch == "(":
                    depth += 1
                elif ch == ")":
                    depth -= 1
                elif ch == '"':
                    # Nested literal inside an interpolation, e.g. "\(n == 1 ? "day" : "days")".
                    j = line.index('"', i + 1) if '"' in line[i + 1:] else len(line)
                    text.append(" " + line[i + 1:j] + " ")
                    i = j
                i += 1; continue
            if ch == "\\":
                text.append(line[i:i + 2]); i += 2; continue
            if ch == '"':
                break
            text.append(ch); i += 1
        i += 1
        yield "".join(text)


def is_copy(text: str) -> bool:
    if any(c.isspace() for c in text):
        return True
    return text[:1].isupper() and text[1:].islower() and text.isalpha()


def main() -> int:
    problems = []
    for folder in SOURCES:
        for path in sorted(folder.glob("*.swift")):
            in_block = False
            for number, raw in enumerate(path.read_text().splitlines(), 1):
                line = raw
                if in_block:
                    if "*/" not in line:
                        continue
                    line = line.split("*/", 1)[1]; in_block = False
                if "/*" in line and '"' not in line.split("/*", 1)[0]:
                    in_block = "*/" not in line.split("/*", 1)[1]
                    line = line.split("/*", 1)[0]
                line = strip_comments(line)
                for text in literals(line):
                    if WORD.search(text) and is_copy(text) and (path.name, text) not in ALLOW:
                        problems.append(f"{path.relative_to(ROOT)}:{number}: {text!r}")
    if problems:
        print("User-visible copy must say Along, not Daybook or journal:")
        print("\n".join(problems))
        return 1
    print("Copy check passed: no user-visible Daybook or journal")
    return 0


if __name__ == "__main__":
    sys.exit(main())
