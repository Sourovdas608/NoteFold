# CHANGELOG — Notefold Master Specification (`v2.0` → `v3.0`)

- **Baseline (Unmodified):** `MASTER_NOTE_TAKING_APP_INSTRUCTIONS.md` (v2.0, `SHA-256: F59450793C220AEC87BA86B26C987FF1A2D77F22B90F386CAC8D2A63EA06C742`)
- **New Edition:** `MASTER_NOTE_TAKING_APP_INSTRUCTIONS_v3.md` (v3.0, December 30, 2026)
- **Token Artifact Referenced:** `design_system/notefold_tokens_v3.json`
- **Figma Reference:** [`Notefold Design System`](https://www.figma.com/design/QgOrtL8gEye4innGnGgRdf)
- **Mobbin Benchmark Status:** Live Mobbin MCP access required a paid plan during authoring and was skipped honestly without substituting screenshots.

---

## 1. Summary of Changes by Section

| Section (v2.0 → v3.0) | Category | Key Changes |
| :--- | :--- | :--- |
| **Header & ToC** | Metadata / Structure | Added v3.0 metadata, Figma & token JSON references, Mobbin honesty note, Appendix A (`§12`) for Kling Image 4.0 prompts, and updated anchor links. |
| **`§1` Vision & Reconciliation** | Consistency / APIs | Added core differentiation summary; aligned Metal 3 ink engine strictly to **Phase 3**; updated iPadOS SDK availability (`iPadOS 26.0+` vs `27.0+` `#available` gates + Bangla `bn` caveat); separated workspace-global `search_index.sqlite` from `.notepkg`; documented E2EE DEK/KEK + Argon2id upgrade and unified navigation contract. |
| **`§2` Feature Matrix** | Restored + Expansion | Restored **Lasso `Cut`**, **PDF `Stamps`**, **mixed-note separation rule**, **Quiz deterministic calculation check**, **OCR confidence / guessed-text warnings**, **`Archived`** + unified Smart Collections, **10k/50k whiteboard object budgets**, and **vector category icons** (replacing `"nested emoji folders"`). Added **Migration & Import Ecosystem** (competitor caveats, DOCX/PPTX/EPUB/Markdown, SSRF-safe web clipper), **iPadOS System Integration** (WidgetKit, Control Center/Lock Screen, App Intents/Siri Shortcuts, Focus Filters), **Per-Page Version History**, and **`§2.6` Monetization & Entitlements** (StoreKit 2 offline JWS + AI credits vs. BYOK quota separation). |
| **`§3` Brand & Design System** | WCAG AA + Global Scripts | Remediated all failing v2.0 color tokens; split decorative cyan/violet/border tokens from text-safe/interactive tokens; added **exact Light/Dark hex & contrast pairs for all 6 Folder Cards** (dark `#1C1917` text on Amber & Coral); added **call-out surface danger safeguard** (`#B91C1C` on `#EEF2FF`); added **Global Script Typography** (RTL Arabic/Hebrew, Bangla conjunct shaping via TextKit 2/CoreText, vertical CJK). |
| **`§4` UI/UX & Screens** | Restored + Navigation | Added **First-Run Onboarding Flow** (no forced account, contextual permissions, AI off default), **unified Library sidebar & Smart Collections**, **`"Saved"` indicator rule**, **Settings 8 sub-sections** (`§4.7`, incl. **Dynamic 120Hz/60Hz Battery Saver**), **Crash-Recovery Banner**, Screens `09`–`14` specs, AI rating/bad-citation/cost controls. Re-shifted ergonomics to `§4.8` and **restored explicit `WCAG >= 4.5:1` / `>= 3.0:1` gate in `§4.9`** (was `§4.8` in v2.0). |
| **`§5` Architecture & Ink Engine** | Contradiction Fix + Diagrams | Consistently placed Metal 3 custom engine in **Phase 3**; moved `search_index.sqlite` out of `.notepkg` to `Application Support/Notefold/index/` (SQLCipher 4 + WAL + FTS5 + `sqlite-vec` + `NSFileProtectionComplete`); added `history/<rev>.delta`, `tmp_decrypted/`, `models/`, HLC clock-skew rule; added **Mermaid diagrams `D1` (ink pipeline), `D2` (storage/WAL), `D4` (3-way sync conflict)**; tightened `§5.5` SLAs. |
| **`§6` AI Gateway & RAG** | Dec 2026 APIs + Eval Gates | Added verified Dec 30, 2026 Gemini deprecations & active model pricing (incl. **Jan 1, 2027 doubling of `gemini-3.8-flash`**), mandatory **`store=false`** & minimum SDK versions, Anthropic 2026 Covered Models 30d retention override caveat, OpenAI 2026 PSP & ZDR stateful exclusions, full vendor checklist, shared-doc AI scope rule, deterministic quiz check, **Mermaid diagram `D3` (hybrid RAG + vault fence)**, numeric AI eval pass gates (`>= 92%` citation acc, `<= 2%` hallucinated page #, `100%` vault exclusion), and **`§6.7` Local AI Model Manager**. |
| **`§7` Security & Privacy** | Phase 2 Deep Audit | Added **Argon2id** KDF (`64 MiB, t=3, p=1`, scrypt fallback), **DEK/KEK AES-256-GCM + AAD**, **Secure Enclave wrapping**, atomic key rotation, **24-word recovery key UX**; **SQLCipher 4** encryption + strict OS/RAG fence; **`.biometryCurrentSet`**, Undo/`UIPasteboard` clear, drag-drop/AirDrop isolation, `UIScreen.isCaptured` veil & screenshot detection, `NSURLIsExcludedFromBackupKey`, **EXIF/GPS/XMP stripping**; **15m JWT + rotating refresh w/ reuse detection**, nonce/timestamp replay + IDOR checks, signed short-lived URLs, **SSRF egress allowlist**, `Package.resolved` pinning + **CycloneDX SBOM + CVE CI gate**, PII-redacted diagnostics, per-SDK review, App Review Guidelines check; Phase 5 optional Auth0/OIDC/SAML note; **OWASP MASVS v2.0 / Mobile Top 10 (2024) mapping table**. |
| **`§8` Testing & Release Gates** | Tightened Gates + `ST-17`–`ST-24` | Added sync edge cases (`ST-07`), corrupt/unsupported-schema test (`ST-14`), onboarding comprehension UX test (`§8.1`), split PDF cold-open (`300 MB < 1.5 s` / `500 MB < 2.5 s`), `< 250 ms` warm / `< 500 ms` cold search, `ST-05` `0` committed / max `1` in-flight stroke, `p95 < 1.5 s` TTFT, numeric AI eval gates, **expanded `ST-17`–`ST-24`**, and added **`ST-09`, `ST-13`, conditional `ST-15`** to `§8.4` release gate. |
| **`§9` Roadmap & Platforms** | Alignment + Expansion | Aligned Metal 3 cleanly to **Phase 3**; mapped restored v3.0 features & new security gates into Phases 1–5; added **Companion Platform Roadmap** (iPhone QuickCapture/reader, macOS app, read-only web share viewer). |
| **`§10` Prompts & Decisions** | Alignment | Updated kickoff prompt & compact repo rules to reflect v3.0 tokens, Phase 3 Metal 3, global SQLCipher `search_index.sqlite`, `store=false`, vault exclusion, and `ST-01`–`ST-24`. |
| **`§11` References & Figure Index** | Honesty + Traceability | Added OWASP MASVS v2.0, Mobile Top 10 (2024), SQLCipher 4, CycloneDX, App Review Guidelines links; updated coverage audit; added full **Figure Index (`01`–`14` + `D1`–`D4`)** distinguishing existing v2 JPEGs from planned v3 assets and inline Mermaid sources. |
| **`§12` Appendix A** | Future Visual Upgrades | Documented exact Kling Image 4.0 prompts, aspect ratios, resolution, and WCAG hex requirements for upgrading `01`–`08` and generating `09`–`14` into `Images/v3/`. |

---

## 2. WCAG AA Before / After Audit Table

*All ratios computed programmatically using WCAG 2.1 relative luminance.*

| Token | v2.0 Hex & Worst Failing Ratio | v3.0 Hex & Verified Ratios | Result |
| :--- | :--- | :--- | :---: |
| `brandIndigo` (Dark) | `#6366F1` — `4.00:1` (`#0F172A`), `3.27:1` (`#1E293B`) | `#818CF8` — **`5.98:1`** (`#0F172A`), **`4.90:1`** (`#1E293B`), **`5.72:1`** (`#181C24`) | PASS AA |
| `brandIndigo` (Light) | `#1D1B4B` — `15.31:1` (`#F8FAFC`) | `#1D1B4B` — **`15.31:1`** (`#F8FAFC`), **`16.02:1`** (`#FFFFFF`) | PASS AAA |
| `brandRoyalAzure` (Light CTA fill) | `#3B82F6` — `3.68:1` w/ `#FFFFFF` | `#2563EB` — **`5.17:1`** w/ `#FFFFFF`, **`4.94:1`** (`#F8FAFC`), **`4.62:1`** (`#EEF2FF`) | PASS AA |
| `brandRoyalAzure` (Dark text/accent) | `#60A5FA` — unverified | `#60A5FA` — **`7.02:1`** (`#0F172A`), **`5.75:1`** (`#1E293B`) *(note below)* | PASS AA |
| `brandRoyalAzureFillDark` (Dark CTA fill) | *(none)* | `#4B5BD4` — **`5.61:1`** w/ `#FFFFFF`, `3.18:1` edge on `#0F172A` *(add border on `#1E293B` `2.61:1`)* | PASS AA |
| `accentCyan` (Light text/icon) | `#06B6D4` — `2.43:1` (`#FFFFFF`) | Split: `accentCyanText` **`#0E7490`** (`5.36:1` `#FFFFFF`, `5.12:1` `#F8FAFC`, `4.79:1` `#EEF2FF`); `#06B6D4` decorative only | PASS AA |
| `accentCyan` (Dark) | `#22D3EE` — unverified | `#22D3EE` — **`9.88:1`** (`#0F172A`), **`8.09:1`** (`#1E293B`) | PASS AAA |
| `accentViolet` (Light text/icon) | `#8B5CF6` — `4.23:1` (`#FFFFFF`) | Split: `accentVioletText` **`#6D28D9`** (`7.10:1` `#FFFFFF`, `6.79:1` `#F8FAFC`, `6.35:1` `#EEF2FF`); `#8B5CF6` decorative only *(note below)* | PASS AA |
| `accentViolet` (Dark) | `#A78BFA` — unverified | `#A78BFA` — **`6.56:1`** (`#0F172A`), **`5.38:1`** (`#1E293B`) | PASS AA |
| `textSecondary` (Light) | `#64748B` — `4.45:1` (`#FAF7F0`), `4.26:1` (`#EEF2FF`) | `#475569` — **`7.24:1`** (`#F8FAFC`), **`7.08:1`** (`#FAF7F0`), **`6.78:1`** (`#EEF2FF`) | PASS AA |
| `textSecondary` (Dark) | `#94A3B8` — `5.71:1` (`#1E293B`) | `#CBD5E1` — **`12.02:1`** (`#0F172A`), **`9.85:1`** (`#1E293B`), **`11.50:1`** (`#181C24`) | PASS AAA |
| `statusSuccess` (Light) | `#27845A` — `4.43:1` (`#F8FAFC`), `4.33:1` (`#FAF7F0`) | `#1E6B47` — **`6.18:1`** (`#F8FAFC`), **`6.04:1`** (`#FAF7F0`), **`5.78:1`** (`#EEF2FF`) | PASS AA |
| `statusWarning` (Light) | `#B7791F` — `3.48:1` (`#F8FAFC`), `3.40:1` (`#FAF7F0`), `3.64:1` (`#FFFFFF`) | `#92400E` — **`6.78:1`** (`#F8FAFC`), **`6.63:1`** (`#FAF7F0`), **`7.09:1`** (`#FFFFFF`) | PASS AA |
| `statusDanger` (Light) | `#DC2626` — unverified on `#EEF2FF` (`4.32:1`) | `#DC2626` (`4.83:1` `#FFFFFF`, `4.62:1` `#F8FAFC`, `4.51:1` `#FAF7F0`); **use `#B91C1C` (`5.79:1`) on `#EEF2FF` callouts** | PASS AA |
| `borderSubtle` / `borderInteractive` | Single `#E2E8F0` / `#334155` (`1.23:1` / `1.41:1`) | Split: `borderSubtle` decorative only; **`borderInteractive` `#64748B`** (**`3.07:1`–`4.76:1`** across all 7 surfaces) | PASS 1.4.11 |
| **Folder Cards (Amber & Coral)** | White text undefined (`1.93:1` / `2.85:1` fail) | **Indigo** `#3E45A0`/`#3C41A2` white (`8.19`/`8.50`); **Teal** `#0E7490`/`#155E75` white (`5.36`/`7.27`); **Amber** `#F1AE39`/`#EFA82F` **`#1C1917`** (`9.04`/`8.59`); **Coral** `#EE7565`/`#EC6053` **`#1C1917`** (`6.14`/`5.30`); **Violet** `#6D28D9`/`#5B21B6` white (`7.10`/`8.98`); **Slate** `#334155`/`#475569` white (`10.35`/`7.58`) | PASS AA |

> **Audit Discrepancy Note (vs. `notefold_tokens_v3.json` comments):** Two description comments in `design_system/notefold_tokens_v3.json` differ slightly from exact WCAG 2.1 luminance computation: `brandRoyalAzure.dark` (`#60A5FA` on `#0F172A`) computes to **`7.02:1`** (comment says `6.79:1`), and `accentVioletText.light` (`#6D28D9` on `#FFFFFF`) computes to **`7.10:1`** (comment says `7.01:1`). Hex values are unchanged; update the JSON comments whenever tokens are next regenerated.

---

## 3. Verified Dec 30, 2026 API & Platform Updates

- **Google Gemini Deprecations (Live Dec 1, 2026):** `gemini-2.5-pro` → auto-routes to `gemini-3.8-flash`; `gemini-2.5-flash` → auto-routes to `gemini-3.5-flash-lite`.
- **Active Gemini Models (`1,048,576` in / `65,536` sync out):**
  - `gemini-4-hydrogen` (GA Nov 2026): `$1.50 / $7.50`, `$0.075` implicit cache only, `thinking: low/medium/high/xhigh`.
  - `gemini-3.8-flash` (GA Sept 2026): `$0.75 / $3.75` through **Dec 31, 2026** → **doubles to `$1.50 / $7.50` Jan 1, 2027** (`$0.075→$0.15` cached; `$0.50→$1.00`/1M/hr storage; explicit+implicit cache).
  - `gemini-3.5-flash-lite` (GA July 2026): `$0.30 / $2.50` Standard Paid (`$0.03` cached; `$1.00`/1M/hr storage); Batch/Flex `$0.15 / $1.25`.
- **Gemini `store=false` Requirement:** Mandatory per request on Interactions API (new projects Oct 26, 2026+ default to `store=true`, 55d Paid / 1d Free). SDK floors: `google-genai >= 2.33.0` (Py), `@google/genai >= 2.31.0` (JS), `google-genai >= 1.79.0` (Java), `google.golang.org/genai >= 1.76.0` (Go); incompatible w/ `background=true` and `previous_interaction_id`. Paid Tier does not train; Free Tier may train/review outside EEA/UK/CH.
- **Anthropic Claude API:** Never trains by default on commercial API; 30d safety retention; ZDR requires amendment; 2026 Covered Models enforce mandatory 30d retention that can override legacy ZDR.
- **OpenAI API:** Never trains by default; 30d abuse monitoring; ZDR excludes stateful endpoints (Assistants, Files, Vector Stores, Batches); 2026 Private Safety Processing (PSP) applies to frontier models.
- **Apple SDK Availability Gates:** `SpeechAnalyzer` / `SpeechTranscriber` & `FoundationModels` / `SystemLanguageModel` = **`iPadOS 26.0+`**; `PKStrokeRecognizer` & `LanguageModel` protocol = **`iPadOS 27.0+`**. Bangla (`bn`) HTR and conjunct shaping flagged for empirical Xcode 26/27 & hardware testing.

---

## 4. Security Additions (`v2.0` → `v3.0`)

- **Crypto:** Argon2id KDF (`16 B` salt, `m=64 MiB, t=3, p=1`, scrypt fallback), DEK/KEK AES-256-GCM + AAD binding, Secure Enclave P-256 wrap, atomic key rotation, 24-word BIP-39-style/base32 recovery-key confirmation UX.
- **Local Index:** SQLCipher 4 (`AES-256-CBC + HMAC-SHA512`, 256k PBKDF2 / raw 256-bit Keychain key) + `NSFileProtectionComplete` on workspace-global `search_index.sqlite`, strict OS/Spotlight/Quick Look/Widget/RAG exclusion fence.
- **Runtime Leakage:** `.biometryCurrentSet`, Undo + `UIPasteboard` wipe on lock, drag-drop/AirDrop/Share-sheet isolation, `UIScreen.isCaptured` privacy veil & screenshot detection, `NSURLIsExcludedFromBackupKey` on `tmp_decrypted/`, EXIF/GPS/XMP stripping on export.
- **Backend & Supply Chain:** 15m JWT + rotating refresh w/ reuse detection, nonce/timestamp replay + strict IDOR checks, signed short-lived URLs, abuse monitoring, SSRF egress allowlist (RFC 1918, loopback, link-local, `169.254.169.254`), `Package.resolved` pinning, CycloneDX SBOM + CVE CI gate, PII-redacted structured diagnostics, per-SDK review.
- **Compliance Mapping:** Full **OWASP MASVS v2.0 / Mobile Top 10 (2024)** table (`§7.6`) + expanded stress tests **`ST-17`–`ST-24`**.
- **Scope Boundary:** Auth0/OIDC/SAML SSO & cloud posture monitoring noted as optional **Phase 5 Enterprise backend** (explicitly out-of-scope for local-first v1–v2).

---

## 5. Defect Traceability Matrix (Phase 1 Audit → v3.0 Fix)

| Defect Found in v2.0 | Resolution in v3.0 | Verified By |
| :--- | :--- | :--- |
| 7 failing WCAG AA tokens + decorative border reused for controls | Fixed in `§3.2`, split `borderSubtle`/`borderInteractive` & decorative cyan/violet, `#B91C1C` on `#EEF2FF`, Folder Cards dark text | Programmatic WCAG 2.1 script |
| `WCAG >= 4.5:1` dropped from v2.0 `§4.8` | Restored explicitly (`>= 4.5:1` text, `>= 3.0:1` UI) in `§4.9` (shifted due to new `§4.7` Settings) | Doc review |
| `index.sqlite` inside `.notepkg` vs. global search contradiction | Separated portable `.notepkg` from workspace-global `Application Support/Notefold/index/search_index.sqlite` (`§1.4`, `§5.3`, Diagram `D2`) | Doc review |
| Metal 3 timing conflict (Phase 2 vs. Phase 3) | Aligned strictly to **Phase 3** across `§1.4`, `§2.2`, `§4.4`, `§5.2`, `§9`, `§10.1` | Cross-section grep |
| Library sidebar mismatch across `§2.5`, `§4.1`, mockups | Unified destinations + `All Notes`/`Favorites`/`QuickNotes`/`Shared`/`Typed Docs`/`Archived`/`Locked Vault` + Smart Collections | Cross-section check |
| `"nested emoji folders"` factual error | Corrected to **`"vector category icons"`** (`§2.5`, `§4.1`, `§4.2`, Fig `02`, Appendix A) | Grep for `emoji` |
| Stale/unverified AI & Apple SDK availability claims | Updated w/ Dec 30, 2026 pricing, deprecations, `store=false`, retention caveats, `iPadOS 26.0+`/`27.0+` gates | `§1.4`, `§6.1` |
| Dropped source requirements (17 items incl. Onboarding, Settings, Cut, Stamps, OCR warning, etc.) | All restored across `§2`, `§4`, `§6`, `§7`, `§8` | Traceability check vs. 5 sources |
| Loose SLAs & missing `ST-09`, `ST-13`, `ST-15` in `§8.4` | Tightened `§5.5` SLAs, numeric AI eval gates, added `ST-09`/`ST-13`/conditional `ST-15` to `§8.4` | `§5.5`, `§8.2`, `§8.4` |
| Unrendered / unmapped visual assets | Added honest Figure Index (`01`–`14` + `D1`–`D4`) + Appendix A Kling Image 4.0 prompts | `§11.3`, `§12` |

---

## 6. Remaining Open Decisions & Next Actions

1. **Render Diagrams `D1`–`D4` to PNG:** Run Mermaid CLI (`mmdc`) on the 4 inline blocks in `§5.2`, `§5.3`, `§5.4`, `§6.3` to emit `diagrams/01_ink_pipeline.png` … `diagrams/04_sync_conflict.png`.
2. **Generate Visual Mockups (`Images/v3/`):** Once Kling AI credits are recharged, run Appendix A prompts for upgraded `01`–`08` and new `09`–`14`.
3. **Sync Token JSON Comments:** Update the 2 minor contrast-comment rounding notes (`6.79→7.02`, `7.01→7.10`) in `design_system/notefold_tokens_v3.json` during next design-token commit.
4. **Hardware Empirical Checks:** Validate Bangla (`bn`) HTR/TextKit 2 conjunct shaping, `Argon2id` `64 MiB` unlock latency on 4 GB iPad, and Xcode 26/27 exact SDK signatures before locking Phase 0–2 code.
5. **Pre-Launch Business Decisions:** Finalize the 10 decisions in `§10.3` (trademark check for `Notefold`, StoreKit 2 pricing accounting for `gemini-3.8-flash` Jan 1, 2027 rate doubling, launch OCR languages, retention defaults).
