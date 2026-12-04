# Lunera Design System & Brand Identity — Deep Twilight Lavender (`v3.0.x`)

**Product:** Lunera
**Positioning:** Private Personal Wellness & Daily Rhythm Sanctuary
**Tagline:** *A softer way to grow.*
**Theme:** Unified **Deep Twilight Lavender** smoked-glass dark system across Flutter (phone, tablet, desktop), Android Home Screen Widgets, and Web (`docs/` + `/changelog/`).

---

## 1. Brand Identity: Discreet-by-Design Sanctuary

Lunera was born to support hormone care and personal transition journeys—and has grown into a complete private sanctuary spanning care routines, mindful movement, RAM-only voice practice, calming rituals, an adaptive companion, and reflections.

To keep users safe in every environment and circumstance, Lunera follows a **Discreet-by-Design** identity model:

- **Quiet & Safe at the Surface:** App metadata, link previews (`og:description`, `twitter:description`), PWA manifest, landing page Hero & Footer, lockscreen notifications, privacy-masked widgets, and the in-app *About* sheet present Lunera as a **Private Personal Wellness & Rhythm Sanctuary**—never broadcasting explicit medical or HRT terminology to casual onlookers.
- **Clear & Capable Inside:** Clinical and hormone-care depth (pharmacokinetic curves, lab calibration, site rotation, supply radar, consultation prep) remains clear and accessible in detail sections and inside the protected app vault so people looking for comprehensive hormone-care support know Lunera serves them reliably.
- **Four Brand Pillars:**
  1. **Gentle Personal Rhythms** — Daily care routines, physiological cycles, and personal milestones without pressure or streak guilt.
  2. **Discreet & Private by Default** — Offline-first local storage, AES-256-GCM encrypted backups, biometric/PIN lock, Decoy Calculator, and masked notifications/widgets.
  3. **Body, Voice & Calm Sanctuary** — Movement Coach, RAM-only Voice Pitch Studio, Gentle Breath, Warm Lantern, adaptive Companion Chatroom, and private journaling in one safe home.
  4. **Deep Twilight Lavender** — Warm dark-violet smoked glass designed for calm readability rather than sterile hospital charts.

---

## 2. Visual Direction & Craft Principles

- **Character:** Quiet, tactile, twilight-dark, deeply reassuring—a calm nocturnal personal sanctuary with zero hospital glare and zero streak guilt.
- **Selective Smoked Glassmorphism:** Translucent twilight frosted surfaces with directional `1px` specular rim highlights (`GlassRimBorderPainter`, `GlassHeroCard`, floating dock/rail/sidebar, and the web Hero Studio window) are reserved strictly for focal spotlight cards and floating navigation chrome. Dense data, forms, settings, and long-form guides stay on solid high-readability twilight surfaces (`#1B182E`).
- **Luminous Lavender & Lavender-White Hierarchy:** Primary brand actions use Logo Primary Violet (`#7A5CE0`), soft lavender-white (`#F4F2FC`) headlines and high-contrast ink (`15.58:1`), luminous Brand Lavender (`#BEA5FA`) highlights, and Logo Sky Blue (`#85C5FA`) secondary accents.
- **Minimalist Controls:** Avoid competing secondary buttons and rainbow icon tiles. `DoseCard` groups secondary actions into a single overflow menu (`...`) with one primary CTA, and `MorePage` uses a balanced studio hub grid plus quiet monochrome hairline lists.
- **Lightweight GPU-Composited Motion (Flutter):** Zero per-card `BackdropFilter` in scrollable lists (`appBackdrop` frozen inside a static `RepaintBoundary`). Tab switches (`_SmoothTabStack`), one-shot entrances (`CalmReveal`), cycle progress arcs, sliding active dock pills (`AnimatedAlign`), typing dots (`LuneraTypingDots`), and press feedback (`TactilePressSurface`) run strictly on compositor properties (`180-280ms`, `Curves.easeOutCubic`) and drop to `0ms` when `MediaQuery.disableAnimationsOf` is active.
- **Web Accessibility (`docs/`):** Uses `in oklab` feature-detected gradients, layered depth shadows, desktop-only pointer light refraction, `@supports not (backdrop-filter)`, `@media (prefers-reduced-transparency: reduce)`, case-by-case `@media (prefers-reduced-motion: reduce)`, and `@media (forced-colors: active)`.

---

## 3. Color Tokens (WCAG AA Verified on Deep Twilight)

Synchronized with `lib/theme.dart` (`LuneraColors.dark` & `C`):

| Role | Token | Hex | Contrast Reference |
| --- | --- | --- | --- |
| Midnight violet void | `voidBg` / `sectionBackground` | `#100E1B` | Deepest backdrop & cold splash |
| Deep twilight canvas | `background` / `midnight` | `#141223` | Primary app canvas |
| Soft twilight surface | `surface` / `deepCard` | `#1B182E` | Solid cards, forms, dense reading |
| Raised twilight surface | `elevatedSurface` / `nebula` | `#24203B` | Modals, spotlight base |
| Twilight hairline border | `border` / `coolGray` | `#312B50` | Quiet structural dividers |
| Lavender-white ink | `textPrimary` / `cloudWhite` | `#F4F2FC` | **15.58:1** on `#1B182E` |
| Twilight ink (on light pills) | `obsidianInk` / `midnightInk` | `#100E1B` | **17.1:1** on `#F4F2FC` |
| Muted lilac-slate text | `textSecondary` / `softSlate` | `#A7A1C2` | **7.00:1** on `#1B182E` |
| Logo lavender-violet CTA | `primary` / `aurora` | `#7A5CE0` | **4.74:1** with white text |
| Luminous brand lavender | `brandLavender` / `lavender` | `#BEA5FA` | **8.18:1** on `#1B182E` |
| Logo sky-ice blue | `secondary` / `powderBlue` | `#85C5FA` | **9.34:1** on `#1B182E` |
| Estradiol rose series | `rose` | `#E594B8` | **8.1:1** on `#1B182E` |
| Calm mint success | `success` / `Pastel.mint` | `#7AC9A6` | **9.4:1** on `#1B182E` |
| Warm amber warning | `warning` / `coral` | `#E6B87A` | **9.9:1** on `#1B182E` |
| Soft coral error | `error` / `peony` | `#E88B8B` | **7.6:1** on `#1B182E` |

---

## 4. Typography & Geometry

- **Single Font Family:** **Manrope** (`GoogleFonts.manropeTextTheme`), paired with **JetBrains Mono** on web metadata, and `tabular()` numerals for countdowns, doses, and hormone readouts.
- **Spacing (`S`):** `4, 8, 12, 16, 20, 24, 32` px.
- **Radii (`R`):** `chip: 10`, `inner: 16`, `card: 22`, `modal: 28`, `pill: 999`.
- **Icons:** Lucide outline iconography (`lucide_icons_flutter`) at uniform `16-20` px strokes.

---

## 5. Privacy & Compatibility Guarantees

- Local storage, encrypted `.enc.json` backups (`validate()`), Cloud Firestore sync, exact dose notifications, and biometric/decoy PIN locks remain 100% unchanged and backward-compatible.
