#!/usr/bin/env python3
"""Programmatically verify WCAG 2.1 contrast ratios for all Notefold v3.0 tokens
and emit a CycloneDX 1.5 SBOM JSON for supply-chain auditing (ST-24).
"""

from __future__ import annotations

import datetime
import json
import sys
import uuid
from pathlib import Path

ROOT = Path("/Users/sourov/Desktop/NoteFold")
TOKENS = ROOT / "design_system" / "notefold_tokens_v3.json"
SBOM_OUT = ROOT / "Notefold" / "sbom.cdx.json"


def rel_luminance(hex_color: str) -> float:
    h = hex_color.lstrip("#")
    def ch(i: int) -> float:
        s = int(h[i : i + 2], 16) / 255.0
        return s / 12.92 if s <= 0.03928 else ((s + 0.055) / 1.055) ** 2.4
    return 0.2126 * ch(0) + 0.7152 * ch(2) + 0.0722 * ch(4)


def contrast(fg: str, bg: str) -> float:
    l1, l2 = rel_luminance(fg), rel_luminance(bg)
    hi, lo = max(l1, l2), min(l1, l2)
    return (hi + 0.05) / (lo + 0.05)


def verify_wcag() -> bool:
    t = json.loads(TOKENS.read_text(encoding="utf-8"))["color"]
    checks: list[tuple[str, str, str, float]] = [
        # Normal text >= 4.5:1
        ("brandIndigo light on canvas", t["brand"]["indigo"]["light"]["$value"], t["surface"]["canvas"]["light"]["$value"], 4.5),
        ("brandIndigo light on paper", t["brand"]["indigo"]["light"]["$value"], t["surface"]["paperDefault"]["light"]["$value"], 4.5),
        ("brandIndigo dark on canvas", t["brand"]["indigo"]["dark"]["$value"], t["surface"]["canvas"]["dark"]["$value"], 4.5),
        ("brandIndigo dark on elevated", t["brand"]["indigo"]["dark"]["$value"], t["surface"]["elevated"]["dark"]["$value"], 4.5),
        ("white on royalAzure light CTA", "#FFFFFF", t["brand"]["royalAzure"]["light"]["$value"], 4.5),
        ("white on royalAzureFillDark CTA", "#FFFFFF", t["brand"]["royalAzureFillDark"]["dark"]["$value"], 4.5),
        ("royalAzure dark on canvas", t["brand"]["royalAzure"]["dark"]["$value"], t["surface"]["canvas"]["dark"]["$value"], 4.5),
        ("accentCyanText light on elevated", t["accent"]["cyanText"]["light"]["$value"], t["surface"]["elevated"]["light"]["$value"], 4.5),
        ("accentCyanText dark on canvas", t["accent"]["cyanText"]["dark"]["$value"], t["surface"]["canvas"]["dark"]["$value"], 4.5),
        ("accentVioletText light on elevated", t["accent"]["violetText"]["light"]["$value"], t["surface"]["elevated"]["light"]["$value"], 4.5),
        ("accentVioletText dark on canvas", t["accent"]["violetText"]["dark"]["$value"], t["surface"]["canvas"]["dark"]["$value"], 4.5),
        ("textPrimary light on paper", t["text"]["primary"]["light"]["$value"], t["surface"]["paperDefault"]["light"]["$value"], 4.5),
        ("textPrimary dark on paper", t["text"]["primary"]["dark"]["$value"], t["surface"]["paperDefault"]["dark"]["$value"], 4.5),
        ("textSecondary light on canvas", t["text"]["secondary"]["light"]["$value"], t["surface"]["canvas"]["light"]["$value"], 4.5),
        ("textSecondary light on paper", t["text"]["secondary"]["light"]["$value"], t["surface"]["paperDefault"]["light"]["$value"], 4.5),
        ("textSecondary dark on elevated", t["text"]["secondary"]["dark"]["$value"], t["surface"]["elevated"]["dark"]["$value"], 4.5),
        ("statusSuccess light on paper", t["status"]["success"]["light"]["$value"], t["surface"]["paperDefault"]["light"]["$value"], 4.5),
        ("statusSuccess dark on canvas", t["status"]["success"]["dark"]["$value"], t["surface"]["canvas"]["dark"]["$value"], 4.5),
        ("statusWarning light on paper", t["status"]["warning"]["light"]["$value"], t["surface"]["paperDefault"]["light"]["$value"], 4.5),
        ("statusWarning dark on canvas", t["status"]["warning"]["dark"]["$value"], t["surface"]["canvas"]["dark"]["$value"], 4.5),
        ("statusDanger light on paper", t["status"]["danger"]["light"]["$value"], t["surface"]["paperDefault"]["light"]["$value"], 4.5),
        ("statusDangerOnCallout light on callout", "#B91C1C", t["surface"]["callout"]["light"]["$value"], 4.5),
        ("statusDanger dark on elevated", t["status"]["danger"]["dark"]["$value"], t["surface"]["elevated"]["dark"]["$value"], 4.5),
        # Interactive borders >= 3.0:1 (WCAG 1.4.11)
        ("borderInteractive light on elevated", t["border"]["interactive"]["light"]["$value"], t["surface"]["elevated"]["light"]["$value"], 3.0),
        ("borderInteractive light on canvas", t["border"]["interactive"]["light"]["$value"], t["surface"]["canvas"]["light"]["$value"], 3.0),
        ("borderInteractive dark on elevated", t["border"]["interactive"]["dark"]["$value"], t["surface"]["elevated"]["dark"]["$value"], 3.0),
        ("borderInteractive dark on paper", t["border"]["interactive"]["dark"]["$value"], t["surface"]["paperDefault"]["dark"]["$value"], 3.0),
    ]
    for name, vals in t["folder"].items():
        checks.append((f"folder {name} light", vals["lightText"], vals["lightFill"], 4.5))
        checks.append((f"folder {name} dark", vals["darkText"], vals["darkFill"], 4.5))

    ok = True
    for label, fg, bg, minimum in checks:
        ratio = contrast(fg, bg)
        passed = ratio >= minimum
        status = "PASS" if passed else "FAIL"
        if not passed:
            ok = False
        print(f"[{status}] {label:42s} {fg} on {bg} = {ratio:5.2f}:1 (min {minimum:.1f}:1)")
    return ok


