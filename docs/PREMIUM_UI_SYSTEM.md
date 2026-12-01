# Link Scanner — Premium UI System

## Product direction
A serious, human-designed security utility. The interface should feel like a precise inspection instrument, not a generic AI dashboard or a neon hacker terminal.

## Visual tokens
- Base: Midnight graphite `#080D16`
- Raised surface: Deep slate `#111B2A`
- Surface edge: Slate steel `#29384B`
- Primary action: Restrained indigo `#7482FF`
- Secondary accent: Muted cyan `#58C5D6`
- Safe / no indicators: Emerald `#36B98A`
- Caution / incomplete: Amber `#E5A94B`
- Confirmed threat: Muted crimson `#E56B72`
- Primary text: Soft white `#F8FAFC`
- Secondary text: Cool grey `#9BAABD`

## Component rules
1. Prefer solid surfaces and clear borders. Blur is opt-in for the few components that need depth; never use blur as the default card treatment.
2. Reserve color for meaning: indigo for primary actions, cyan for information, emerald/amber/crimson for actual verdict states.
3. Keep cards compact and content-led. Avoid decorative gradients, glowing borders, terminal labels, fake telemetry, and empty hero panels.
4. Use one consistent radius scale: 12 for nested findings, 16 for controls, 20–24 for primary panels.
5. Use monospace only for technical values: URLs, hostnames, IPs, hashes, and numeric risk values.
6. Arabic is the default reading direction. Always isolate URL-like values with LTR directionality.
7. Keep touch targets comfortable and support small Android screens without clipped text or horizontal overflow.

## Information architecture
- Home: identity, quick URL inspection, QR/image/message/batch shortcuts, real on-device history summary, recent scans, security tip.
- URL inspection: input first; local result; clear verdict; evidence and findings; domain/redirect details; optional online checks behind explicit consent.
- Message inspection: local text analysis, extracted links, clear privacy notice.
- QR: show decoded destination before any external navigation; never auto-open.
- Image/OCR: keep extraction editable; never upload image or extracted message text.
- Batch: show per-item verdict and partial failures without hiding them.
- History: local-only records, filters, export, clear confirmation.
- Settings: language, clipboard opt-in, optional intelligence sources, privacy disclosure.

## Verdict language and trust
- "لا مؤشرات واضحة" means no indicators were found in the performed checks; it is not a guarantee of safety.
- Missing feed matches and unavailable external sources are not positive safety evidence.
- Distinguish confirmed threat, suspicious, no indicators, insufficient, partial scan, invalid input, and analysis failure.
- Do not present a numeric score when the analysis has no valid score.
- Clearly identify illustrative/sample content as "بيانات توضيحية".

## Privacy and integration constraints
This is a UI-only redesign. Preserve all existing Flutter scanner services, models, storage, Firebase lookup rules, network protections, user consent flows, and app navigation semantics. Do not add backend services, analytics, user accounts, paid APIs, or third-party SDKs as part of visual work. Message contents, images, and OCR text remain local.
