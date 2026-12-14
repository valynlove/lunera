<div align="center">

<img src="docs/images/lunera_mark.png" alt="Lunera" width="84" />

# Lunera

_A softer way to grow._

Offline-first, private personal wellness and daily rhythm sanctuary built with Flutter.<br />
Keep your personal care routines, mindful movement, voice practice, calm rituals, and private reflections in one quiet vault behind biometric and decoy lock.

<p>
  <a href="CHANGELOG.md"><img src="https://img.shields.io/badge/version-v3.0.21-7A5CE0?style=flat-square&labelColor=1B182E" alt="Version v3.0.21" /></a>
  <a href="https://flutter.dev"><img src="https://img.shields.io/badge/flutter-3.22+-BEA5FA?style=flat-square&labelColor=1B182E&logo=flutter&logoColor=BEA5FA" alt="Flutter 3.22+" /></a>
  <a href="https://dart.dev"><img src="https://img.shields.io/badge/dart-3.3+-85C5FA?style=flat-square&labelColor=1B182E&logo=dart&logoColor=85C5FA" alt="Dart 3.3+" /></a>
  <img src="https://img.shields.io/badge/storage-offline--first-7AC9A6?style=flat-square&labelColor=1B182E" alt="Offline-First" />
  <img src="https://img.shields.io/badge/license-MIT-F4F2FC?style=flat-square&labelColor=1B182E" alt="MIT License" />
</p>

<p>
  <a href="https://valynlove.github.io/lunera/"><strong>Landing Page</strong></a>
  &nbsp;&middot;&nbsp;
  <a href="https://github.com/valynlove/lunera/releases/latest/download/Lunera.apk"><strong>Download Latest APK</strong></a>
  &nbsp;&middot;&nbsp;
  <a href="https://valynlove.github.io/lunera/changelog/"><strong>Interactive Changelog</strong></a>
  &nbsp;&middot;&nbsp;
  <a href="CHANGELOG.md"><strong>CHANGELOG.md</strong></a>
</p>

</div>

---

## Core Capabilities

<table>
  <tbody>
    <tr>
      <td width="50%" valign="top">
        <strong>Clinical &amp; Pharmacokinetics</strong><br /><br />
        Multi-compartment Estradiol and Testosterone simulation curves (esters, oral, transdermal gel &amp; patches), customizable target bands, `pg/mL` / `pmol/L` / `ng/L` / `nmol/L` units, peak and trough estimates, lab calibration with safety clamps, guided 2-step therapy setup, and a live <code>mg</code> to <code>mL</code> / <code>U-100</code> syringe draw calculator.
      </td>
      <td width="50%" valign="top">
        <strong>Site Rotation, Supplies &amp; Consultations</strong><br /><br />
        Interactive Front and Back injection site map with tissue rest tracking and rotation suggestions, Guided Calm Injection flow, predictive vial and needle refill radar, Travel &amp; Timezone dose-shift helper, and one-tap PDF or Markdown clinician reports (private notes excluded automatically).
      </td>
    </tr>
    <tr>
      <td width="50%" valign="top">
        <strong>Sanctuary, Movement &amp; Adaptive Companion</strong><br /><br />
        HRT-aware Movement Coach with 4 preset programs, Custom Routine Builder, 19 anatomical pose diagrams, keep-screen-on and lock-safe session auto-resume, Gentle Breath &amp; Warm Lantern rituals, RAM-only Voice Pitch Studio (zero audio stored), adaptive Companion Chatroom with cross-session memory, and 14 bilingual (EN/ID) guides.
      </td>
      <td width="50%" valign="top">
        <strong>Privacy-First &amp; Android Widgets</strong><br /><br />
        Offline-first local storage with optional Firebase Cloud Firestore sync, 6-digit salted SHA-256 PIN and biometric lock, Decoy Calculator camouflage, AES-256-GCM encrypted offline backups (<code>.enc.json</code>), exact offline dose alarms, and 5 dark Android Home Screen widgets with privacy masking.
      </td>
    </tr>
  </tbody>
</table>

---

## What's New in `v3.0.x`

- **Discreet Personal Sanctuary Identity (`v3.0.11`):** Aligned Lunera's public identity and link previews as a private personal wellness and daily rhythm sanctuary under **Deep Twilight Lavender**, keeping surface copy safe in any environment while retaining full clinical clarity inside.
- **Unified Adaptive Companion & Chatroom (`v3.0.10`):** Merged chat modes into one adaptive Companion with closeness levels (1–5), user-approved cross-session memory, EXIF-safe photo sharing, background reply notifications, and *Summarize to Journal*.
- **Deep Twilight Lavender Palette:** Unified dark-violet smoked glass theme (`#100E1B` to `#1B182E` surfaces with logo-derived `#BEA5FA` lavender and `#85C5FA` sky-blue accents) synchronized across Flutter, 5 Android Home Screen widgets, and the web landing page + animated `/changelog/` archive.
- **Balanced 2-Step Therapy Editor, Anatomical Coach & Bloom Splash:** Guided 2-step routine editor, 19 anatomical Movement Coach pose diagrams with lock-safe auto-resume, twin-petal Bloom Unfold splash, and the ~4.3s Luminous Bloom reminder chime.

