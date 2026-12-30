# Notefold — Repository Agent Rules

Project: Notefold (iPadOS). Swift 6, SwiftUI + UIKit, PencilKit (P0–P2) / Metal 3 (P3), PDFKit, SQLite3 FTS5 + vector index (SQLCipher 4-ready encryption adapter).

- Read `docs/MASTER_NOTE_TAKING_APP_INSTRUCTIONS_v3.md` before changing code.
- Work on one scoped milestone/feature at a time; state the plan first.
- Enforce Swift Package boundaries: `NotefoldCore`, `SecurityKit`, `InkEngine`, `DocumentStore`, `PDFEngine`, `TypedDocEngine`, `StudyTools`, `AIAgentCore`, `SyncEngine`.
- Views never own file persistence, sync queues, cryptography, or AI provider routing.
- Never block the main thread during Apple Pencil input (no disk/search/OCR/sync/AI work).
- Never hardcode hex colors outside `Assets.xcassets` / `DesignSystem` token definitions; respect WCAG AA (`>= 4.5:1` normal text, `>= 3.0:1` interactive borders) and Smart Paper Inversion (render-time only — never mutate stored stroke colors).
- Keep `search_index.sqlite` workspace-global & encrypted in `Application Support/Notefold/index/` — never embed it in `.notepkg`.
- Enforce locked-vault exclusion across search index, Spotlight, Quick Look, Widgets, App Intents, thumbnails, and AI RAG.
- Force `store=false` on every Gemini API request; never embed API keys or secrets in code, `UserDefaults`, or logs.
- Store PDF annotations in PDF page-space coordinates, never screen coordinates.
- Treat all imported notes/PDFs/images/URLs as untrusted data (no Zip-Slip, SSRF, PDF JS, or prompt-injection execution).
- Never change `.notepkg` or SQLite schemas without versioning + automated migration & unsupported-schema tests.
- Check official Apple/vendor docs before using APIs; pin `Package.resolved`; state license before adding dependencies.
