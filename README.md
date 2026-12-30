# NoteFold — Flagship iPadOS Note-Taking App (Swift 6)

This repository contains the complete **Notefold** v3.0 specification, design system tokens, vector icons, architecture diagrams, and the full **Swift 6 iPadOS project** inside [`Notefold/`](./Notefold/).

## Quick Start (Clone & Build)

```bash
git clone https://github.com/Sourovdas608/NoteFold.git
cd NoteFold/Notefold

# Run all 19 Swift 6 unit, crypto, security & engine tests
swift test

# Open in Xcode (iPadOS 18.0+, Swift 6 strict concurrency, zero third-party deps)
open Notefold.xcodeproj
```

If using the iPad Simulator for the first time, install the iOS simulator runtime in Xcode (`xcodebuild -downloadPlatform iOS`), select an iPad Simulator (e.g., iPad Pro 13-inch) or physical iPad, and press **Run (`⌘R`)**.

## Repository Layout

- [`Notefold/`](./Notefold/) — Full Swift 6 iPadOS project (9 local Swift packages, 14 UI screens, WidgetKit extension, App Intents, `Assets.xcassets`, CycloneDX SBOM, and tests). See [`Notefold/README.md`](./Notefold/README.md) for architecture details.
- [`MASTER_NOTE_TAKING_APP_INSTRUCTIONS_v3.md`](./MASTER_NOTE_TAKING_APP_INSTRUCTIONS_v3.md) — Complete v3.0 engineering & design specification.
- [`design_system/`](./design_system/) — `notefold_tokens_v3.json` WCAG AA token definitions and 13 custom `24×24 pt` SVG tool icons.
- [`diagrams/`](./diagrams/) — Architecture diagrams (ink pipeline, storage/WAL, hybrid RAG, sync conflicts).
- [`Images/`](./Images/) — Baseline and v3.0 design mockups.