def emit_sbom() -> None:
    modules = [
        ("NotefoldCore", "1.0.0", "Internal Swift 6 package — shared domain models"),
        ("SecurityKit", "1.0.0", "Internal Swift 6 package — CryptoKit/Argon2id/Keychain/SSRF/EXIF"),
        ("InkEngine", "1.0.0", "Internal Swift 6 package — PencilKit + Metal 3 + 1-Euro + Catmull-Rom"),
        ("DocumentStore", "1.0.0", "Internal Swift 6 package — .notepkg + WAL + SQLite3 FTS5/Vector"),
        ("PDFEngine", "1.0.0", "Internal Swift 6 package — PDFKit + Vision OCR + page-space overlays"),
        ("TypedDocEngine", "1.0.0", "Internal Swift 6 package — blocks, Markdown, LaTeX, unit calc"),
        ("StudyTools", "1.0.0", "Internal Swift 6 package — FSRS/SM-2, Tape, Quiz, Audio, Timekeeper"),
        ("AIAgentCore", "1.0.0", "Internal Swift 6 package — LLMProvider, RAG, vault fence, tool guard"),
        ("SyncEngine", "1.0.0", "Internal Swift 6 package — HLC, CRDT, CloudKit, SSRF clipper"),
        ("NotefoldDesignSystem", "1.0.0", "Internal Swift 6 package — v3.0 WCAG AA tokens & 13 vector icons"),
    ]
    sbom = {
        "bomFormat": "CycloneDX",
        "specVersion": "1.5",
        "serialNumber": f"urn:uuid:{uuid.uuid4()}",
        "version": 1,
        "metadata": {
            "timestamp": datetime.datetime.now(datetime.timezone.utc).isoformat(),
            "component": {
                "type": "application",
                "name": "Notefold",
                "version": "1.0.0",
                "description": "Local-first iPadOS note-taking app built with zero third-party runtime dependencies.",
            },
        },
        "components": [
            {
                "type": "library",
                "name": name,
                "version": ver,
                "description": desc,
                "licenses": [{"license": {"name": "Proprietary"}}],
            }
            for name, ver, desc in modules
        ],
        "vulnerabilities": [],
        "properties": [
            {"name": "notefold:thirdPartyDependencies", "value": "0"},
            {"name": "notefold:platformFrameworks", "value": "SwiftUI,UIKit,PencilKit,Metal,PDFKit,Vision,AVFoundation,Speech,CryptoKit,Security,LocalAuthentication,CloudKit,StoreKit,WidgetKit,AppIntents,SQLite3,ImageIO,CoreText"},
        ],
    }
    SBOM_OUT.write_text(json.dumps(sbom, indent=2) + "\n", encoding="utf-8")
    print(f"Emitted CycloneDX 1.5 SBOM -> {SBOM_OUT}")


if __name__ == "__main__":
    passed = verify_wcag()
    emit_sbom()
    sys.exit(0 if passed else 1)
