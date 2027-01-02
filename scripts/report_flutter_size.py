#!/usr/bin/env python3
"""Summarize Flutter's code-size-analysis JSON by Dart package/library."""

from __future__ import annotations

import json
import sys
from pathlib import Path
from typing import Any


def node_name(node: dict[str, Any]) -> str:
    return str(node.get("n", node.get("name", "")))


def node_size(node: dict[str, Any]) -> int:
    value = node.get("value", node.get("size", 0))
    return value if isinstance(value, int) else 0


def children(node: dict[str, Any]) -> list[dict[str, Any]]:
    raw = node.get("children", [])
    return [child for child in raw if isinstance(child, dict)] if isinstance(raw, list) else []


def find_aot_nodes(node: dict[str, Any]) -> list[dict[str, Any]]:
    found: list[dict[str, Any]] = []
    if "libapp.so" in node_name(node):
        found.append(node)
    for child in children(node):
        found.extend(find_aot_nodes(child))
    return found


def package_label(name: str) -> str | None:
    if name.startswith("dart:") or name.startswith("package:"):
        return name
    if name.startswith("package/"):
        segments = name.split("/")
        return f"package:{segments[1]}" if len(segments) > 1 else None
    return None


def collect_packages(root: dict[str, Any]) -> dict[str, int]:
    packages: dict[str, int] = {}

    def visit(node: dict[str, Any]) -> None:
        label = package_label(node_name(node))
        if label:
            # Keep the largest matching node when a format repeats a package
            # along nested library paths; parent values already include children.
            packages[label] = max(packages.get(label, 0), node_size(node))
            return
        for child in children(node):
            visit(child)

    visit(root)
    return packages


def main() -> int:
    if len(sys.argv) != 2:
        print("usage: report_flutter_size.py code-size-analysis.json", file=sys.stderr)
        return 2
    source = Path(sys.argv[1])
    try:
        document = json.loads(source.read_text(encoding="utf-8"))
        if not isinstance(document, dict):
            raise ValueError("analysis JSON root is not an object")
        aot_nodes = find_aot_nodes(document)
        if not aot_nodes:
            raise ValueError("could not find libapp.so (Dart AOT) subtree")
        packages = collect_packages(aot_nodes[0])
        if not packages:
            raise ValueError("no Dart package/library nodes were found")

        ordered = sorted(packages.items(), key=lambda item: item[1], reverse=True)
        print(f"Largest Dart packages/libraries in {source.name}")
        print(f"{'Package/library':60} {'Bytes':>14}")
        print("-" * 76)
        for name, size in ordered[:25]:
            print(f"{name:60.60} {size:14,d}")
        print(f"\nAll package/library nodes found: {len(ordered)}")
        print("Included package nodes: " + ", ".join(name for name, _ in ordered))
        return 0
    except Exception as error:
        print(f"ERROR: unable to summarize code-size analysis: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
