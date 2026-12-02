# Link Scanner — Structured Analytical UI System

## Product direction
A calm, precise security instrument built around an Arabic-first **Structured Bento / Analytical Grid System**. The UI prioritizes scan input, verdict, evidence and next actions. It avoids neon terminal styling, decorative telemetry, excessive glow and ambiguous decorative icons.

## Color tokens
- Main background: Midnight ink `#0A111B`
- Secondary background: Deep slate `#111C2A`
- Card surface: Slate `#142131`
- Raised surface: `#19283A`
- Input / inset surface: `#0E1824`
- Fine border: `#26384B`
- Primary action: Indigo `#8290FF`
- Information: Muted cyan `#66C4D2`
- Clear / positive: Emerald `#45B991`
- Caution / incomplete: Amber `#E0B36B`
- Confirmed threat: Muted crimson `#E47B82`
- Primary text: Soft white `#F3F6FA`
- Secondary text: Cool grey `#A5B2C1`

Color communicates state, not decoration. Risk colors must always follow actual scanner verdicts and must never create synthetic or sample results.

## Typography
- Arabic UI family: Cairo Variable, bundled locally as `assets/fonts/Cairo-Variable.ttf` and registered in `pubspec.yaml` for weights 200–1000.
- Monospace is reserved for technical values only: URLs, hostnames, IP addresses, hashes, ports and numeric risk values.
- Body copy uses comfortable line-height; section labels and badges stay compact but legible.
- Arabic is the default UI language and direction. Every URL-like value remains explicitly LTR.

**Bundled font:** `assets/fonts/Cairo-Variable.ttf` is included in the repository and registered under the `Cairo` family in `pubspec.yaml`. The matching `assets/fonts/OFL.txt` license is included alongside it. This makes Cairo available offline and consistent across supported devices, without relying on a system-installed font or network download. Source: Google Fonts Cairo, SIL Open Font License 1.1.

## Shared geometry and spatial scale
The UI uses a four-point base spacing rhythm:
- Spacing: 4 / 6 / 8 / 12 / 16 / 20 / 24 / 28
- Micro details: radius 8
- Badges: radius 10
- Inputs and compact controls: radius 12
- Bento tiles: radius 16
- Standard cards: radius 18
- Primary panels: radius 21
- Hero surfaces: radius 24

Use subtle 0.7–0.9 px borders, solid layered surfaces and restrained shadows. Blur is opt-in and never the default treatment. Primary content padding is 16–18 px, with 24–28 px between major sections.

## Iconography system
Use rounded Material icons with consistent semantic meaning and restrained sizing:
- Small inline / status: 16 px
- Standard action / navigation: 20 px
- Major section / feature: 24 px
- Hero / scan focus: 28 px

Keep one icon size per component role. Use shield / check for positive state, warning / error for risk, link / radar for URL inspection, message for text inspection, QR for code capture, history for local records, and grid / settings for utilities. Do not use icons as a substitute for an explicit verdict label.

## Layout and component rules
1. Dashboard: identity and quick scan first, then compact shortcuts, scan-history metrics, a two-column inspection Bento grid, training cards, recent scans and the security tip.
2. Scan screens: a single clear input panel with a distinct action hierarchy; keep technical input direction LTR and descriptive copy RTL.
3. Verdict: place the real verdict and score before evidence; distinguish no indicators, suspicious, confirmed threat, partial, insufficient, invalid and failed states.
4. Evidence: each finding is a compact row with one semantic severity marker, concise title and readable detail.
5. History: use consistent filters, search, status pills and local-history summaries without presenting empty or incomplete data as safe results.
6. Navigation: keep the five existing tab destinations and all existing drawer routes intact; use one compact, stable control rail.
7. All controls preserve their existing callbacks, enablement conditions and accessibility labels.

## Product trust and privacy
- “لا مؤشرات واضحة” means no indicators were found in the checks actually performed; it is not a guarantee of safety.
- Missing feed matches and unavailable external sources are not positive safety evidence.
- QR destinations are shown for inspection before navigation; never auto-open a decoded destination.
- Message content, images and OCR text remain local.
- Do not add analytics, accounts, paid APIs, third-party SDKs or backend integrations as part of visual work.

## Strict implementation boundary
A visual-system change must not modify scanner algorithms, function signatures, parameters, models, state semantics, URL normalization, network policy, Firestore rules, storage formats or background services. Preserve all existing navigation callbacks and feature behavior.
