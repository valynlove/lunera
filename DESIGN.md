# Lunera Design System - Obsidian Smoked Glass (`v3.0.0`)

**Product:** Lunera
**Positioning:** Personal Progress Companion
**Tagline:** *A softer way to grow.*
**Mode:** Unified single **Obsidian Graphite Smoked Glass (Dark)** design system across Flutter (phone, tablet, desktop), Android Home Screen Widgets, and Web (`docs/` + `/changelog/`).

---

## 1. Visual Direction & Craft Principles

- **Character:** Quiet, tactile, smoked-dark, deeply reassuring (like a nocturnal personal instrument with zero hospital glare, zero celestial/starfield ornament, and zero streak guilt).
- **Selective Smoked Glassmorphism:** Translucent frosted surfaces with directional `1px` specular rim highlights (`GlassRimBorderPainter`, `GlassHeroCard`, floating dock/rail/sidebar, and the web Hero Studio window) are reserved strictly for focal spotlight cards and floating navigation chrome. Dense data, forms, settings, and long-form guides stay on solid high-readability obsidian surfaces (`#161822`).
- **Off-White Primary CTA & Active Pills:** Primary actions and active navigation pills use crisp off-white (`#F2F1F7`) with obsidian dark ink (`#0E1017`, **16.3:1** contrast), keeping the signature Soft Lavender (`#B8A9E5`) restrained for focus rings, subtle highlights, and key data moments.
- **Minimalist Controls:** Avoid competing secondary buttons and rainbow icon tiles. `DoseCard` groups secondary actions into a single overflow menu (`...`) with one primary CTA, and `MorePage` uses a clean 2x2 feature bento plus quiet monochrome hairline lists.
- **Lightweight GPU-Composited Motion (Flutter):** Zero per-card `BackdropFilter` in scrollable lists (`appBackdrop` frozen inside a static `RepaintBoundary`). Tab switches (`_SmoothTabStack`), one-shot entrances (`CalmReveal`), cycle progress arcs (`_CycleArcPainter`), sliding active dock pills (`AnimatedAlign`), and press feedback (`TactilePressSurface`) run strictly on compositor properties (`180-280ms`, `Curves.easeOutCubic`) and drop to `0ms` when `MediaQuery.disableAnimationsOf` is active.
- **Web Accessibility (`docs/`):** Uses `in oklab` feature-detected gradients, layered depth shadows, desktop-only pointer light refraction, `@supports not (backdrop-filter)`, `@media (prefers-reduced-transparency: reduce)`, case-by-case `@media (prefers-reduced-motion: reduce)`, and `@media (forced-colors: active)`.

---

## 2. Color Tokens (WCAG AA Verified on Obsidian)

| Role | Token | Hex | Contrast Reference |
| --- | --- | --- | --- |
| Deepest backdrop | `voidBg` / `sectionBackground` | `#0C0D12` | Base void canvas |
| Main canvas | `background` / `midnight` | `#10121A` | Primary app canvas |
| Solid card surface | `surface` / `deepCard` | `#161822` | Forms, lists, dense reading |
| Elevated surface | `elevatedSurface` / `nebula` | `#1E212E` | Modals, spotlight base |
| Hairline border | `border` / `coolGray` | `#262938` | Quiet ~8% structural divider |
| Primary text & CTA fill | `textPrimary` / `cloudWhite` | `#F2F1F7` | **15.1:1** on `#161822` |
| Ink on off-white CTA | `obsidianInk` | `#0E1017` | **16.3:1** on `#F2F1F7` |
| Secondary / muted text | `textSecondary` / `softSlate` | `#9B9EB0` | **6.6:1** on `#161822` |
| Signature accent | `brandLavender` / `lavender` | `#B8A9E5` | **8.2:1** on `#161822` |
| Secondary accent | `secondary` / `powderBlue` | `#93B3D0` | **8.1:1** on `#161822` |
| Estradiol series | `rose` | `#E594B8` | **8.3:1** on `#161822` |
| Semantic success | `success` / `Pastel.mint` | `#7AC9A6` | **9.5:1** on `#161822` |
| Semantic warning | `warning` / `coral` | `#E6B87A` | **10.1:1** on `#161822` |
| Semantic error | `error` / `peony` | `#E88B8B` | **7.8:1** on `#161822` |

---

## 3. Typography & Geometry

- **Single Font Family:** **Manrope** (`GoogleFonts.manropeTextTheme`), paired with **JetBrains Mono** on web metadata, and `tabular()` numerals for countdowns, doses, and hormone readouts.
- **Spacing (`S`):** `4, 8, 12, 16, 20, 24, 32` px.
- **Radii (`R`):** `chip: 10`, `inner: 16`, `card: 22`, `modal: 28`, `pill: 999`.
- **Icons:** Lucide outline iconography (`lucide_icons_flutter`) at uniform `16-20` px strokes.

---

## 4. Privacy & Compatibility Guarantees

- Local storage, encrypted `.enc.json` backups (`validate()`), Cloud Firestore sync, exact dose notifications, and biometric/decoy PIN locks remain 100% unchanged and backward-compatible.
