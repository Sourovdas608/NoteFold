# Notefold — Flagship iPadOS Note-Taking App (Swift 6)


Built directly from [`docs/MASTER_NOTE_TAKING_APP_INSTRUCTIONS_v3.md`](./docs/MASTER_NOTE_TAKING_APP_INSTRUCTIONS_v3.md) and [`docs/design_system/notefold_tokens_v3.json`](./docs/design_system/notefold_tokens_v3.json).

Zero third-party runtime dependencies — built entirely on Apple first-party frameworks (`SwiftUI`, `UIKit`, `PencilKit`, `Metal`, `PDFKit`, `Vision`, `AVFoundation`, `Speech`, `CryptoKit`, `Security`, `LocalAuthentication`, `CloudKit`, `StoreKit`, `WidgetKit`, `AppIntents`, `SQLite3`, `ImageIO`, `CoreText`).

## Quick Start (Clone & Build)

```bash
git clone https://github.com/Sourovdas608/NoteFold.git
cd NoteFold

# Run all 19 Swift 6 unit, crypto, security & engine tests
swift test

# Open in Xcode (iPadOS 18.0+, Swift 6 strict concurrency)
open Notefold.xcodeproj
```

If running on the iPad Simulator for the first time, install the iOS Simulator runtime (`xcodebuild -downloadPlatform iOS`), select an iPad Simulator (e.g., **iPad Pro 13-inch**) or a connected iPad, and press **Run (`⌘R`)**.

## Repository Structure

```text
NoteFold/
├── Notefold.xcodeproj/          # Main iPadOS 18+ app + NotefoldWidgets extension (Swift 6 strict concurrency)
├── Package.swift                # Umbrella local Swift package manifest for all 9 modular libraries + tests
├── App/NotefoldApp.swift        # @main app entry, multi-scene Stage Manager, keyboard shortcuts
├── DesignSystem/                # v3.0 WCAG AA tokens, 13 custom SVG icons, Smart Paper Inversion, 12 templates
├── Packages/
│   ├── NotefoldCore/            # Stable-UUID entities, WCAG contrast math, HLC clock, schema versioning
│   ├── SecurityKit/             # Pure-Swift RFC 9106 Argon2id, AES-256-GCM DEK/KEK + AAD, 24-word recovery key,
│   │                            # Keychain (.biometryCurrentSet), SSRF allowlist, Zip-Slip, HTML sanitizer, PII scrubber, EXIF strip
│   ├── InkEngine/               # InkEngineProtocol, PencilKit (P0–P2), Metal 3 (P3) + InkShaders.metal,
│   │                            # 1-Euro Filter, Centripetal Catmull-Rom, QuadTree, smart shapes, binary NFST codec
│   ├── DocumentStore/           # Portable .notepkg bundles (no search DB inside!), WAL recovery journal,
│   │                            # workspace-global SQLite3 FTS5 + vector search_index.sqlite w/ vault fence, history deltas
│   ├── PDFEngine/               # Exact PDF page-space mapper (0/90/180/270°), sample PDF generator, Vision OCR
│   ├── TypedDocEngine/          # Block editor, slash commands, Markdown codec, deterministic unit-aware calc, Bangla/RTL helpers
│   ├── StudyTools/              # SM-2/FSRS scheduler, Quiz arithmetic verifier, Timekeeper, AVFoundation audio sync
│   ├── AIAgentCore/             # LLMProvider, Gemini store=false enforcement, Local Model Manager (SHA-256),
│   │                            # hybrid RAG + untrusted-data framing + Citation Validator, allowlist, 100-case eval suite
│   └── SyncEngine/              # Element-level HLC CRDT merge, tombstones, conflict brancher, SSRF Web Article Clipper
├── Features/                    # All 14 screens (Onboarding, Library Light/Dark, Notebook, Whiteboard, PDF+Audio,
│                                # Typed Docs, Search/OCR Review, Study Hub, AI Agent + Consent, Vault + Conflict Diff,
│                                # Settings + Local Model Manager, Version History + Export Sheet)
├── Extensions/
│   ├── AppIntents/              # Vault-fenced Shortcuts (Create QuickNote, Search, Focus Timer, Review Cards)
│   └── NotefoldWidgets/         # Vault-fenced WidgetKit extension
├── Resources/                   # Assets.xcassets (31 WCAG AA colorsets, 13 vector SVGs, Light/Dark/Tinted 1024px AppIcons),
│                                # Info.plist, PrivacyInfo.xcprivacy, Notefold.entitlements
├── Tests/PackageTests/          # 19 Swift Testing suites covering crypto, WCAG, ink, WAL, vault fence, PDF, calc, AI, CRDT
├── sbom.cdx.json                # CycloneDX 1.5 SBOM (0 third-party dependencies)
├── scripts/                     # generate_assets.py, generate_xcodeproj.py, verify_wcag_and_sbom.py
└── docs/                        # Reference specs, mockups, design tokens, and architecture diagrams
    ├── MASTER_NOTE_TAKING_APP_INSTRUCTIONS_v3.md
    ├── MASTER_NOTE_TAKING_APP_INSTRUCTIONS.md
    ├── CHANGELOG_v2_to_v3.md
    ├── DELIVERABLES_AND_VERIFICATION_REPORT_v3.md
    ├── design_system/           # notefold_tokens_v3.json & 13 custom 24x24pt SVGs
    ├── diagrams/                # Ink pipeline, WAL storage, Hybrid RAG, Sync conflict diagrams
    ├── Images/                  # Baseline & v3.0 UI mockups
    └── exports/
```

## Tooling Scripts

```bash
# Verify WCAG AA contrast ratios & regenerate CycloneDX SBOM
python3 scripts/verify_wcag_and_sbom.py

# Regenerate Assets.xcassets (colorsets, 13 vector SVGs, 1024x1024 Light/Dark/Tinted AppIcons)
python3 scripts/generate_assets.py

# Regenerate Notefold.xcodeproj
python3 scripts/generate_xcodeproj.py
```

## Honest Notes & Production Hooks

- **SQLCipher 4 / `sqlite-vec`:** `SearchIndexDatabase` implements a workspace-global SQLite3 WAL + FTS5 + Float32 cosine similarity index protected by `NSFileProtectionComplete` and a hard-enforced locked-vault fence, behind a `DatabaseEncryptionProvider` hook ready for linking `SQLCipher 4` C binaries.
- **Cloud AI Proxying:** No provider API keys are embedded in the binary. `GeminiProviderAdapter` enforces `store=false` unconditionally at the transport layer. Connect your authenticated App Attest backend proxy (or user BYOK Keychain key) in `AIAgentCore` for live streaming.
- **Physical Hardware Validation:** Apple Pencil pressure, Hover, Barrel Roll, ProMotion 120Hz touch-to-photon latency (`< 9 ms`), palm rejection, and Bangla (`bn-BD`) HTR/OCR accuracy must be validated on physical iPad hardware per §8.3.
