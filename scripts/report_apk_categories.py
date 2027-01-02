#!/usr/bin/env python3
"""Print compressed APK bytes by category without ever failing a build."""

from __future__ import annotations

import subprocess
import sys
from collections import defaultdict


def category_for(name: str) -> str:
    parts = name.split("/")
    if len(parts) >= 3 and parts[0] == "lib":
        return "lib/<abi>/"
    if name.startswith("classes") and name.endswith(".dex"):
        middle = name[len("classes") : -len(".dex")]
        return "classes*.dex" if middle.isdigit() or not middle else "other"
    if name.startswith("res/") or name == "resources.arsc":
        return "res/ + resources.arsc"
    if name.startswith("assets/"):
        return "assets/"
    if name.startswith("META-INF/"):
        return "META-INF/"
    return "other"


def parse_listing(listing: str) -> dict[str, int]:
    totals: dict[str, int] = defaultdict(int)
    for line in listing.splitlines():
        columns = line.split()
        # unzip -lv rows start with uncompressed bytes, method, compressed bytes.
        if len(columns) < 8 or not columns[0].isdigit() or not columns[2].isdigit():
            continue
        name = " ".join(columns[7:])
        totals[category_for(name)] += int(columns[2])
    return totals


def main() -> int:
    try:
        if len(sys.argv) == 2:
            listing = subprocess.run(
                ["unzip", "-lv", sys.argv[1]],
                check=True,
                capture_output=True,
                text=True,
            ).stdout
        elif len(sys.argv) == 1:
            listing = sys.stdin.read()
        else:
            raise ValueError("usage: report_apk_categories.py [apk-path] < unzip-listing")

        totals = parse_listing(listing)
        print("Compressed APK bytes by category")
        print(f"{'Category':30} {'Bytes':>14}")
        print("-" * 46)
        for category in (
            "lib/<abi>/",
            "classes*.dex",
            "res/ + resources.arsc",
            "assets/",
            "META-INF/",
            "other",
        ):
            print(f"{category:30} {totals.get(category, 0):14,d}")
    except Exception as error:  # A report must never be the build gate.
        print(f"WARNING: APK category report unavailable: {error}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