> For the full release archive (`v1.0.0` to `v3.0.11`), browse the [Interactive Changelog](https://valynlove.github.io/lunera/changelog/) or read [CHANGELOG.md](CHANGELOG.md).

---

## Design System: Deep Twilight Lavender

Lunera shares one WCAG AA verified **Deep Twilight Lavender** smoked-glass palette across Flutter (`lib/theme.dart`), Android Home Screen widgets (`android/`), and GitHub Pages (`docs/`), set in **Manrope**.

| Token                           | Swatch                                                                                                                                                    | Role                                                  |
| :------------------------------ | :-------------------------------------------------------------------------------------------------------------------------------------------------------- | :---------------------------------------------------- |
| **Twilight Void / Canvas**      | ![#100E1B](https://img.shields.io/badge/-%23100E1B-100E1B?style=flat-square) ![#141223](https://img.shields.io/badge/-%23141223-141223?style=flat-square) | App backdrop, cold-launch splash & widget canvas      |
| **Twilight Surface / Elevated** | ![#1B182E](https://img.shields.io/badge/-%231B182E-1B182E?style=flat-square) ![#24203B](https://img.shields.io/badge/-%2324203B-24203B?style=flat-square) | Solid readable cards, forms, modals & raised chrome   |
| **Twilight Hairline**           | ![#312B50](https://img.shields.io/badge/-%23312B50-312B50?style=flat-square)                                                                              | Subtle card borders & structural dividers             |
| **Lavender White / Muted**      | ![#F4F2FC](https://img.shields.io/badge/-%23F4F2FC-F4F2FC?style=flat-square) ![#A7A1C2](https://img.shields.io/badge/-%23A7A1C2-A7A1C2?style=flat-square) | Primary ink (15.5:1) & secondary metadata (7.0:1)     |
| **Logo Lavender / Primary**     | ![#BEA5FA](https://img.shields.io/badge/-%23BEA5FA-BEA5FA?style=flat-square) ![#7A5CE0](https://img.shields.io/badge/-%237A5CE0-7A5CE0?style=flat-square) | Brand highlight, active navigation & filled CTAs      |
| **Logo Sky Blue**               | ![#85C5FA](https://img.shields.io/badge/-%2385C5FA-85C5FA?style=flat-square)                                                                              | Secondary clinical accent & adherence telemetry       |
| **Estradiol Rose / Calm Mint**  | ![#E594B8](https://img.shields.io/badge/-%23E594B8-E594B8?style=flat-square) ![#7AC9A6](https://img.shields.io/badge/-%237AC9A6-7AC9A6?style=flat-square) | Estradiol (E2) series, completed doses & rested sites |

---

## Technology Stack

| Layer                      | Technology                                                                            |
| :------------------------- | :------------------------------------------------------------------------------------ |
| **Framework & Language**   | Flutter (Stable) & Dart 3 (`>= 3.3.0 < 4.0.0`)                                        |
| **UI & Typography**        | Deep Twilight Lavender Design System (`google_fonts` Manrope, `lucide_icons_flutter`) |
| **State Management**       | Riverpod (`flutter_riverpod`)                                                         |
| **Charts & Visualization** | `fl_chart` & custom `CustomPainter` canvases                                          |
| **Notifications & Alarms** | `flutter_local_notifications`, `timezone`, `flutter_timezone`                         |
| **Security & Crypto**      | `local_auth`, `flutter_secure_storage`, `cryptography` (AES-256-GCM / PBKDF2)         |
| **Optional Cloud Sync**    | Firebase Core, Firebase Auth & Cloud Firestore                                        |
| **Android Widgets**        | `home_widget` + native Kotlin `AppWidgetProvider` / `RemoteViews`                     |
| **Web Showcase & CI/CD**   | Static HTML/CSS/JS in `docs/` + GitHub Actions (Split-ABI APKs, Releases & Pages)     |

---

## Getting Started

### Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (Dart `>= 3.3.0 < 4.0.0`)
- [Android Studio](https://developer.android.com/studio) or VS Code
- _(Optional)_ Firebase project with Authentication & Cloud Firestore enabled for multi-device backup sync

### Run Locally

```bash
git clone https://github.com/valynlove/lunera.git
cd lunera
flutter pub get
flutter run
```

### Repository Layout

```text
lib/        Flutter application (models, PK simulation, Riverpod repo, UI screens)
android/    Native Kotlin Home Screen widgets, exact alarm receivers & splash assets
docs/       Standalone GitHub Pages landing page & interactive /changelog/ archive
test/       Unit, widget, crypto backup, workout coach & responsive layout tests
```

---

> [!NOTE]
> **Medical Disclaimer:** Lunera is a personal tracking and informational wellness tool, not a substitute for professional medical advice, diagnosis, or treatment. Pharmacokinetic curves use population averages and may differ from clinical bloodwork. All dosing decisions stay with your healthcare provider.

## License

Distributed under the MIT License.
