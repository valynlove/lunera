# Changelog 📋

All notable changes to **Lunera**, a private offline-first personal wellness and daily rhythm sanctuary, will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [3.0.22] - 2026-12-14

### Added
- **Opt-In Active Regimen Attachment (`lib/companion_context.dart`, `lib/ui/sanctuary/companion_chat_page.dart`, `lib/l10n_id.dart`, `test/companion_chat_test.dart`):** Added a strictly opt-in **Active Regimen** (*Terapi Aktif*) category inside Chatroom's collapsible *Care & tracking data* drawer so users can choose to share their active therapies, compounds, doses, routes, schedules, and combination components for a single message (with verbatim preview before sending) while keeping *Today's Routine* completely free of medication names.

### Changed
- **Open, Evidence-Informed & DIY HRT Harm-Reduction Companion Prompt (`lib/companion_chat.dart`, `test/companion_chat_test.dart`):** Refined `CompanionChatService.systemPromptFor()` to eliminate overly rigid *"just ask a doctor"* deflections when discussing HRT pharmacology, regimens, compounds (e.g. estradiol monotherapy, bioidentical progesterone vs. synthetic progestins like MPA/CPA, anti-androgens), lab interpretation, or budget-conscious lab priorities—supporting users navigating DIY HRT due to financial or environmental barriers with zero judgment and clear harm-reduction red flags, while instructing the companion to actively connect details from attached `[Shared Lunera Context]` summaries and photos and keeping core crisis & privacy boundaries intact.
- **Richer Privacy-Respecting Chatroom Context Attachments (`lib/companion_context.dart`, `test/companion_chat_test.dart`):** Enriched all 8 existing on-device context summaries so the companion truly understands each opted-in attachment without ever leaking free-text journal entries, private notes, photos, audio, or credentials—including multi-hormone latest lab values with `fmtHormone()` `nmol/L` precision, target status, and live PK estimates in *Hormone Rhythm & Labs*; actionable low-stock & vial beyond-use item details in *Supplies & Stock*; body-change tags in *Mood & Check-in*; 7-day adherence & overdue counts in *Today's Routine*; full core metrics & WHR in *Body & Sizes*; session mode/effort in *Workout & Movement*; pitch category & context tag in *Voice Practice*; and up to 3 recent milestone titles in *Journey & Milestones*.

## [3.0.21] - 2026-12-14

### Added
- **Estradiol Patch Pharmacokinetic Simulation (`lib/sim.dart`, `lib/models.dart`, `lib/ui/sheets.dart`, `test/sim_test.dart`):** Added transdermal estradiol patch simulation using the MIT-licensed `estrannaise.js` 3-compartment Bateman release-and-removal model (`e2_patch` compound preset & PK profile) for release-rate patches (`µg/day`, `mcg/day`, `µg/hari`), automatically selecting twice-weekly vs once-weekly parameters from median log intervals (with schedule cadence fallback on a single log), modeling post-removal decay via `daysWorn`, and joining logged patches smoothly with upcoming projected patch changes via `intakesWithProjection()`.
- **Estradiol `nmol/L` Unit with 2-Decimal Precision & Relative Chart Scaling (`lib/models.dart`, `lib/ui/levels/`, `lib/widget_sync.dart`, `lib/doctor_report.dart`, `lib/cycle_insights.dart`, `lib/ui/care_card_sheet.dart`, `lib/ui/journey_timeline_page.dart`, `test/models_test.dart`):** Added `nmol/L` (`1 nmol/L = 1000 pmol/L ≈ 272.41 pg/mL`) to Estradiol units along with a unit-aware `fmtHormone()` helper rendering 2 decimal places across level cards, charts, tooltips, lab history, target dialogs, doctor reports, care cards, and Android Home Screen widgets, and replaced fixed `+1` chart headroom with relative padding so sub-`1 nmol/L` curves render cleanly.
- **Custom HRT Start Date (`lib/models.dart`, `lib/schedule.dart`, `lib/repo.dart`, `firestore.rules`, `lib/ui/settings_page.dart`, `lib/ui/history.dart`, `lib/ui/more.dart`, `lib/ui/profile_page.dart`, `lib/ui/moments_page.dart`, `lib/widget_sync.dart`, `lib/companion_context.dart`, `test/schedule_test.dart`, `test/repo_test.dart`):** Added an optional, backward-compatible `hrtStartDate` override in `Prefs` (omitted when `null`, validated in `Repo.validate()` and `firestore.rules`) with a date picker and reset control under *Settings → Units & Schedule*, wired across History, Profile, More, Moments, Home Screen widgets, and Companion context via centralized `effectiveHrtStart()`.
- **Always-Visible Core Hormones & Other Lab Markers Strip on Levels (`lib/ui/levels/levels_page.dart`, `lib/ui/levels/level_panel.dart`, `lib/ui/levels/lab_sheet.dart`, `test/widget_test.dart`):** Kept both **Estradiol** and **Testosterone** visible as first-class cards on the **Levels** tab whenever any therapy, lab, or target exists—even before logging a blood test—complete with configured target display, pre-selected one-tap *Add Lab* shortcut (`LabSheet(initialHormoneId: ...)`), and a compact *Other Lab Markers* chip strip (`LH`, `FSH`, `Prolactin`, `Progesterone`) for quick tracking.

### Fixed
- **Stale & Already-Logged Dose Notification Tap Guard (`lib/notifications.dart`, `lib/ui/shell.dart`, `lib/ui/sheets.dart`, `test/notifications_test.dart`):** Added `resolveQuickDoseNotification()` to prevent tapping an already-logged or expired dose reminder from silently opening an unlinked `DoseSheet` (preventing accidental duplicate entries), extended pending slot resolution to 7 days, and displayed the scheduled date alongside the time in `DoseSheet` whenever logging a previous day's slot.

## [3.0.20] - 2026-12-10

### Added
- **Locked Chats — Per-Conversation Privacy Folder (`lib/companion_chat.dart`, `lib/repo.dart`, `firestore.rules`, `lib/ui/sanctuary/companion_chat_page.dart`, `lib/l10n_id.dart`, `test/companion_chat_test.dart`):** Added an optional backward-compatible `locked` boolean flag on `ChatSessionRecord` (omitted when `false`, validated in `Repo.validate()` and `firestore.rules`, and synced across devices via Cloud Firestore) plus a **Locked chats** folder in *Conversations* gated by Lunera's existing `Lock.instance.authBio()` / `askPin()` (requiring an active App PIN before locking). Locked conversations are excluded from default page entry, regular conversation lists, and unauthenticated search, display a subtle lock indicator in the header while open, support one-tap *Lock again*, and automatically relock whenever Chatroom is closed or the app moves to the background (`paused`/`hidden`) without interrupting biometric prompts or photo pickers.

## [3.0.19] - 2026-12-10

### Added
- **Interactive Chatroom Formatting & Controls (`lib/companion_chat_controller.dart`, `lib/ui/sanctuary/companion_chat_page.dart`, `lib/l10n_id.dart`, `test/companion_chat_test.dart`):** Upgraded the existing Chatroom experience with lightweight, dependency-free Markdown rendering on companion replies (**bold**, *italic*, ~~strikethrough~~, `inline code`, fenced code blocks with copy action, headings, bullet/numbered lists, blockquotes, and dividers), an interactive **Stop Generating** button during streaming that cleanly preserves any partial reply, one-tap **Copy** (with check feedback) and **Regenerate** actions on replies, inline **Edit & Resend** on the latest user message (reloading any attached photos and refreshing the session title when editing the first turn), and a floating **Scroll to bottom** button that also pauses forced auto-scroll while reading earlier messages.
- **Auto-Save Chat Drafts, Offline History Search & Rename, Save-to-Journal (Keep Chat) & Per-Bubble Save (`lib/companion_chat.dart`, `lib/ui/sanctuary/companion_chat_page.dart`, `lib/l10n_id.dart`, `test/companion_chat_test.dart`):** Added per-account debounced & dispose-flushed local draft persistence (automatically wiped on sign-out via `CompanionChatStore.clearLocal`), added an offline search bar, `X/30` capacity indicator, inline **Rename**, and non-destructive **Summarize to Journal** action inside the *Conversations* sheet, and added a compact per-bubble save menu (`Remember this` → editable Companion Memory item, and `Save to Journal` → editable direct Journal note) while preserving all existing delete-with-summary flows.
- **Journal Photos & Chatroom-to-Journal Photo Bridge (`lib/journal_media.dart`, `lib/models.dart`, `lib/repo.dart`, `firestore.rules`, `lib/ui/journal.dart`, `lib/ui/sanctuary/companion_chat_page.dart`, `lib/ui/auth.dart`, `lib/l10n_id.dart`, `test/repo_test.dart`, `test/companion_chat_test.dart`):** Extended `JournalEntry` with optional backward-compatible `photoIds` (up to 4 EXIF-stripped JPEG photos stored offline-first in `JournalMediaStore` and synced under `users/{uid}/journalMedia/{docId}` with strict `firestore.rules` & `Repo.validate()` checks and full cleanup on entry deletion or sign-out); added a **Photos** filter chip, thumbnail previews with tap-to-zoom lightbox, and Gallery/Camera picker (wrapped in `Lock.instance.suppressLockDuring`) in `JournalView` & `JournalSheet`; and bridged selectable Chatroom photos into `_JournalSummaryPreviewSheet` so photos are copied to independent `journalMedia` IDs before any chat deletion.

### Changed
- **Resilient Cross-Generation Fallback, Fail-Fast Timeouts & Softer Chatroom Error Copy (`lib/companion_chat.dart`, `lib/companion_chat_controller.dart`, `lib/ui/sanctuary/companion_chat_page.dart`, `lib/l10n_id.dart`, `cloudflare/lunera-chat-proxy/worker.js`, `test/companion_chat_test.dart`):** Expanded `shouldFallbackForError()` to detect timeouts, `502`/`504` gateway errors, `DEADLINE_EXCEEDED`, and high-demand bursts; added fail-fast first-token timeouts (`15s` text / `22s` photo on early attempts, `28s` on final attempt) across a deduplicated cross-generation fallback chain (`primary → fallback → gemini-2.5-flash → gemini-2.5-flash-lite`); added header-only `18s` upstream timeout and one-time `503` retry (`900ms` pause) in the Cloudflare Worker proxy; and hid raw technical error details from the Chatroom UI while softening all English/Indonesian error banners into warm, human phrasing.

## [3.0.18] - 2026-12-09

### Added
- **Silhouette & Styling Guide & Movement Coach Bridge (`lib/body_styling.dart`, `lib/ui/body.dart`, `lib/l10n_id.dart`, `test/body_styling_test.dart`):** Added a compact, non-judgmental *Silhouette & Styling Guide* banner below *Estimated Clothing Fit* that opens a full bottom sheet featuring a minimalist `CustomPainter` silhouette diagram, automatic fashion silhouette detection (*Soft Inverted Triangle*, *Balanced Hourglass*, *Soft Pear / Triangle*, *Balanced Rectangle*), optional proportion tags (*Petite / Tall*, *Short / Long torso*, high-hip & sleeve/neck fit notes), live **Soft / Feminine** vs **Structured / Masculine** toggle (defaulting gently to active therapies), tailored *Tops & Necklines*, *Bottoms & Waist*, and *Balance & Fit* guidance, *Flattering Cuts* vs *Less Balanced* quick lists, and a one-tap bridge card to the matching **Movement Coach** routine—strictly personal with zero external population scores.
- **Complete 20-Field Tailor-Grade Body Measurements, Baseline Deltas & Copy Size Card (`lib/models.dart`, `lib/repo.dart`, `firestore.rules`, `lib/ui/body.dart`, `lib/l10n_id.dart`):** Expanded `BodyMeasurement` with 8 optional tailoring measurements (*High Hip*, *Neck*, *Upper Arm*, *Wrist*, *Arm / Sleeve Length*, *Torso Length*, *Outseam*, and *Ankle*) organized cleanly into Core, Lower Body, General, and expandable *More Tailoring Measures* sections with inline `Shoulder` straight-width guidance and an in-sheet *How to Measure Accurately* (`?`) reference sheet. Added subtle first-log baseline delta indicators (`+` / `-`, unit-conversion aware) on *Latest Measurements* chips and a one-tap **Copy Card** button for shopping/tailoring (strictly excluding private notes and weight). Preserved 100% backward compatibility with legacy backups (omitting null new keys in `toMap()`), tightened `Repo.validate()` numeric range checks, and updated Cloud Firestore `isValidMeasurement` rules accordingly.

## [3.0.17] - 2026-12-07

### Security
- **Hardened Cloud Firestore Security Rules & Email-Only Authentication (`firestore.rules`, `firebase.json`, `lib/ui/auth.dart`, `lib/ui/profile_page.dart`, `lib/l10n_id.dart`):** Closed public unauthenticated reads/writes on `/usernames/{name}` to eliminate email PII exposure and account enumeration, switched login and password reset to Email + Password (keeping username strictly as profile display name), replaced the wildcard `/users/{uid}/{document=**}` rule with explicit per-collection schema, type, and size-limited rules, and wired `firestore.rules` into `firebase.json`.
- **Tamper-Resistant Monotonic PIN Lockout, Keystore-Reset Recovery & App-Switcher Privacy Veil (`lib/lock.dart`, `lib/ui/lock_screen.dart`, `lib/ui/profile_page.dart`, `android/app/src/main/kotlin/com/example/ritme/MainActivity.kt`):** Backed PIN lockout timers with native Android `SystemClock.elapsedRealtime()` monotonic clock and awaited persistence via `verifyAsync()` so forward wall-clock jumps or rapid force-kills cannot bypass brute-force lockout; fixed fail-open Cloud PIN bypass when local Keystore secrets are reset (`cloudUpdated >= localUpdated` when hash is missing); added a live Firestore security snapshot listener so offline login windows cannot evade Cloud PIN; auto-enabled Privacy Shield (`FLAG_SECURE`) on PIN setup and added a lifecycle privacy veil on `inactive`/`paused` to hide health screens in Recents/App Switcher; narrowed `suppressLockDuring` on profile photo picking to only wrap the external picker (not `ProfilePhotoCropPage`); and ensured "Forgot PIN?" signs out of Firebase Auth before clearing local lock secrets.
- **Complete Sign-Out Data Wipe & Cross-Account Isolation (`lib/ui/auth.dart`, `lib/companion_chat.dart`, `lib/companion_chat_controller.dart`, `lib/workout_coach.dart`, `lib/widget_sync.dart`, `lib/notifications.dart`, `lib/ui/moments_page.dart`):** Fixed `signOutAll()` to sign out of Firebase Auth first, purge all previously uncleaned local stores (`CompanionChatStore`, `CompanionChatMediaStore` + RAM cache, `CompanionProfileStore`, `WorkoutController`, `WorkoutSessionDraft`, rendered widget PNG, `_momentPhotoCache`, pending route notifiers, and unscoped reminder/companion/guide keys), invalidate any in-flight Chatroom stream via session epoch, and call `FirebaseFirestore.instance.terminate()` before `clearPersistence()` so offline SQLite cache is genuinely cleared.
- **Android Manifest, Auto Backup, Widget & Notification Privacy Hardening (`android/app/src/main/AndroidManifest.xml`, `android/app/src/main/res/xml/backup_rules.xml`, `android/app/src/main/res/xml/data_extraction_rules.xml`, `lib/widget_sync.dart`, `lib/notifications.dart`):** Disabled `android:allowBackup` and `android:usesCleartextTraffic`, restricted `HomeWidgetBackgroundReceiver` to `android:exported="false"` (and gated widget background actions on `widget_hidden`), wiped sensitive widget prefs and chart PNG files when `widgetHide` is enabled, added `NotificationVisibility.private` across notification channels, and automatically invalidated/re-masked snoozed dose and trough lab alerts when `discreetNotify` changes.
- **Backup/Import Validation, Off-Thread Crypto, Media Privacy & Updater/Build Hardening (`lib/repo.dart`, `lib/models.dart`, `lib/history_export.dart`, `lib/backup_crypto.dart`, `lib/ui/backup_dialogs.dart`, `lib/doctor_report.dart`, `lib/moments.dart`, `lib/ui/sanctuary/voice_pitch_page.dart`, `lib/update_checker.dart`, `android/app/build.gradle.kts`, `cloudflare/lunera-chat-proxy/worker.js`):** Blocked Firestore subcollection path injection in dose history import, tightened `Repo.validate()` (rejecting stringified numbers, invalid base64, traversal IDs, and malformed `$ts` maps) with per-doc resilience in `_watch()`, enforced 25 MB / 50,000-record import caps and bounded image-processing concurrency, moved backup PBKDF2/AES-GCM off the UI thread and set encrypted backup (`.enc.json`) as the default export mode, stripped EXIF/GPS from all Moment photos and deleted temporary `image_picker` cache files, paused `VoicePitchPage` mic streams when backgrounded, escaped Markdown/HTML injection in doctor reports and leading-whitespace CSV formulas, removed the legacy `hyenavia/lunera` updater fallback while pinning official `valynlove/lunera` HTTPS URLs and replacing Windows `cmd /c start` with `rundll32`, failed closed on release builds missing a signing keystore, and tightened Cloudflare chat proxy input sanitization.

## [3.0.16] - 2026-12-07

### Added
- **Unified Distilled Attach Sheet (`+`), Multi-Photo (up to 4) & On-Device Lunera Context (`lib/companion_context.dart`, `lib/companion_chat.dart`, `lib/companion_chat_controller.dart`, `lib/ui/sanctuary/companion_chat_page.dart`, `lib/repo.dart`, `lib/l10n_id.dart`, `test/companion_chat_test.dart`):** Replaced the single-photo composer button with a compact `+` Attach sheet featuring a quiet hairline list: attach up to **4 photos** per message (rendered in a responsive 2-column grid with lightbox preview, backward-compatible `imageIds` + legacy `imageId` serialization, and validated in `Repo.validate()`) alongside **8 optional on-device Lunera context categories** (*Mood & Check-in*, *Today's Routine*, *Workout & Movement*, *Voice Practice*, *Journey & Milestones*, plus collapsible *Care & Tracking* for *Supplies & Stock*, *Body & Sizes*, and *Hormone Rhythm & Labs*) built 100% locally with a verbatim *Preview shared summary* drawer before sending—strictly excluding raw journal entries, medication names/doses in routine status, and private notes, and scoped strictly to the single attached message.

### Changed
- **Warm Discreet Chatroom Copy (`lib/ui/sanctuary/companion_chat_page.dart`, `lib/companion_chat_controller.dart`, `lib/l10n_id.dart`):** Removed technical "AI" and "Gemini" wording across visible Chatroom copy, privacy banners, personality descriptions, and service errors in both English and Indonesian to preserve Lunera's calm, human personal-sanctuary voice.

## [3.0.15] - 2026-12-07

### Fixed
- **Prevented Mid-Sentence Cutoff in Chatroom Replies (`lib/companion_chat.dart`, `cloudflare/lunera-chat-proxy/worker.js`, `test/companion_chat_test.dart`):** Raised `maxOutputTokens` to `8192` across both `FirebaseCompanionAiBackend` and `ProxyCompanionAiBackend` (and Cloudflare Worker `MAX_OUTPUT_TOKENS`), increased stored `ChatSessionRecord.maxMessageChars` from `4000` to `12000`, and added model-aware lightweight `thinkingConfig` (`ThinkingLevel.low` for Gemini 3.x/4.x, `thinkingBudget: 512` for Gemini 2.5, with automatic HTTP 400 fallback in the proxy) so internal thinking tokens no longer exhaust the visible reply budget mid-sentence.

## [3.0.14] - 2026-12-07

### Added
- **5 Bilingual Companion Personality Presets & Live Sample Preview (`lib/companion_chat.dart`, `lib/ui/sanctuary/companion_chat_page.dart`, `lib/l10n_id.dart`, `test/companion_chat_test.dart`):** Expanded *Companion Profile & Personality* with 5 distinct presets (*Casual & Friendly* as the new default, *Warm & Gentle*, *Playful & Witty*, *Thoughtful & Deep*, and *Calm & Direct*) complete with a live bilingual (EN/ID) sample reply preview and doubled custom personality instruction capacity (`300` → `600` characters) while preserving 100% backward compatibility with existing backups and Firestore profiles.

### Changed
- **Natural Gemini-Like Conversational Flow & Roomier Generation Limits (`lib/companion_chat.dart`, `lib/companion_chat_controller.dart`, `cloudflare/lunera-chat-proxy/worker.js`):** Removed stiff counselor/scripted constraints and early closeness distance in `systemPromptFor`, added explicit bilingual ID/EN/mixed conversational fluency with app-language fallback (`L10n.code`), raised per-personality sampling `temperature` (`0.85`–`1.0`), and increased `maxOutputTokens` from `1024` to `2048` across both app backends and the Cloudflare proxy worker.
- **Direct One-Tap Memory Auto-Save on Scan (`lib/ui/sanctuary/companion_chat_page.dart`, `lib/l10n_id.dart`):** Updated *Scan & save* (*Rangkum & simpan*) to persist newly extracted non-medical memories directly into *Saved Memories* highlighted with a **New / Baru** badge so users no longer need to approve each item one by one and can remove any unwanted item with a single tap.

## [3.0.13] - 2026-12-07

### Added
- **Syringe & Needle Dead-Space Types & Auto-Presets (`lib/models.dart`, `lib/repo.dart`, `lib/ui/supplies.dart`, `lib/ui/sheets.dart`, `lib/ui/guided_injection.dart`, `lib/l10n_id.dart`, `test/models_test.dart`, `test/repo_test.dart`):** Added optional syringe (`standard`, `low_dead_space`, `fixed_needle`) and needle (`standard`, `low_dead_space`) dead-space classifications on equipment supplies with full backward-compatible JSON serialization and backup validation; replaced the manual dead-space input in injection logging/editing with one-tap `DeadSpacePreset` chips (*Standard 92 µL*, *LDS syringe 59 µL*, *LDS needle 17 µL*, *Fixed needle 3 µL*, *None*, and *Custom µL*) that auto-select the lowest matching preset from chosen syringe/needle supplies (and last injection history); and included dead-space loss (µL → mL) in medication vial stock deductions across both `DoseSheet` and `CalmInjectionSheet`.

## [3.0.12] - 2026-12-04

### Changed
- **Restored Body & Sizes Shortcut & Minimalist Adaptive More Hub (`lib/ui/more.dart`, `lib/l10n_id.dart`):** Restored direct access to *Body & Sizes* (`BodyPage`) at the top of the **More** hub, redesigned the phone layout into a streamlined grouped hairline list with a single-row *Quick Access* strip (*Journal*, *History*, *Backup*) and compact *Sync & Lock* status bar, and refined tablets & desktops into a compact 2×4 studio Bento grid.

## [3.0.11] - 2026-12-04

### Changed
- **Discreet Personal Sanctuary Identity & Deep Twilight Lavender Alignment (`DESIGN.md`, `README.md`, `lib/ui/about_sheet.dart`, `lib/theme.dart`, `lib/l10n_id.dart`, `web/manifest.json`, `web/index.html`, `docs/index.html`, `docs/script.js`, `docs/changelog/`):** Updated Lunera's surface brand identity to a **Private Personal Wellness & Daily Rhythm Sanctuary** unified under **Deep Twilight Lavender**, keeping link previews (OpenGraph/Twitter), web metadata, landing page hero/footer, and the in-app *About* sheet discreet and safe in any environment while retaining clear clinical & pharmacokinetic capabilities in detail sections and inside the app.

## [3.0.10] - 2026-12-04

### Added
- **Unified Adaptive Companion, Profile & Cross-Session Memory (`lib/companion_chat.dart`, `lib/companion_chat_controller.dart`, `lib/ui/sanctuary/companion_chat_page.dart`, `lib/repo.dart`, `test/companion_chat_test.dart`):** Unified the separate *Listen & Vent* and *Casual Chat* modes into one seamless adaptive companion that naturally reads each message's tone, grows organically with the shared Companion Closeness Level (1–5), and adds a *Companion Profile & Memory* sheet (nickname, conversational style, custom notes, manual memory management, and AI-suggested non-medical memory extraction with explicit user approval), stored offline-first and synced via `users/{uid}/companionProfile/main` with validated JSON backup/restore support.
- **Typing Dots Send Loader (`lib/ui/loaders.dart`, `lib/ui/sanctuary/companion_chat_page.dart`):** Added `LuneraTypingDots` (3 staggered pulsing dots honoring reduced-motion settings) to replace the cramped spinner on the Chatroom send button with a lively Obsidian-bordered active sending state.

### Changed
- **v3.0 Chatroom Branding (`lib/ui/home.dart`, `lib/ui/more.dart`, `lib/ui/sanctuary/sanctuary_page.dart`, `lib/ui/ambient_companion.dart`, `lib/ui/sanctuary/companion_chat_page.dart`, `lib/notifications.dart`, `lib/l10n_id.dart`):** Replaced legacy *Moonlight Chat* labels with quiet v3.0 *Chatroom* / *Ruang Obrolan* naming and grounded closeness labels across Home, More, Calm Space, Ambient Companion, and reply notifications, preserving full backward compatibility with existing chat histories and backups.

### Fixed
- **Impeller Small-Arc Rendering on `LuneraProgressRing` (`lib/ui/loaders.dart`):** Switched single-color arcs in `_RingPainter` from `SweepGradient` to a direct solid stroke so compact button rings render cleanly on Android Impeller instead of collapsing to a single dot.

## [3.0.9] - 2026-12-04

### Added
- **Cross-Device Photo Sharing in Moonlight Chat (`lib/companion_chat.dart`, `lib/ui/sanctuary/companion_chat_page.dart`, `lib/repo.dart`, `cloudflare/lunera-chat-proxy/worker.js`):** Added camera and gallery photo attachments (wrapped in `Lock.instance.suppressLockDuring`) with off-thread JPEG compression, orientation baking, automatic EXIF/GPS stripping, supportive non-judgmental vision guardrails, tap-to-zoom viewer, private cross-device sync in `users/{uid}/companionChatMedia/{imageId}` (auto-deleted when a chat session is deleted), and an increased 2 MB validated payload ceiling on the Cloudflare Worker proxy.
- **Summarize Chat to Journal & Enter-to-Send Toggle (`lib/companion_chat.dart`, `lib/ui/sanctuary/companion_chat_page.dart`):** Added a *Summarize to Journal & Delete* option when deleting conversations—generating an editable reflection & mood preview (with offline local fallback) that saves to Journal before deleting the chat—plus a persisted *Press Enter to send* toggle (default OFF to avoid accidental sends; `Shift+Enter` for newline on hardware keyboards).
- **App-Level Chat Streaming & Discreet Reply Notifications (`lib/companion_chat_controller.dart`, `lib/notifications.dart`, `lib/ui/shell.dart`):** Moved active chat streaming out of page state into an app-level `CompanionChatController` so replies finish and save even if the user leaves Moonlight Chat or minimizes the app, surfacing a tap-to-open in-app banner and a dedicated `companion_chat` local notification channel that respects lockscreen privacy modes (`off`, `wellness`, `minimal`).
- **Custom Hydration Times, Daily Check-In Reminder & Interactive Notification Actions (`lib/notifications.dart`, `lib/ui/settings_page.dart`, `lib/ui/shell.dart`, `lib/ui/daily_checkin_sheet.dart`):** Added customizable daily hydration reminder times (up to 8 custom `HH:mm` slots), an optional discreet evening Daily Check-In reminder, tap-to-open navigation for Hydration, Workout, and Daily Check-In alerts, and quick notification actions (`+1 Cup` for Hydration; `Start` & `Rest today` for Movement Coach).

### Changed
- **Balanced Tablet & Portrait Layouts for More Hub & Profile (`lib/ui/more.dart`, `lib/ui/profile_page.dart`):** Eliminated bottom/side dead space on wide tablets by pairing the Profile card with live *Privacy & Backup* and *Quick Access* cards in the left column and expanding the right-hand studio bento to a 3×2 grid (*Calm Space*, *Moonlight Chat*, *Movement Coach*, *Journey Timeline*, *Lunera Moments*, *Smart Consultation Prep*) above *Care & HRT Guides*; upgraded *Profile* to a `GlassHeroCard` identity + journey stats card paired with an *Identity & Account* form and *Account Privacy & Backup* shortcuts in a responsive two-column layout on landscape tablets and stacked cleanly on phones/portrait.
- **Refined Obsidian Smoked Glass Loading UI (`lib/ui/loaders.dart`, `lib/ui/sanctuary/companion_chat_page.dart`, `lib/ui/journey_timeline_page.dart`, `lib/ui/data_page.dart`, `lib/ui/profile_page.dart`, `lib/ui/settings_page.dart`):** Replaced generic Material spinners with `AiShimmerIndicator` (*AI Shimmer*) for Moonlight Chat waiting bubbles, `LuneraChatSkeleton` / `LuneraTimelineSkeleton` (*Skeleton*) to prevent layout jumps, `LuneraProgressBar` (*Progress Bar*) for photo prep and background cloud sync, `LuneraProgressRing` (*Progress Ring*) for compact actions, and `LuneraShapeMorph` (*Shape Morph*) for photo editor preparation.

### Fixed
- **Non-Dose Notification Reliability (`lib/notifications.dart`):** Fixed Hydration and Movement Coach reminders silently expiring after 7/14 days by rolling them forward automatically in `notifySyncProvider` (including language and discreet-mode refreshes), upgraded `hydration`, `workout_coach`, and `daily_checkin` channels to `Importance.high`, and scoped dose re-sync active-notification cleanup exclusively to the `doses` channel so non-dose alerts stay visible.

## [3.0.8] - 2026-12-04

### Added
- **Cloudflare Worker Chat Proxy (`cloudflare/lunera-chat-proxy/worker.js`, `lib/companion_chat.dart`, `test/companion_chat_test.dart`):** Added a zero-dependency Cloudflare Worker proxy that verifies Firebase Auth RS256 ID tokens against Google JWKS, enforces an allowed Gemini model list, keeps `GEMINI_API_KEY` encrypted server-side, and streams SSE replies directly to `ProxyCompanionAiBackend` (configured dynamically via Firebase Remote Config `companion_ai_proxy_url` with automatic thought-part filtering and fallback to `gemini-3.5-flash-lite`) so sideloaded GitHub Release APKs, Web, and Desktop work permanently without Play Integrity / App Check restrictions.

## [3.0.7] - 2026-12-04

### Fixed
- **In-App Version Metadata (`lib/update_checker.dart`, `lib/ui/app_changelog.dart`):** Synchronized the in-app version and update checker with the published release, preventing v3.0.6 from being shown as an available update when it is already installed.

## [3.0.6] - 2026-12-04

### Fixed
- **Android Release Build (`android/settings.gradle.kts`):** Upgraded the Kotlin Gradle plugin to 2.4.0 to match the Kotlin metadata version used by the Firebase Auth Android dependency and unblock release APK compilation.

## [3.0.5] - 2026-12-04

### Fixed
- **Gemini 3.x Response Parsing (`pubspec.yaml`, `lib/companion_chat.dart`, `lib/ui/sanctuary/companion_chat_page.dart`):** Upgraded FlutterFire dependencies (`firebase_core ^5.2.0`, `firebase_ai ^5.2.0`, `firebase_auth ^7.1.0`, `cloud_firestore ^7.2.0`, `firebase_remote_config ^7.1.0`) to natively support Gemini 3.x thinking parts and `thoughtSignature` responses (fixing `Unhandled format for Part` failures from `firebase_ai 2.3.0`), expanded automatic fallback detection, and added concise technical error details under the chat error banner.

### Changed
- **Concise Indonesian Chat Title (`lib/l10n_id.dart`):** Updated the Indonesian title for *Moonlight Chat* to *Ruang Obrolan* so it displays cleanly in the app header without ellipsis truncation.

## [3.0.4] - 2026-12-04

### Added
- **Moonlight Chat via Firebase AI Logic (`lib/companion_chat.dart`, `lib/ui/sanctuary/companion_chat_page.dart`, `lib/repo.dart`, `test/companion_chat_test.dart`):** Added an empathetic, bilingual (automatic ID/EN) companion chatbot powered by `firebase_ai` (Gemini Developer API Free Tier) with two selectable modes (*Listen & Vent* and *Casual Chat*), streaming responses, Firebase Remote Config model management (`gemini-3.8-flash` primary with automatic fallback to `gemini-3.5-flash-lite` on quota/rate-limit errors), one-time privacy notice (never auto-sharing medical/dose logs), offline-first local history, Cloud Firestore sync (`users/{uid}/companionChats`), and validated JSON backup/restore compatibility.

### Changed
- **Decluttered Home Header & 2-Column *Your Space* Grid (`lib/ui/home.dart`, `lib/ui/sanctuary/sanctuary_page.dart`, `lib/ui/ambient_companion.dart`, `lib/l10n_id.dart`):** Simplified the Home top bar by moving `+ Add` out of the header to sit beside *Today's rhythm*, grouped *Moonlight Chat* and *Mood Check-in* into a breathable 2-column *Your space* shortcut grid while retaining the Workout FAB, and added quick *Moonlight Chat* entry points in *Calm Space* (Sanctuary) and the *Ambient Companion* card.

## [3.0.3] - 2026-12-03

### Changed
- **Obsidian Smoked Glass Update Dialog & Short Release Summary (`lib/update_checker.dart`, `lib/l10n_id.dart`):** Replaced the legacy Arcane Astral update popup with an Obsidian Smoked Glass modal (`BackdropFilter`, `GlassRimBorderPainter`, Cloud White primary CTA) and an automatic Markdown release-notes summarizer (`summarizeReleaseNotes`) that surfaces up to 3 concise highlights plus a link to full release notes.

### Fixed
- **Smooth 60/120fps Scrolling on Glass Cards (`lib/theme.dart`):** Removed per-card `BackdropFilter` GPU blur passes from scrolling `AppCard` and `GlassHeroCard` surfaces inside `ListView`s while preserving their semi-transparent smoked-glass gradients, thin specular hairline rims, and static background grain, keeping real-time `BackdropFilter` selectively on floating `glassAppBar` chrome and stationary modal dialogs.

## [3.0.2] - 2026-12-03

### Added
- **True Glassmorphism & Subtle Non-Blocking Background Grain (`lib/theme.dart`, `docs/index.html`, `docs/style.css`):** Upgraded `AppCard`, `GlassHeroCard`, `glassAppBar`, `PillTabs`, and landing page panels with true semi-transparent smoked glass, blurred backdrops (`BackdropFilter` / `backdrop-filter`), crisp thin specular hairline borders, high WCAG AA text contrast, and a subtle low-opacity background film grain layer frozen behind foreground content (`IgnorePointer` / `pointer-events: none`).

### Changed
- **Glassy Levels Chart Redesign (`lib/ui/levels.dart`, `lib/ui/levels/level_panel.dart`, `lib/ui/levels/levels_page.dart`):** Upgraded hormone overview cards with luminous glowing gradient sparklines and endpoint indicators, and redesigned the full `LevelPanel` with a 3-up smoked-glass KPI strip (`Est. now`, `Window peak`, `Window trough`), recessed dark-glass chart canvas, glowing spline curve, mint target bounds, `NOW` indicator label, interactive frosted-glass scrubbing tooltip & crosshair, and sleek glass toggle pills.
- **Minimalist Grouped Settings Hub (`lib/ui/settings_page.dart`):** Replaced the crowded 5-tab / 9-section Settings wall with a calm top Account & Cloud Sync status card and 4 minimalist groups (*Therapy & Reminders*, *Privacy & Data*, *App & Widgets*, *About*), moving hormone unit chips, notification controls, backup actions, widget preferences, and sample data into clean progressive-disclosure bottom sheets with inline `EN | ID` language switching.
- **Responsive Mobile Landing Page Polish (`docs/index.html`, `docs/style.css`, `docs/script.js`):** Fixed cramped phone layouts (`<= 680px`) with a clean mobile capsule header (moving version/changelog into the menu drawer), balanced mobile hero typography and full-width CTAs, simplified Studio chrome (removing duplicate logo bar and tightening nested padding), compact 3-column metric readouts, stacked ledger rows, and contained background glows.

### Fixed
- **Release Build Notification Sound & R8 Shrinker Compatibility (`android/app/src/main/res/raw/keep.xml`, `android/app/proguard-rules.pro`, `android/app/build.gradle.kts`, `lib/notifications.dart`, `lib/ui/settings_page.dart`):** Added `res/raw/keep.xml` (`tools:keep="@raw/lunera_chime"`) so Android's release resource shrinker no longer strips `lunera_chime.wav` (which previously caused `invalid_sound` failures on test and scheduled notifications in release APKs), added `flutter_local_notifications` + Gson `TypeToken` ProGuard/R8 rules for reliable background alarm deserialization, hardened `AppNotifier.init()` with a local-offset timezone fallback, and surfaced explicit success/error SnackBar feedback on *Send test notification*.

## [3.0.1] - 2026-12-03

### Changed
- **Bloom Unfold Splash Animation & Official Wordmark Sheen (`lib/ui/splash.dart`, `assets/images/lunera_mark_top.png`, `assets/images/lunera_mark_bottom.png`, `android/app/src/main/res/`):** Split Lunera's official twin-petal emblem into pixel-exact bottom wave and top petal layers for a short staggered Bloom Unfold entrance (~1.35s) paired with a single lavender-to-sky luminous sheen sweep across the official Cloud White wordmark (`lunera_wordmark.png`), honoring `Reduce Motion` and unifying Android 12+ native launch splash icons onto the circular safe-zone `@drawable/splash_icon`.
- **Audible Notification Ringtone (`android/app/src/main/res/raw/lunera_chime.wav`):** Replaced the quiet 1.60s chime with **Luminous Bloom** (a single minimalist ~4.30s two-phrase F Major 9 celesta & glass marimba reminder tuned to smartphone speaker clarity at 700Hz–2.8kHz, -0.5 dBFS peak / -11.8 dBFS RMS, zero clipping) while preserving the `doses` notification channel (`Importance.max`).

## [3.0.0] - 2026-12-03

### Added
- **Obsidian Graphite Smoked Glass Design System (`lib/theme.dart`, `lib/main.dart`, `lib/ui/shell.dart`, `DESIGN.md`):** Established a unified single dark identity (`#0C0D12` to `#1E212E` neutral obsidian ramp, off-white `#F2F1F7` primary CTAs and active pills with `#0E1017` dark ink, and restrained Soft Lavender `#B8A9E5` accents verified to WCAG AA contrast), single-family **Manrope** typography, selective smoked glass (`AppCard(solid: false/true)`, `GlassHeroCard`, double-rim `GlassRimBorderPainter`, static `RepaintBoundary` `appBackdrop`), lightweight GPU-composited `CalmReveal` entrances, `_SmoothTabStack` tab transitions (`180ms`), floating dock sliding active pill, and a collapsible floating glass desktop sidebar.
- **Interactive Web Changelog Archive (`docs/changelog/`, `tool/build_web_changelog.py`):** Added a standalone Obsidian Dark bilingual release archive page (`docs/changelog/`) generated directly from `CHANGELOG.md` and `lib/ui/app_changelog.dart`, featuring instant search, era (`v3.x` / `v2.x` / `v1.x`) and change-type filters, Major & Minor highlights mode, milestone jump buttons, and offline `file://` compatibility.

### Changed
- **Minimalist Home, DoseCard & More Hub Recreation (`lib/ui/home.dart`, `lib/ui/home/dose_card.dart`, `lib/ui/more.dart`, `lib/ui/settings_page.dart`, `lib/ui/splash.dart`):** Redesigned `DoseCard` into a smoked-glass cycle spotlight with a smooth animated progress arc, a single off-white primary CTA, and a clean overflow menu (`...`) consolidating secondary actions; removed the overlapping Workout FAB on `HomePage` and streamlined header controls; rebuilt `MorePage` with a clean profile metrics card, 2x2 minimalist feature bento (*Calm Space*, *Insights & Patterns*, *Site Rotation & Health*, *Body & Changes*), and uniform monochrome hairline rows; simplified `SettingsPage` and `SplashPage` to the single Obsidian Dark theme.
- **Brand Assets & Calm Space Copy (`assets/images/`, `lib/ui/`, `lib/l10n_id.dart`):** Replaced legacy celestial artwork with clean Lunera mark, wordmark, sprout empty-state art, soft double-ring `UserAvatar`, 20 refreshed regular companion sprites, and 16 refreshed sporty coach sprites; softened legacy UI labels to *Calm Space* / *Ruang Tenang*, *Gentle Breath* / *Napas Tenang*, and *Warm Lantern* / *Lentera Tenang* with zero changes to routes, storage keys, or backup formats.
- **Android Adaptive Launcher Icon & Dark-Only Home Screen Widgets (`android/app/src/main/res/`, `ScheduleWidget.kt`, `lib/widget_sync.dart`):** Generated a clean transparent safe-zone Android Adaptive Launcher Icon (`ic_launcher_foreground.png` + `ic_launcher_background.xml`) and legacy mipmap icons across all 5 densities, replaced all 14 companion and 4 coach widget drawables, and locked cold-launch splash plus all 5 home screen widgets to Obsidian Graphite Smoked Glass.
- **Landing Page Ground-Up Recreation (`docs/index.html`, `docs/style.css`, `docs/script.js`):** Rebuilt the GitHub Pages showcase from scratch in Obsidian Smoked Glass with a quiet floating capsule header (sliding glass nav pill), an interactive **Lunera Studio Window** featuring a collapsible V5 sidebar, 4 live product views (*Today*, *Hormone Curve* 7-day Estradiol calibrator, *Site Rotation*, *Calm Space*), `pg/mL` & `pmol/L` unit switching, a live Discreet privacy mask toggle, 3 asymmetric deep-dive sections, 5 obsidian Android widget previews, a privacy specification ledger, EN/ID bilingual switching, and `prefers-reduced-transparency` / `prefers-reduced-motion` / `forced-colors` support.

## [2.3.3] - 2026-11-30

### Added
- **Lunera Moments Cloud Sync (`lib/moments.dart`, `lib/repo.dart`):** Added real-time Cloud Firestore synchronization (`users/{uid}/moments/{id}`) for signed-in accounts, with automatic one-time migration of existing local moments so entries appear across devices while retaining offline-first support.
- **Save Moment Photo to Gallery (`lib/ui/moments_page.dart`, `android/app/src/main/kotlin/com/example/ritme/MainActivity.kt`):** Added a manual **Save to Gallery** action in the fullscreen moment viewer and card menu (saving to `Pictures/Lunera` via Android `MediaStore`, with share/download fallback on other platforms).

### Changed
- **Moment Photo Compression & Cloud Backup Handling (`lib/moments.dart`, `lib/repo.dart`, `lib/ui/moments_page.dart`):** Automatically compresses oversized photos to JPEG within Firestore's document size budget (`kMaxMomentPhotoChars`), updated the empty-state privacy copy to reflect private account sync, and excluded live-synced Moments from single-document Cloud Backups (`saveBackup`) to stay within the 900 KB limit.

## [2.3.2] - 2026-11-29

### Added
- **NHS & ACSM Warm-up & Cool-down Phases (`lib/workout_catalog.dart`, `lib/models.dart`, `lib/ui/sanctuary/workout_page.dart`, `lib/ui/sanctuary/workout_session_page.dart`):** Added structured dynamic warm-up and static cool-down phases to preset programs and optionally to Custom Routines (with editable warm-up/cool-down exercises), featuring `Light`, `Basic`, and `Advanced` duration tiers that automatically follow the main workout level (`Gentle`, `Steady`, `Active`) with manual override support.
- **Movement Transition Rests (`lib/ui/sanctuary/workout_session_page.dart`):** Added automatic phase-calibrated rest countdowns between exercises with a *"Next up"* preview and *"Start next"* skip control.
- **Unilateral & Alternating Side Support (`lib/workout_catalog.dart`, `lib/ui/sanctuary/workout_session_page.dart`):** Added `SideMode` (`bilateral`, `alternating`, `unilateral`) to `ExerciseSpec` so unilateral movements guide full sets on one side first (with a Right/Left swap option and a 15-second side-switch rest) before completing the opposite side and advancing.
- **Workout Pose Silhouette & Biomechanical Fixes (`lib/ui/sanctuary/workout_pose_painter.dart`):** Upgraded `WorkoutPosePainter` from thin stick figures to proportional capsule silhouettes with head orientation indicators, exercise mat/chair/wall props, curved spine support (Cat-Cow, Child's Pose), directional motion arrows, and corrected joint trajectories across all 19 poses.
- **Quick Workout Access (`lib/ui/home.dart`, `android/app/src/main/kotlin/com/example/ritme/MainActivity.kt`):** Added a floating **Workout** action button on the Home tab and Android launcher long-press app shortcuts (**Start Workout** and **Movement Coach**) routed via `lunera://workout/*`.

## [2.3.1] - 2026-11-29

### Fixed
- **Lab Calibration Bounds Guard (`lib/sim.dart`, `test/sim_test.dart`):** Excluded non-positive and non-finite lab values from `calibration()` and clamped the resulting curve scaling factor to `[0.1, 10.0]` to prevent extreme or inverted curve scaling from invalid inputs.

## [2.3.0] - 2026-11-26

### Added
- **Cycle-Aware Insights & Monthly Calm Reflection (`lib/cycle_insights.dart`, `lib/ui/insights.dart`, `lib/doctor_report.dart`):** Correlates simulated hormone phases (Peak, Mid-cycle, Trough) with journal moods and symptoms, exports phase observations to Consultation Prep and Doctor Reports, and adds a guilt-free **Lunera Monthly Reflection** recap card.
- **Smart Vial & Lab Radar (`lib/models.dart`, `lib/schedule.dart`, `lib/care_alerts.dart`, `lib/notifications.dart`, `lib/ui/supplies.dart`, `lib/ui/levels/levels_page.dart`):** Adds open-vial puncture date & beyond-use-day tracking (default 28 days), syringe hub/dead-space loss dosing math, open-vial CareAlerts & expiry notifications, and custom target bloodwork countdowns.
- **Companion Daily Ritual, Breathing Presets & Voice 30-Day Trend (`lib/ui/daily_checkin_sheet.dart`, `lib/ui/ambient_companion.dart`, `lib/ui/shell.dart`, `lib/ui/sanctuary/starlight_breath_page.dart`, `lib/voice_pitch.dart`, `lib/ui/sanctuary/voice_pitch_page.dart`):** Adds a 60-second Daily Check-in Ritual (mood, hydration, 3 calm breaths), Bond Tier Perks, `StarlightBreathPage` rhythm presets (*Box*, *4-7-8 Sleep*, *Calm Sigh*, *Custom*) with phase-transition haptics, and 30-day voice pitch medians & baseline deltas.
- **Unified Journey Timeline, Travel Shift & Quick Care Card (`lib/ui/journey_timeline_page.dart`, `lib/travel_shift.dart`, `lib/ui/travel_shift_sheet.dart`, `lib/ui/care_card_sheet.dart`, `lib/ui/calendar.dart`, `lib/ui/profile_page.dart`, `lib/ui/consultation_prep_page.dart`, `lib/ui/more.dart`):** Adds a filterable chronological Journey Timeline with earliest-vs-latest lab comparison, a gradual timezone dose-shift calculator, and a 1-tap Quick Clinic Care Card.
- **v2.3.0 Test Suite & Localization (`test/v230_features_test.dart`, `lib/l10n_id.dart`):** Added unit, backward-compatibility backup, and responsive widget tests alongside complete Indonesian translations.

## [2.2.45] - 2026-11-26

### Added
- **Interactive Companion Home Screen Widget (`CompanionWidget.kt`, `widget_companion.xml`, `companion_widget_info.xml`, `lib/widget_sync.dart`):** Added a new 2×2 resizable Android home screen widget featuring Lunera's chibi companion mascot with 14 expressive poses, an interactive `♥` & `💧` badge (tap to log water directly from the home screen), direct mascot poke reactions, **Pat**, and **Chat** background actions.
- **Companion Bond Milestones & Hydration Check-In (`lib/ui/ambient_companion.dart`, `lib/widget_sync.dart`, `lib/l10n_id.dart`):** Connected the `♥` affection counter to in-app `AmbientCompanionCard` interactions with 5 progressive bond tiers (*Stardust Pal* → *Eternal Dusk Soulmate*), added an interactive daily `Water 0/8` micro-tracker chip synced with `CompanionWidget`, and added full Indonesian translations.
- **Home Screen Widgets Gallery & Android Pinning (`lib/ui/settings_page.dart`, `MainActivity.kt`):** Added a **Browse & Pin Widgets** sheet in Settings listing all 5 Lunera widgets with one-tap Android `requestPinAppWidget` support and a **Refresh Widgets** action.
- **Celestial Chime Notification Sound & Persistent Injection Alerts (`android/app/src/main/res/raw/lunera_chime.wav`, `lib/notifications.dart`, `lib/ui/settings_page.dart`):** Added the custom `lunera_chime.wav` ringtone across Lunera notification channels, configured injection reminders as persistent (`ongoing: true`, `autoCancel: false`) with an explicit **✕ Dismiss** action button, and added optional normal daily **Hydration reminders** (`10:00`, `14:00`, `18:00`, `21:00`) in Settings.
- **Companion Widget Unit Tests (`test/companion_widget_test.dart`):** Added unit tests covering `companionBondTier` thresholds and `CompanionWidget` background callback actions (`/pat`, `/poke`, `/talk`).

### Changed
- **Movement Coach Widget Mascot Placement (`android/app/src/main/res/layout/widget_workout.xml`):** Moved the Movement Coach mascot out of the compact top-left corner into the spacious middle-right area alongside the subtitle and enlarged it (`96dp` width, full middle-row height) for clearer visibility.
- **Landing Page Widgets Showcase (`docs/index.html`, `docs/style.css`, `docs/images/companion/`):** Expanded the Widgets showcase section to display all 5 Android widgets including the new **Movement Coach** and **Companion** cards.

### Fixed
- **Dart Analyzer Cleanup (`lib/ui/journal.dart`, `lib/ui/settings_page.dart`):** Wrapped single-statement `if` branches in braces to resolve all remaining `curly_braces_in_flow_control_structures` info lints.

## [2.2.44] - 2026-11-25

### Fixed
- **Android App Launcher Wordmark Icon (`android/app/src/main/res/mipmap-*/ic_launcher*.png`, `android/app/src/main/res/drawable/ic_launcher_background.xml`):** Restored the dedicated **Lunera** wordmark launcher artwork (distinct from the in-app `eternal_dusk_emblem.png` icon) with clean transparent corners on legacy `ic_launcher.png` and seamless full-bleed adaptive foreground/background layers so no black corners appear under Android icon masks.

## [2.2.43] - 2026-11-25

### Changed
- **Celestial Reverie Color Palette (`lib/theme.dart`, `DESIGN.md`):** Updated core design tokens to the **Celestial Reverie** palette (`#170B3D` Midnight Purple, `#351078` Royal Violet, `#7737D9` Cosmic Purple, `#C16AFF` Lavender, `#F3A8F4` Celestial Pink, `#FFE2C8` Starlight Cream) while preserving all existing layouts and WCAG AA contrast ratios.
- **Atmospheric & Profile Artwork Refresh (`assets/images/`):** Replaced `eternal_dusk_bg.jpg`, `eternal_dusk_splash_bg.jpg`, `eternal_dusk_overlay.png`, `eternal_dusk_avatar_frame.png`, and `profile_banner_dusk.jpg` with optimized assets from `new_images` and removed the `assets/images/new_images/` staging directory.

## [2.2.42] - 2026-11-25

### Changed
- **Sidebar & Lock Screen Branding (`lib/theme.dart`, `lib/ui/shell.dart`, `lib/ui/lock_screen.dart`):** Updated `BrandLogo` (desktop sidebar) and the PIN/Biometric `LockScreen` to render `assets/images/lunera_text.png`, and removed the circular border container around `MoonLogo` on `LockScreen` with balanced spacing.
- **Android App Launcher Icons (`android/app/src/main/res/mipmap-*/ic_launcher*.png`, `android/app/src/main/res/drawable/ic_launcher_background.xml`):** Regenerated full-bleed opaque launcher and adaptive foreground icons with a rich twilight violet backdrop so no black corners appear under any device icon mask.

### Fixed
- **Injection Site Rotation Intervals (`lib/ui/site_map.dart`):** Sorted dose logs newest-first inside `getSiteStatuses` and `SiteRotationSheet` so days-since counts and next suggested injection sites reflect the most recent injection rather than Firestore document order.
- **Body & Changes Page Layout (`lib/ui/responsive.dart`):** Set `heightFactor: 1.0` on `AdaptivePageFrame`'s `Align` so `BodyPage`'s bottom action bar no longer expands to fill the screen and collapse the page body.

### Removed
- **HRT Time-Lapse & Unused Legacy Assets (`lib/ui/sanctuary/hrt_timelapse_page.dart`, `test/hrt_timelapse_test.dart`, `assets/images/timelapse/`, `assets/icons/`, `pubspec.yaml`, `lib/l10n_id.dart`):** Removed the deprecated HRT Time-Lapse mini-game and 62 unused legacy icon and image assets to reduce app bundle size.

## [2.2.41] - 2026-11-25

### Changed
- **Wordmark Branding (`assets/images/lunera_text.png`, `docs/images/lunera_text.png`, `lib/ui/splash.dart`, `lib/ui/about_sheet.dart`, `docs/index.html`, `docs/style.css`):** Replaced the landing page header/footer logo + text, the Flutter splash screen wordmark, and the About Lunera showcase wordmark with the `lunera_text.png` calligraphic wordmark image.

## [2.2.40] - 2026-11-25

### Added
- **Design System & Adaptive Layout Primitives (`DESIGN.md`, `lib/ui/responsive.dart`, `test/responsive_layout_test.dart`):** Added `DESIGN.md` and window-first responsive helpers (`WindowSizeClass`, `AdaptivePageFrame`, `AdaptiveGrid`, `AdaptiveSplitView`, `AdaptivePageHeader`) for compact (`< 600dp`), medium (`600–839dp`), and expanded (`>= 840dp`) windows, plus a responsive widget test suite covering phone, tablet, desktop, and `1.6x` text scaling.

### Changed
- **Adaptive Shell & Multi-Device Layouts (`lib/ui/shell.dart`, `lib/theme.dart`, `lib/ui/*.dart`):**
  - Replaced the fixed `680dp` shell wrapper with adaptive navigation chrome: floating bottom bar on phones, collapsed `88dp` navigation rail on tablets/foldables, and a `244dp` persistent sidebar with `Alt+1–5` keyboard shortcuts on desktop/wide windows while preserving active tab state across resizes.
  - Upgraded `showSheet()` and `showOverdueSheet()` to present bottom sheets on compact windows and centered modal dialogs (`maxWidth: 560`) with close buttons on medium/expanded windows.
  - Redesigned `HomePage`, `LevelsPage`, `HormonePage`, `CalendarPage`, `HistoryPage`, `JournalView`, `SuppliesPage`, `MorePage`, `SettingsPage`, `InsightsPage`, `BodyPage`, `GuidesPage`, `ArticlePage`, `ProfilePage`, `MomentsPage`, `ConsultationPrepPage`, and Twilight Sanctuary pages with multi-pane split views, responsive grids, reading width caps, tabular numerals, `48×48dp` interactive targets, hover/focus ergonomics, and `Reduce Motion` support.

## [2.2.39] - 2026-11-25

### Changed
- **Companion Asset Folder Organization (`assets/images/companion/regular/`, `lib/ui/companion_avatar.dart`, `pubspec.yaml`):** Organized the 20 regular companion mascot PNGs into `assets/images/companion/regular/` alongside `assets/images/companion/coach/` and updated `CompanionMood.assetPath` and `pubspec.yaml` asset entries accordingly.

## [2.2.38] - 2026-11-25

### Added
- **16 Sporty Coach Expressions & Interactive Workout Guidance (`lib/workout_coach.dart`, `lib/ui/sanctuary/coach_avatar.dart`, `lib/ui/sanctuary/workout_page.dart`, `lib/ui/sanctuary/workout_session_page.dart`, `WorkoutWidget.kt`):** Added 8 new `CoachMood` expressions (`ready`, `focus`, `breathe`, `stretch`, `gentle`, `effort`, `rest`, `listen`) alongside interactive Body check-in chips (`Low energy`, `Feeling sore`, `Ready to go`) on the Coach hub, live session Coach cues (including hold-timer focus, easier-pace switch, and tappable rest-break cues), and dedicated `rest`/`stretch`/`ready` context mapping.

## [2.2.37] - 2026-11-25

### Added
- **Interactive Ambient Companion Card (`lib/ui/ambient_companion.dart`, `lib/l10n_id.dart`, `test/ambient_companion_test.dart`):** Upgraded the Home companion card to actively use Lunera's 20 `CompanionMood` expressions with long-press *Quiet Hug* (`love`), rapid-tap *Playful Moment* day/night reactions (`shocked`, `shy`, `facepalm`, `sleepy`, `annoyed`, `laugh`), and offline interactive topic chips (*Calm me*, *Care tip*, *Smile*) with direct shortcuts to Starlight Breathing and Care Guides.

## [2.2.36] - 2026-11-25

### Changed
- **App Launcher & In-App Emblem Redesign (`android/app/src/main/res/`, `ios/`, `macos/`, `windows/`, `web/`, `assets/images/eternal_dusk_emblem.png`, `docs/images/`, `lib/ui/about_sheet.dart`):**
  - Updated Android launcher icons (`mipmap-mdpi` through `mipmap-xxxhdpi`), Android 8+ adaptive icons (`mipmap-anydpi-v26/ic_launcher.xml`, `ic_launcher_round.xml`, `ic_launcher_foreground.png`, `ic_launcher_background.xml`), legacy splash icon (`drawable-nodpi/splash_icon.png`, `launch_background.xml`), iOS, macOS, and Windows app icons to the new Eternal Dusk *Lunera* script & crescent icon with transparent rounded-square corners.
  - Updated the in-app `MoonLogo` emblem (`assets/images/eternal_dusk_emblem.png`), Web/PWA icons (`web/favicon.png`, `web/icons/*`), and landing page / GitHub README logo (`docs/images/logo.png`, `docs/images/icon.png`) to the new Eternal Dusk orbital crescent crest, and aligned `AboutLuneraSheet`'s emblem frame to a rounded-square glow.

## [2.2.35] - 2026-11-25

### Changed
- **Companion & Coach Mascot Sizing (`lib/ui/companion_avatar.dart`, `lib/ui/sanctuary/coach_avatar.dart`, `lib/ui/ambient_companion.dart`, `lib/ui/home.dart`, `lib/ui/guides_page.dart`, `lib/ui/body.dart`, `lib/ui/guided_injection.dart`, `lib/ui/sanctuary/*.dart`, `widget_workout.xml`):** Scaled up `CompanionAvatar` and `CoachAvatar` display sizes across all cards, headers, empty states, guided injection, voice warm-up, workout coach screens, and the 2×2 Android Movement Coach widget (`50dp × 58dp`) so mascots are clearly legible and expressive while staying balanced within compact layouts.

## [2.2.34] - 2026-11-25

### Added
- **HRT-Aware Movement Coach (`lib/workout_catalog.dart`, `lib/workout_coach.dart`, `lib/ui/sanctuary/workout_page.dart`, `lib/ui/sanctuary/workout_session_page.dart`):** Introduced an offline-first, guilt-free Personal Trainer inside Twilight Sanctuary featuring 4 HRT-aware preset programs (*Feminizing Focus*, *Masculinizing Focus*, *Bone & Heart Care*, *Low-Energy / Trough Recovery*), a Custom Routine Builder, optional baseline calibration, and an active workout mode with rest/hold timers and post-session effort feedback.
- **Sporty Lunera Coach Mascot & 2-Pose Animated Diagrams (`lib/ui/sanctuary/coach_avatar.dart`, `lib/ui/sanctuary/workout_pose_painter.dart`, `assets/images/companion/coach/`):** Added 8 sporty Lunera Coach expressions for emotional guidance alongside lightweight `CustomPainter` 2-pose animated exercise diagrams with Reduce Motion / manual Start-End pose support, grounded in WHO, NHS, and ACE guidelines.
- **Injection-Site, Trough-Window & Gentle Restart Intelligence (`lib/workout_coach.dart`, `lib/notifications.dart`):** Automatically adapts daily workout suggestions around recent or same-day injection sites, pre-selects Light Mode during trough windows, offers a 10-minute *Ease Back In* flow after 5+ days away with zero streak penalties, and supports optional workout reminders on a separate `'workout_coach'` notification channel.
- **Home Shortcut & Backup Compatibility (`lib/models.dart`, `lib/repo.dart`, `lib/ui/home.dart`, `lib/ui/settings_page.dart`):** Added an optional toggleable Movement Coach shortcut card on Home and full backward-compatible JSON export/import and `validate()` support for workout profiles, custom routines, and session logs.
- **2×2 Android Movement Coach Widget (`WorkoutWidget.kt`, `widget_workout.xml`, `lib/widget_sync.dart`, `lib/ui/shell.dart`):** Added a 2×2 Android Home Screen widget displaying the sporty Lunera Coach mascot, daily HRT-aware plan, quick **Start** / **Rest** actions, and automatic `widgetHide` privacy masking.

## [2.2.33] - 2026-11-25

### Added
- **Mobile & Tablet Navigation Drawer (`docs/index.html`, `docs/style.css`, `docs/script.js`):** Added an accessible hamburger toggle (`#nav-toggle`) and frosted glass navigation drawer (`#mobile-nav-drawer`) for viewports `<= 900px` with keyboard `Escape`, outside-click, and resize auto-close handling.
- **Accessibility & Semantic Landmarks (`docs/index.html`, `docs/style.css`, `docs/script.js`):** Added a keyboard skip link (`.skip-link`), `<main id="main-content">` landmark, sequential heading hierarchy (`h1` -> `h2` -> `h3`), and an `aria-live="polite"` route status announcer (`#route-live-status`).

### Changed
- **Multi-Device Responsive Layout (`docs/style.css`):** Refined breakpoints across `1024px`, `900px`, `768px`, `480px`, and `360px` to prevent `.phones` mockup horizontal overflow on narrow screens (`320px–390px`), stack `.track` and `.widgets-grid` gracefully on tablets, wrap `.widget-site-strip`, `.cycle-scrubber-top`, and `.footer-links`, and compact `.scrubber-ticks-row` labels on phones.
- **Touch Targets, Icons & Motion Polish (`docs/index.html`, `docs/style.css`):** Enforced `>= 44px` touch targets on header CTA, mobile nav links, and footer links; enlarged slider thumbs under `@media (pointer: coarse)`; replaced route selector emojis with crisp inline SVGs; added explicit `width`/`height` image attributes to prevent CLS; added smooth chart dot transitions (`#mockup-chart-dot`, `#bento-scrubber-dot`), subtle `<details>` content reveal, `@media (hover: none)` sticky-hover guard, and explicit reduced-motion animation overrides.

### Fixed
- **CSS Token & Contrast Bugs (`docs/style.css`, `docs/index.html`):** Replaced undefined `--duration-fast` with `--duration-snappy`, removed the dead `kickerPulse` animation reference and infinite dot pulse, replaced undefined `--text-muted` inline styles with `.abi-note`, and removed `opacity: 0.8` on `.footer-disclaimer` for stronger dark-mode readability.

## [2.2.32] - 2026-11-25

### Changed
- **Release APK Size Optimization (`.github/workflows/release.yml`):** Updated the GitHub Actions release build to use `--split-per-abi --obfuscate --split-debug-info=build/symbols`, publishing per-ABI APKs (`arm64-v8a`, `armeabi-v7a`, `x86_64`) alongside `Lunera.apk` (`arm64-v8a` default) instead of a single fat universal APK.
- **Per-ABI Download Resolution (`lib/update_checker.dart`, `docs/script.js`, `docs/index.html`):** Prioritized `Lunera.apk` / `_arm64-v8a.apk` when resolving GitHub Release assets in both the in-app updater and landing page, and added an ABI selection note for 32-bit/emulator users.

## [2.2.31] - 2026-11-25

### Fixed
- **Android Home Screen Widgets (`widget_hrt.xml`, `widget_level.xml`, `widget_schedule.xml`):** Replaced unsupported `<View>` scrim elements with `<FrameLayout>` in `RemoteViews` layouts, resolving the "Can't load widget" inflation error on Android launchers.
- **Widget Sync & Bitmap Size (`lib/widget_sync.dart`):** Used `qualifiedAndroidName` for `HomeWidget.updateWidget` so widget refreshes work in both debug (`.debug` suffix) and release builds, and reduced chart render `pixelRatio` to `1.5` to stay safely within Android's Binder transaction limit.

## [2.2.30] - 2026-11-24

### Added
- **Segmented PillTabs in Settings (`lib/ui/settings_page.dart`):** Introduced top category filter tabs (`All`, `General`, `Clinical`, `Privacy`, `Data`) to segment the extensive 1,000+ line settings hierarchy, eliminating vertical scroll fatigue while preserving complete configuration discoverability.
- **Tablet & Wide-Screen Responsive Max-Width Constraints (`lib/ui/shell.dart`, `lib/theme.dart`, `lib/ui/body.dart`, `lib/ui/settings_page.dart`):** Enforced ergonomic 640–680dp maximum layout bounding across application shell, modal sheets, body tracking, and settings, preventing awkward stretched cards and maintaining optimal 60–75 character typographic line length on tablets and foldables.
- **Sticky Bottom Action Bar in Body Page (`lib/ui/body.dart`):** Relocated `Log Measurement`, `Add Milestone`, and `Log a change` actions from the bottom of the scroll view into a pinned, thumb-accessible bottom navigation bar, allowing immediate entry logging regardless of history length.
- **Sticky Header Quick-Save CTAs (`lib/ui/sheets.dart`, `lib/ui/levels/lab_sheet.dart`):** Added top header quick-save buttons and enabled `TextInputAction.done` on `TherapySheet` and `LabSheet` for seamless keyboard-friendly submissions.

## [2.2.29] - 2026-11-24

### Added
- **Reduced-Motion Accessibility Support (`lib/ui/companion_avatar.dart`, `lib/ui/ambient_companion.dart`):** Integrated `MediaQuery.maybeDisableAnimationsOf(context)` and tranquil static glow fallbacks across the Eternal Dusk chibi companion, honoring user system accessibility preferences (WCAG 2.1 Success Criterion 2.3.3) while preserving gentle ambient breathing pulses during normal animation mode.

### Changed
- **Sticky Header CTA & Keyboard Submission in DoseSheet (`lib/ui/sheets.dart`):** Added a top-bar quick-save button and enabled `TextInputAction.done` with immediate keyboard submission on dose text fields, allowing users on compact screens to effortlessly log doses without scrolling past extended clinical forms.

## [2.2.28] - 2026-11-24

### Changed
- **Home Dashboard Modular Architecture (`lib/ui/home.dart`, `lib/ui/home/*.dart`):** Refactored the 1,376-line monolithic dashboard into modular, maintainable widgets (`DoseCard`, `SlotTile`, `AlertsCard`, `WeekCard`, `OnboardingStepTile`), reducing the root file size by 77% and improving Riverpod rebuild boundaries without breaking existing consumers.

## [2.2.27] - 2026-11-24

### Changed
- **Moments Image Memory Optimization (`lib/ui/moments_page.dart`):** Implemented bounded raster decoding (`cacheWidth: 600` for cards and editor previews, `1080` for dialogs) across base64 photo streams, dramatically slashing GPU bitmap allocations and preventing OOM issues during long album scrolling.

## [2.2.26] - 2026-11-24

### Changed
- **Mobile Navigation Bar Ergonomics (`lib/ui/shell.dart`):** Upgraded the floating bottom navigation bar with WCAG-compliant touch targets (min 48dp height), enlarged icon containers, enhanced label typography legibility (`10.5sp` with optical letter spacing), and full accessibility semantics support (`Semantics` button & selection states).

## [2.2.25] - 2026-11-24

### Added
- **Multi-Route Therapy Switcher (`docs/index.html`, `docs/style.css`, `docs/script.js`):** Interactive route pills (`[💉 Injections]`, `[🩹 Patches]`, `[🧴 Gels]`, `[💊 Sublingual & Oral]`) enabling visitors to explore real-time UI adaptations, dial tick states, and steady-state concentration metrics across diverse administration routes.
- **Android Home Screen Widgets Showcase (`docs/index.html`, `docs/style.css`):** Dedicated glanceable widget exhibition on the web landing page featuring `ScheduleWidget` (dose horizon & site tracking), `HrtWidget` (cycle arc dial), and `LevelWidget` (target therapeutic curves) framed on Lunera's signature celestial wallpaper.
- **Interactive 7-Day Cycle Timeline Scrubber (`docs/index.html`, `docs/style.css`, `docs/script.js`):** Tactile slider scrubber built directly into the Pharmacokinetic Intelligence bento card, allowing users to scrub across cycle days (Day 0 to Day 7) with dynamic mathematical concentration readouts, stage indicators, and SVG chart marker synchronization.
- **Voice Pitch Studio & Twilight Sanctuary Showcase (`docs/index.html`, `docs/style.css`):** Highlighting private on-device acoustic frequency tracking (Hz) with gender perception target bands, 4-4-6 guided mindful breathing canvas, and instant Decoy Calculator camouflage.

## [2.2.24] - 2026-11-24

### Changed
- **Web Showcase Triad Design Redesign (`docs/index.html`, `docs/style.css`, `docs/script.js`):** Fully overhauled the official web showcase incorporating three integrated design disciplines:
  - **Art Direction (`taste-skill`):** Rebuilt page pacing and spatial layout to achieve Linear and Figma design caliber; introduced asymmetrical bento vignettes, eliminated cookie-cutter card layouts, and expanded vertical breathing room (`clamp(84px, 10vw, 136px)`).
  - **Design System (`ui-ux-pro-max`):** Deepened Lunera's signature *Eternal Dusk* visual identity using obsidian canvas void (`#080716`), layered cosmic plum nebula (`#261D4D`), soft moonlight white text (`#ECE8FF`), and multi-stop twilight gradients (Electric Aurora, Dusk Magenta, Twilight Rose, and In-Range Mint).
  - **Motion & Animation (`design-motion-principles`):** Added snappy, tactile micro-interactions strictly under 300ms using custom spring easing curves (`cubic-bezier(0.16, 1, 0.3, 1)`) across CTA shimmer sweeps, dynamic scroll-elevated navigation bar, interactive phone mockup tilt states, and responsive accordion glyph morphs with full `prefers-reduced-motion` compliance.

## [2.2.23] - 2026-11-24

### Changed
- **Web Showcase Taste-Skill & Visual Hierarchy Overhaul (`docs/index.html`, `docs/style.css`, `docs/script.js`):** Audited and redesigned the official web landing page to match the exacting visual hierarchy, typography, and whitespace rhythm of Apple and Linear:
  - **Editorial & Geometric Typography Stack:** Paired *Instrument Serif* display headlines with tight optical tracking (`-0.03em`), line-height calibration, and soft aurora/magenta/rose gradient illumination with high-contrast *Plus Jakarta Sans* UI, micro-eyebrow pills with live pulse indicator dots, and balanced reading widths (`46ch–54ch`).
  - **Architectural Telemetry Proof Strip:** Replaced generic circular icon capsules with a 4-column frosted glass capability strip highlighting Pharmacokinetic Modeling, Tissue Rest Rotation, Refill Horizon Forecasting, and Zero-Knowledge Privacy.
  - **Signature Linear-Style Bento Grid:** Replaced template-like arch cards with a high-density 4-tile bento grid showcasing real steady-state simulation curves with therapeutic target ranges (`100–200 pg/mL`), anatomical Front & Back injection rotation, on-device salted SHA-256 biometric encryption, and 90-day symptom correlation with doctor summary reports.
  - **Hardware Phone Mockup Polish:** Elevated authentic dual-phone in-app staging with titanium chamfered borders, dynamic notch integration, and ambient backglow.
  - **Rhythmic Whitespace & Motion:** Unified section vertical rhythm to modular clamp scales, added smooth SVG download icon preservation in `docs/script.js`, and streamlined the interactive FAQ accordion and call-to-action banner.

## [2.2.22] - 2026-11-24

### Fixed
- **Notification Timezone Scheduling (`lib/notifications.dart`):** Ensured snoozed reminders use `tz.local` with system timezone initialization rather than UTC, preventing snoozed alarms from firing in the past on Android.
- **Lab Target Stream Safety (`lib/repo.dart`):** Added safe numeric casting and validation in the Firestore `targets()` stream to prevent malformed cloud documents from crashing the listener.
- **Widget Hormone Chart Robustness (`lib/widget_sync.dart`):** Guarded target band array bounds checking in widget sync to prevent RangeErrors when targets are incomplete.
- **Twilight Sanctuary Migration (`lib/sanctuary_data.dart`):** Made legacy key migrations fully asynchronous and awaited to protect user sparks and best quiz scores during account transitions.
- **Home Screen Widget Overdue Detection (`android/.../WidgetCommon.kt`):** Updated schedule widget overdue evaluation to compare against current timestamp rather than date-only boundaries, ensuring doses missed earlier in the day highlight in overdue pink.

## [2.2.21] - 2026-11-24

### Fixed
- **App Update Synchronization (`lib/update_checker.dart`, `lib/ui/app_changelog.dart`):** Synchronized internal `currentVersion` and offline `AppChangelog` with release version `2.2.21` to eliminate perpetual update prompts on fresh installs.
- **Ambient Companion Dose Priority (`lib/ui/ambient_companion.dart`):** Reordered companion card priority so imminent upcoming dose reminders (within 2 hours) take precedence over past dose recovery states, and shortened oral dose recovery window from 24h to 4h to prevent starvation of daily notifications.
- **Smart Consultation Cycle Correlation (`lib/consultation_prep.dart`, `lib/ui/consultation_prep_page.dart`):** Dynamically calculated symptom cycle correlations based on actual therapy regimen cycle lengths (`cycleOf`), avoiding false cycle-offset flags on daily oral therapies.
- **Moments Image Optimization (`lib/ui/moments_page.dart`):** Added automatic image downscaling and compression on fallback file pickers to prevent memory bloat and SharedPreferences crashes from large uncompressed photos.
- **Care Alerts Overdue Formatting (`lib/care_alerts.dart`):** Added date formatting (`d MMM, HH:mm`) to older overdue doses so missed doses are clearly contextualized.
- **Repository Cleanliness (`.gitignore`):** Added `~/` and `~` to `.gitignore` to prevent accidental commits of unexpanded user home directories.

## [2.2.20] - 2026-11-24

### Added
- **Celestial Wallpaper for Android Home Screen Widgets (`android/app/src/main/res/drawable-nodpi/widget_celestial_bg.jpg`, `android/app/src/main/res/drawable/widget_scrim.xml`, `android/app/src/main/res/layout/`):** Added high-definition celestial wallpaper featuring an ethereal crescent moon, radiant stars, and twilight magenta clouds as the backdrop for all Android home screen widgets (`ScheduleWidget`, `HrtWidget`, `LevelWidget`), integrated with a layered frosted glass scrim overlay (`widget_scrim.xml`) and lavender hairline rim stroke to preserve 100% text contrast and readability.

## [2.2.19] - 2026-11-24

### Changed
- **Android Home Screen Widgets Visual Refresh (`android/app/src/main/res/drawable/`, `android/app/src/main/res/layout/`, `android/app/src/main/kotlin/com/example/ritme/`):** Replaced flat solid backgrounds with diagonal cosmic gradients (`widget_bg.xml`), added luminous soft lavender hairline borders, transformed circular icons into radiant gradient jewel badges (`widget_icon_circle.xml`), introduced translucent tile containers (`widget_row_bg.xml`) and status pill badges (`widget_pill_bg.xml`), and added contextual overdue dose alert coloring.
- **Widget Telemetry Chart Rendering (`lib/widget_sync.dart`):** Upgraded `_ChartPainter` hormone trend curve with smooth vertical gradient shaders (`ui.Gradient.linear`) and ambient glow rings around laboratory result markers.
- **In-App Card Atmosphere & Depth (`lib/theme.dart`):** Upgraded `cardBox` and `AppCard` decorations from flat opaque fills to subtle multi-stop diagonal cosmic gradients (`C.nebula` into `C.surface` and `C.deepCard`), giving dashboard cards depth while allowing the Eternal Dusk background atmosphere to gently breathe through.

## [2.2.18] - 2026-11-24

### Fixed
- **Cross-Account Data Isolation (`lib/milestones.dart`, `lib/moments.dart`, `lib/consultation_prep.dart`, `lib/voice_pitch.dart`, `lib/sanctuary_data.dart`, `lib/ui/auth.dart`):** Scoped all local SharedPreferences stores by authenticated user UID (`body.private_milestones_$uid`, `lunera_visual_moments_$uid`, `lunera_consultation_session_$uid`, `sanctuary.voice_results_$uid`, `sanctuary.lantern_sparks_$uid`), automated legacy un-scoped data migration, and added complete local storage clearing on `signOutAll()` to eliminate cross-account data leakage on shared devices.
- **Language Consistency & Missing Translations (`lib/l10n_id.dart`, `lib/ui/about_sheet.dart`):** Added 86 previously missing Indonesian dictionary translations covering Smart Consultation Prep, Care Alerts action buttons, Administration Route presets (`Oral`, `Sublingual`, `Patch`, `Gel`, `Other`), Hormone presets (`Estradiol`, `LH`, `FSH`), Calendar navigation tooltips, and HRT Time-Lapse educational headers.
- **Cloud Locale Synchronization (`lib/main.dart`):** Added automatic reactive sync from cloud `Prefs.locale` to active `L10n.code` on multi-device sign-in.
- **History Export Route Matcher (`lib/history_export.dart`):** Fixed injection type extraction to recognize canonical route `'inj'` alongside `'injection'`.

### Added
- **Full Offline JSON Backup Parity (`lib/repo.dart`, `lib/milestones.dart`, `lib/moments.dart`, `lib/consultation_prep.dart`):** Extended `exportJson()`, `validate()`, and `importData()` to include offline-first stores (`milestones`, `moments`, `consultation`) with full backward compatibility for legacy `ritme` and `lunera` backups.

## [2.2.17] - 2026-11-24

### Added
- **Lunera Moments (`lib/moments.dart`, `lib/ui/moments_page.dart`):** Private visual keepsake and milestone scrapbook celebrating transition milestones, affirming outfits, and personal reflections with offline-first photo storage and category filters.
- **Smart Reminder Drawer (`lib/care_alerts.dart`, `lib/ui/care_alerts_sheet.dart`):** Unified clinical notification center aggregating overdue doses, critical/depleted supply warnings from Refill Horizon, upcoming Trough Lab Windows, and scheduled doctor appointments with one-tap action routing.
- **Moments & Care Alerts Tests (`test/moments_test.dart`, `test/care_alerts_test.dart`):** Comprehensive unit and widget tests covering keepsake serialization, care alert evaluation, drawer opening, and category filtering.

## [2.2.16] - 2026-11-24

### Added
- **Smart Consultation Prep & Symptom Clustering (`lib/consultation_prep.dart`, `lib/ui/consultation_prep_page.dart`):** Clinical consultation preparation assistant clustering journal symptoms over 90 days, correlating symptoms with dose and trough rhythms, generating actionable discussion questions, providing customizable pre-visit document checklists, and enabling one-tap clinical Doctor Report exports.
- **Doctor Report Prepared Questions Bridge (`lib/doctor_report.dart`):** Enhanced text and PDF doctor summary report generation with optional prepared consultation questions section for clinician appointments.
- **Calendar Appointment Integration (`lib/ui/calendar.dart`):** Added clinical appointment dot indicators on calendar days and selected-day consultation visit summary cards linking directly into consultation prep.
- **Consultation Prep Tests (`test/consultation_prep_test.dart`):** Comprehensive unit and widget tests covering symptom clustering, cycle offset correlation detection, checklist serialization, and UI interactions.

## [2.2.15] - 2026-11-24

### Added
- **Pharmacokinetic-Aware Timeline (`lib/schedule.dart`, `lib/ui/calendar.dart`):** Added full-month calendar grid toggle with multi-category event indicators (dose, trough, journal, supply depletion), automated Trough Lab Testing Window detection prior to cyclical/injection doses, and selected-day clinical highlight cards.
- **Trough Timeline Tests (`test/trough_calendar_test.dart`):** Added comprehensive unit and widget tests covering trough eligibility, 7-column month grid generation, week/month toggle transitions, and Indonesian localization.

## [2.2.14] - 2026-11-24

### Added
- **Predictive Supply & Refill Horizon (`lib/schedule.dart`, `lib/ui/supplies.dart`):** Refill forecasting engine calculating depleted, critical (<=7 days), reorder window (8–14 days with delivery buffer), and healthy tiers based on active therapy consumption; integrated smart Refill Horizon banner and actionable status chips on medication and equipment cards.
- **Supply Forecast Tests (`test/supply_forecast_test.dart`):** Comprehensive unit tests verifying depletion, critical urgency clamping, reorder window calculations, generic injection equipment mapping, widget banner triggers, and Indonesian localization.

## [2.2.13] - 2026-11-24

### Added
- **Empathetic Ambient Companion (`lib/ui/ambient_companion.dart`, `lib/ui/home.dart`):** Added a contextual ambient companion card to the home dashboard featuring 20 expressive moods (`CompanionAvatar`), time-of-day greetings, post-dose recovery support, gentle dose horizon prompts, and interactive affirmation cycling on tap with daily dismissal support.
- **Ambient Companion Tests (`test/ambient_companion_test.dart`):** Comprehensive unit and widget tests covering status evaluation, time-of-day transitions, tap-to-cycle affirmation interactions, daily dismissal, and Indonesian localization.

## [2.2.12] - 2026-11-24

### Changed
- **Twilight Sanctuary (`lib/ui/sanctuary/sanctuary_page.dart`):** Temporarily deactivated the HRT Time-Lapse visual explorer entry card pending complete illustration and sprite asset readiness.

## [2.2.11] - 2026-11-23

### Changed
- **Body & Injection Map Framing (`lib/ui/site_map.dart`, `lib/ui/body.dart`):** Widened the center avatar lane (`41%`, `116–176` px) in `InjectionSiteMap` and enlarged the `BodyPage` overview sprite box (`48%` width inside `380` px height) while rebalancing callout card alignment (`left: 50%`) to eliminate excess vertical/horizontal whitespace.

## [2.2.10] - 2026-11-23

### Changed
- **HRT Time-Lapse Stage Ordering (`assets/images/timelapse/`):** Remapped the 5-stage Feminizing (MtF) and Masculinizing (FtM) sprite progressions to depict a full pre-HRT to post-HRT transition across `stage_0` through `stage_4`.

## [2.2.9] - 2026-11-23

### Added
- **HRT Time-Lapse Visual Sprites & Portal Frame (`assets/images/timelapse/`):** Sliced and baseline-aligned the 5 Feminizing (MtF) stage sprites (`mtf_stage_0.png`–`4.png`), revised the 5 Masculinizing (FtM) stage sprites with gradual silhouette/jawline/stubble progression (`ftm_stage_0.png`–`4.png`), standardized `mtf_stage_3.png` thigh-high socks, and extracted `portal_frame.png`.
- **HRT Time-Lapse Tests (`test/hrt_timelapse_test.dart`):** Added asset integrity checks and widget interaction tests covering pathway switching and 5-stage scrubbing.

### Changed
- **HRT Time-Lapse Canvas (`lib/ui/sanctuary/hrt_timelapse_page.dart`, `pubspec.yaml`):** Registered `assets/images/timelapse/` and layered the crescent-moon portal frame behind the crossfading stage sprites.

## [2.2.8] - 2026-11-23

### Added
- **HRT Time-Lapse Visual Skeleton (`lib/ui/sanctuary/hrt_timelapse_page.dart`, `lib/ui/sanctuary/sanctuary_page.dart`):** Added an interactive Time-Lapse Visual explorer inside Twilight Sanctuary with Feminizing (MtF) and Masculinizing (FtM) pathway toggles, a 5-stage timeline scrubber (`Day 1` to `12–24+ Mo`), smooth crossfade asset placeholders (`assets/images/timelapse/`), stage milestone highlights, and companion notes.

## [2.2.7] - 2026-11-23

### Changed
- **Body & Injection Map Artwork Refinement (`assets/images/body_front.png`, `assets/images/body_back.png`, `lib/ui/body.dart`):** Replaced the body diagram front/back sprites with the open-midriff sports-bra & shorts Lunera artwork so abdominal injection zones and waist contours are clearly visible, and updated the `BodyPage` overview aspect ratio (`372.0 / 682.0`).

## [2.2.6] - 2026-11-23

### Added
- **Front & Back Body Avatar Assets (`assets/images/body_front.png`, `assets/images/body_back.png`):** Split and cleaned the sporty Lunera chibi front and back poses into transparent assets.

### Changed
- **Injection Site Rotation & Body Overview Diagrams (`lib/ui/site_map.dart`, `lib/ui/body.dart`):** Replaced `_AnatomyPainter` and `_BodyPainter` vector silhouettes with the front/back Lunera avatar views, widened the center avatar lane in `InjectionSiteMap`, and recalibrated the four callout pointers on the Body & Changes Overview tab.

## [2.2.5] - 2026-11-23

### Added
- **Expanded Companion Expressions (`assets/images/companion/`, `lib/ui/companion_avatar.dart`):** Cleaned transparent backdrops while preserving all floating expression glyphs, renamed the 8 new chibi sprites (`annoyed`, `confused`, `cry`, `facepalm`, `laugh`, `love`, `shocked`, `shy`), and registered all 20 moods in `CompanionMood`.

### Changed
- **Contextual UI Companion Art (`lib/ui/guides_page.dart`, `lib/ui/body.dart`, `lib/ui/sanctuary/voice_pitch_page.dart`):** Integrated `CompanionMood.confused` for empty Care Guides search results, `CompanionMood.love` for the Private Milestones empty state, and `CompanionMood.laugh` upon finishing Voice Pitch Studio's SOVTE Quiet Warm-up.

## [2.2.4] - 2026-11-23

### Added
- **Care Guides Search, History Date Filters, Lab Unit Converter & Syringe Calculator (`lib/ui/guides_page.dart`, `lib/ui/history.dart`, `lib/ui/levels/lab_sheet.dart`, `lib/ui/sheets.dart`, `lib/models.dart`):** Added full-text guide keyword search, All/30d/90d history filters, one-tap hormone unit conversion chips inside `LabSheet`, and a live `mg` → `mL` / `U-100` vial & syringe draw-volume calculator inside `DoseSheet`.
- **Structured Symptom Check-Ins, Doctor Visit Summary Integration & Trough Lab Notifications (`lib/models.dart`, `lib/ui/journal.dart`, `lib/doctor_report.dart`, `lib/notifications.dart`, `lib/ui/levels/levels_page.dart`):** Added structured `JournalEntry.symptoms` presets filterable in Journal and summarized in clinician exports (while continuing to exclude free-text notes), plus opt-in scheduled 2-hour-prior trough bloodwork reminders via `AppNotifier`.
- **On-Device Private Transition Milestones & Locked Photo Gallery (`lib/milestones.dart`, `lib/ui/body.dart`):** Added a local-only milestone timeline and optional photo vault behind Lunera's biometric/PIN lock (`Lock.instance.suppressLockDuring`) on `BodyPage`.

## [2.2.3] - 2026-11-23

### Added
- **In-RAM Spectral Resonance & Vocal Weight Meters (`lib/voice_pitch.dart`, `lib/ui/sanctuary/voice_pitch_page.dart`):** Added pure-Dart FFT analysis (`analyzeVoiceToneFromPcm16`) displaying live `Voice Size / Resonance` (`Warm / Larger Space` ↔ `Bright / Smaller Space`) and `Vocal Weight` (`Light & Soft` ↔ `Thick / Heavy`) guidance bars entirely in RAM with zero audio saved.
- **4-Step SOVTE-Inspired Guided Quiet Warm-up (`lib/voice_pitch.dart`, `lib/ui/sanctuary/voice_pitch_page.dart`):** Upgraded the Quiet Warm-up tab into a 4-stage interactive routine (`Neck, Jaw & Shoulder Release`, `SOVTE: Straw or Lip Trill`, `Small Space Resonance Glide`, `Hydration & Soft Hum`) with step countdown, navigation controls, and posture/airflow tips.
- **Gentle Reference Tone (Pitch Pipe) & Session Context Tags (`android/app/src/main/kotlin/com/example/ritme/MainActivity.kt`, `lib/voice_pitch.dart`):** Added soft envelope-shaped sine reference tones (`125`, `165`, `195`, `225 Hz`) on Android alongside optional session tags (`Morning`, `Warmed up`, `Relaxed`, `Tired`) persisted seamlessly in local storage, JSON backups, and Cloud Firestore.

## [2.2.2] - 2026-11-23

### Added
- **Expanded 8-Tier Plain-Language Voice Categories (`lib/voice_pitch.dart`, `lib/l10n_id.dart`):** Expanded `VoicePitchCategory` from 3 to 8 intuitive tiers (`Very Deep Voice`, `Deep Voice`, `Low Conversational`, `Balanced Low-Mid`, `Neutral Middle`, `Soft Warm Feminine`, `Bright Clear Feminine`, `Very Light & High`) with plain-language descriptions while preserving backward compatibility for legacy `'low'`, `'neutral'`, and `'high'` records.
- **Article / Passage Reading Mode (`lib/voice_pitch.dart`, `lib/ui/sanctuary/voice_pitch_page.dart`):** Added 6 bilingual editorial/magazine reading passages (`VoiceReadingPassage`) with topic and reading-duration badges plus a mode toggle between short sentences and scrollable passages.
- **Live Pitch Contour, Custom Target Range & Progress Trend Chart (`lib/ui/sanctuary/voice_pitch_page.dart`):** Added a real-time `_LivePitchContourChart`, persisted `VoiceTargetRange` presets and range slider, session metrics (`In target %`, intonation spread), and an `fl_chart` historical `Progress trend` graph showing session averages against min–max bounds and the target zone.

## [2.2.1] - 2026-11-23

### Added
- **Voice Pitch Studio Cloud Firestore & JSON Backup Sync (`lib/voice_pitch.dart`, `lib/repo.dart`, `lib/ui/sanctuary/voice_pitch_page.dart`, `lib/ui/sanctuary/sanctuary_page.dart`):** Synchronizes numeric-only `VoiceTestResult` summaries (`avgHz`, `minHz`, `maxHz`, `category`, `at`) across signed-in devices via the `users/{uid}/voiceResults` collection and `Repo` JSON export/import while remaining 100% offline-first and never storing raw audio.

### Fixed
- **Cross-Device Discovery, Migration & Deletion Consistency (`lib/voice_pitch.dart`):** Added `VoiceStore.reconcileWithRemote` to automatically upload legacy local-only results on first sync, propagate cross-device deletions without resurrecting removed entries during offline writes, and auto-unlock Voice Pitch Studio in `SanctuaryPage` on secondary devices when synced results exist (while respecting an explicit local hide).

## [2.2.0] - 2026-11-23

### Added
- **Multi-Expression Eternal Dusk Chibi Companion (`assets/images/companion/`, `lib/ui/companion_avatar.dart`, `docs/images/companion/`):** Split the 12-expression transparent companion sprite sheet into trimmed RGBA assets (`idle`, `happy`, `cheer`, `think`, `explain`, `ponder`, `care`, `calm`, `wave`, `remind`, `sleepy`, `wink`) and introduced `CompanionAvatar`, integrated into Home 3-step onboarding (`wave`), Care & HRT Guides (`explain`), Guided Calm Injection (`calm` & `happy`), Twilight Sanctuary (`care`), and zigzagged across the landing page FAQ (`explain`, left) and CTA (`cheer`, right) sections.

### Changed
- **Glassmorphic Eternal Dusk Profile Hero Card (`lib/ui/more.dart`, `lib/l10n_id.dart`):** Redesigned the `MorePage` profile card into a horizontal glassmorphic membership layout backed by `assets/images/profile_banner_dusk.jpg` with a dark glass scrim, glowing avatar frame, frosted `Edit Profile` pill, account sync badge (`Cloud Synced` / `Local Account`), ornamental divider, 4-column routine and adherence mini stats strip (`Journey`, `Therapies`, `Doses`, `Adherence`), and tagline.
- **Blurred Eternal Dusk Hero Backdrop & Showcase Card on Landing Page (`docs/index.html`, `docs/style.css`, `docs/images/profile_banner_dusk.jpg`, `docs/images/hero_card_dusk.jpg`):** Added the soft-blurred Eternal Dusk panorama banner behind the web landing page hero section with directional dark scrims and a bottom fade mask, paired with a framed Eternal Dusk showcase card in a responsive 2-column hero layout.

## [2.1.19] - 2026-11-22

### Changed
- **Explicit Next Dose Date on Home `DoseCard` (`lib/ui/home.dart`, `lib/l10n_id.dart`):** Added the formatted weekday, date, and time (`Next: <weekday, d MMM • HH:mm>`) directly on scheduled dose cards so users do not need to calculate dates manually from the day countdown.

### Fixed
- **Decoy Calculator Tablet Landscape Layout & System Back Exit (`lib/ui/lock_screen.dart`):** Replaced fixed-aspect-ratio keypad rows with a height-adaptive, centered keypad (`maxWidth: 460`, `Expanded` rows) so all 5 calculator rows and *"Forgot PIN?"* fit cleanly on landscape tablets without clipping, and wired `PopScope.onPopInvokedWithResult` on lock screens to exit cleanly via `SystemNavigator.pop()` without bypassing lock protection.

## [2.1.18] - 2026-11-22

### Added
- **Gentle 3-Step Onboarding (`lib/ui/home.dart`):** Added a calm, optional 3-step onboarding card on empty `HomePage` linking directly to adding a first therapy, reviewing PIN/Decoy privacy settings, and reading the *Start Here* guide.
- **Notification "Mark Taken" Quick Action (`lib/notifications.dart`, `lib/ui/shell.dart`):** Added a foreground *"Mark taken"* notification action (plus body-tap handling) that safely opens the pre-filled `DoseSheet` with the suggested site after passing `LockGate`.
- **Supply Run-Out Forecast & Trough Bloodwork Timing (`lib/schedule.dart`, `lib/ui/supplies.dart`, `lib/ui/levels/levels_page.dart`):** Added `estimateSupplyForecast()` to show estimated weeks/days remaining on medication and syringe supplies, and `computeTroughLabReminder()` to surface the next trough blood-draw window and 90-day routine lab check-in status on `LevelsPage`.
- **Doctor Visit Summary PDF Export (`lib/doctor_report.dart`, `lib/ui/settings_page.dart`):** Added `buildDoctorReportPdf()` using a dependency-free A4 PDF 1.4 generator to export a print-ready PDF summary (excluding private notes, journal entries, supplies, and measurements) alongside Markdown export.

## [2.1.17] - 2026-11-22

### Added
- **Voice Training Basics Guide (`lib/guides/guides_care.dart`):** Added the 14th bilingual Care & HRT Guide covering pitch, resonance, vocal weight, throat safety, and navigating voice dysphoria gently.
- **Unlockable Voice Pitch Studio Easter Egg (`lib/voice_pitch.dart`, `lib/ui/sanctuary/voice_pitch_page.dart`, `lib/ui/article_page.dart`, `lib/ui/sanctuary/sanctuary_page.dart`):**
  - Added a 5-tap Developer Mode unlock card inside the *Voice Training Basics* guide that unlocks **Voice Pitch Studio** in *Twilight Sanctuary* (with a one-tap option to hide it again anytime).
  - Includes a gentle dysphoria warning, a no-mic **Quiet Warm-up** timer, **Live Voice Test** with randomized/custom reading prompts, on-device YIN pitch estimation categorized into soft overlapping ranges (*Low/Masculine*, *Neutral/Overlap*, *Bright/Feminine*), and numeric-only local result storage with zero audio recordings saved.

## [2.1.16] - 2026-11-22

### Added
- **Twilight Sanctuary Mini-Experiences (`lib/sanctuary_data.dart`, `lib/ui/sanctuary/`):** Added three gentle, offline-first experiences accessible from *More → Care & Assistant Tools*:
  - **Starlight Ripples & Breath:** Interactive touch-ripple starlight canvas paired with a calm 4-4-6 breathing orb, toggleable soft haptics, reduced-motion support, and zero score pressure.
  - **Safety & Dosing Sense:** 5-question randomized practice rounds drawn from 12 bilingual questions (`mg` to `mL` dosing math, syringe scales, lab trough timing, sterile technique, and medical red flags) with encouraging explanations and direct links to related Care & HRT Guides.
  - **Moonlight Lantern:** Gentle daily spark companion (`SharedPreferences`) that grows calmly across stages and never dims or penalizes skipped days.

## [2.1.15] - 2026-11-22

### Added
- **Offline Care & HRT Guides Library (`lib/guides_data.dart`, `lib/guides/`, `lib/ui/guides_page.dart`, `lib/ui/article_page.dart`):** Added 13 bilingual (EN/ID), evidence-informed, non-judgmental educational and harm-reduction articles presented as direct shortcut cards with category filters, read-progress indicators, key takeaways, callout warnings, and trusted clinical references (WPATH SOC 8, Endocrine Society, UCSF Transgender Care).
- **Inclusive Starting & Harm-Reduction Guidance:** Added a pinned *"Starting HRT Safely & Navigating Independently"* guide supporting users across clinical and DIY paths—covering safe expectations, critical risk warnings, dosing math (`mg` vs `mL`), sterile injection practices, budget-conscious lab timing, medical red flags, and privacy protection.
- **Contextual Guide Shortcuts (`lib/ui/more.dart`, `lib/ui/levels/levels_page.dart`, `lib/ui/site_map.dart`):** Added Care & HRT Guides entry in the Feature Hub along with direct guide shortcuts inside Levels and Injection Site Rotation.

## [2.1.14] - 2026-11-21

### Added
- **Scheduled Dose Projection & Peak/Trough Summary (`lib/sim.dart`, `lib/ui/levels/level_panel.dart`):** Added `projectedIntakes()`, `peakTrough()`, and an optional *"Include upcoming doses"* filter chip in non-compact hormone charts to preview upcoming scheduled steady-state curves alongside window peak/trough estimates.
- **Rough Transdermal Estradiol Gel PK Profile (`lib/sim.dart`, `lib/models.dart`):** Added a 1-compartment population rough estimate (`e2_gel`) linked to `CompoundPreset` `e2_gel`.
- **Doctor Visit Summary (`lib/doctor_report.dart`, `lib/ui/settings_page.dart`):** Added a shareable 3- or 6-month Markdown clinical summary covering active therapies, adherence, lab results (with `<`/`>` comparators and target status), and current model estimates while excluding private free-text notes, journal entries, measurements, and supplies.
- **Optional Encrypted JSON Backups (`lib/backup_crypto.dart`, `lib/ui/backup_dialogs.dart`, `lib/ui/data_page.dart`, `lib/ui/settings_page.dart`):** Added passphrase-protected AES-256-GCM + PBKDF2-HMAC-SHA256 (150,000 iterations) backup export/import (`lunera-enc` envelope, `.enc.json`) while keeping full backward compatibility with plain JSON backups.
- **Dose Notification Snooze Actions (`lib/notifications.dart`, `android/app/src/main/AndroidManifest.xml`):** Added 15- and 30-minute snooze quick actions for dose reminders (preserving discreet mode text) with selective sync cancellation so logged doses clear pending snoozes.

### Changed
- **Modularized Hormone Levels UI (`lib/ui/levels.dart`, `lib/ui/levels/`):** Split `levels.dart` into `levels_page.dart`, `level_panel.dart`, `hormone_page.dart`, and `lab_sheet.dart` part files, and added `dispose()` cleanup for controllers in `_LabSheetState`.

## [2.1.13] - 2026-11-21

### Added
- **New Lab Concentration Units (`lib/models.dart`):** Added `ng/L` for Estradiol and `µg/L` for Testosterone, Progesterone, and Prolactin presets.
- **Censored Lab Value Comparators (`<` / `>`) (`lib/models.dart`, `lib/repo.dart`, `lib/sim.dart`, `lib/ui/levels.dart`, `lib/widget_sync.dart`):** Added optional `<` and `>` comparators when recording, validating, backing up, and displaying lab results (cards, charts, tooltips, and home widget), while automatically excluding censored `<`/`>` measurements from pharmacokinetic curve calibration.

### Changed
- **Dynamic Decay Window & Simulation Performance (`lib/sim.dart`):**
  - Replaced the fixed 150-day injection cutoff with a dynamic `1e-6` decay threshold (`ln(1e6) / k_min`), fixing premature curve truncation for long-acting esters such as **Estradiol Undecylate** and **Testosterone Undecanoate**.
  - Added mathematical limit forms when rate constants are equal (`_batemanSum`, `_repeatedRateLimit`, and oral `ka ≈ ke` guard) and filtered out non-positive/non-finite doses.
  - Pre-filtered active intakes once per simulation window in `simSpots()` to keep chart rendering fast as dose history grows.

## [2.1.12] - 2026-11-21

### Fixed
- **Android Lint `FullBackupContent` Build Fix (`backup_rules.xml`, `data_extraction_rules.xml`):** Removed the redundant `<exclude domain="database" path="." />` rule from `<full-backup-content>` and `<cloud-backup>` (databases are already excluded by omission when only `<include domain="sharedpref" path="." />` is specified), resolving `:app:lintVitalRelease` errors during release APK builds.

## [2.1.11] - 2026-11-21

### Fixed
- **Release CI Flutter SDK & Analyzer Stability (`.github/workflows/release.yml`):** Pinned the GitHub Actions Flutter SDK to `3.47.9` (`channel: stable`) and passed `--no-fatal-infos` to `flutter analyze` so `info`-level SDK deprecation notices (such as `package:flutter/material.dart` migration hints on newer Flutter channels) do not block release builds.

## [2.1.10] - 2026-11-21

### Changed
- **Privacy-First Notification & Widget Defaults (`lib/models.dart`):** Enabled discreet notification masking (`discreetNotify = 'wellness'`) and Home Screen Widget detail hiding (`widgetHide = true`) by default.
- **Sign-Out Confirmation & Local Cache Cleanup (`lib/ui/auth.dart`, `lib/ui/settings_page.dart`, `lib/profile.dart`, `lib/l10n_id.dart`):** Added `confirmAndSignOut()` to warn users (including pending offline changes) before signing out, and updated `signOutAll()` to clear local `Lock` state, `ProfileController` preferences, and Firestore local persistence while keeping cloud data intact.

### Added / Fixed
- **Selective Android Auto Backup Rules (`android/app/src/main/AndroidManifest.xml`, `backup_rules.xml`, `data_extraction_rules.xml`):** Configured selective Android backup and device-transfer rules to keep user migration convenient while excluding `FlutterSecureStorage` and raw Firestore local databases from cloud/ADB backups.
- **External Update URL Allowlist (`lib/update_checker.dart`, `android/app/src/main/kotlin/com/example/ritme/MainActivity.kt`):** Restricted `openUrl` to `https://` URLs on trusted GitHub domains (`github.com`, `githubusercontent.com`).
- **Backup & CSV Export Hardening (`lib/repo.dart`, `lib/history_export.dart`):** Enforced document ID format and finite/non-negative numeric validation in `Repo.validate()`, and enabled CSV formula-injection escaping on `doseUnit` and `secondaryDoseUnit`.

## [2.1.9] - 2026-11-21

### Added
- **Standalone Dose History Import (CSV & JSON) (`lib/history_export.dart`, `lib/repo.dart`, `lib/ui/history.dart`, `lib/ui/settings_page.dart`):** Added dedicated dose and injection history import supporting both `dose_history` JSON exports and RFC 4180 CSV files in safe Merge mode—accessible from the History tab and Settings → Manual Backup & Export—with duplicate detection, deleted-therapy preservation, full-backup rejection guards, and zero impact on existing supply stock.

## [2.1.8] - 2026-11-21

### Changed
- **Eternal Dusk Landing Page & Documentation Theme Overhaul (`docs/index.html`, `docs/style.css`, `docs/script.js`, `README.md`):**
  - Migrated the GitHub Pages showcase (`docs/`) from Arcane Astral & Astral Gold to the unified **Eternal Dusk** palette (`#090817` Void, `#11102B` Midnight, `#171436` Deep Card, `#292052` Nebula, `#8065E8` Aurora, `#A58BFF` Violet, `#C7B8FF` Lavender, `#D76ABF` Magenta, `#F09ABF` Rose, `#F2A17C` Coral, `#7DE2C7` Mint), pairing `eternal_dusk_bg.jpg` and `eternal_dusk_overlay.png` with `Instrument Serif` + `Plus Jakarta Sans` typography.
  - Replaced legacy Arcane Astral gold PNG icons across the highlights strip, feature list, value cards, and dual phone mockup docks with inline Lucide outline stroke SVGs and updated brand marks to `images/logo.png`.
  - Updated `README.md` badges, Eternal Dusk palette swatch table, overview, key features, and tech stack (`google_fonts`, `lucide_icons_flutter`) while synchronizing version references to `2.1.8`.

## [2.1.7] - 2026-11-21

### Changed
- **Eternal Dusk Flutter & Native Splash Screen Redesign (`lib/ui/splash.dart`, `lib/main.dart`, `android/app/src/main/res/`, `ios/Runner/`):**
  - Redesigned `SplashPage` following Wall o' Pay's dual-controller staged architecture (`_introController` + `_ambientController`), featuring coordinated background fade-in (`eternal_dusk_splash_bg.jpg` + `eternal_dusk_overlay.png`), centered 3D emblem scale/fade with pulsing Aurora/Magenta/Coral halo, `LUNERA` wordmark, `"Your Journey, In Every Phase."` tagline, and a minimal 48×3 gradient loading bar.
  - Added full `MediaQuery.maybeDisableAnimationsOf(context)` reduced-motion support, responsive `LayoutBuilder` sizing across phone and tablet densities, and non-blocking `AppRoot` `onFinish` + 2400ms safety fallback coordination in `lib/main.dart`.
  - Updated Android `launch_background.xml`, `LaunchTheme` system bar colors (`styles.xml`, `values-night`, `values-v31`, `values-night-v31`), and iOS `LaunchScreen.storyboard` + `LaunchImage.imageset` to `#090817` Void with centered emblem to prevent startup flashes.

## [2.1.6] - 2026-11-21

### Changed
- **Transparent Home Screen Launcher Icon (`android/app/src/main/res/mipmap-*/ic_launcher.png`, `web/`, `docs/images/`):**
  - Replaced the solid gradient launcher background with a clean transparent RGBA canvas featuring the Eternal Dusk crescent emblem, matching transparent launcher icon styling across Android mipmaps, web icons/favicon, and showcase brand images.

## [2.1.5] - 2026-11-21

### Changed
- **Eternal Dusk Profile Avatar Frame (`assets/images/eternal_dusk_avatar_frame.png`, `lib/profile.dart`):**
  - Replaced the profile avatar border with the new Eternal Dusk orbital crescent moon frame (`frameSize = size * 1.44`), centered around the circular avatar across Home, More, and Profile pages.

## [2.1.4] - 2026-11-21

### Changed
- **Unified Lucide Icon System Standard (`pubspec.yaml`, `lib/theme.dart`, `lib/`):**
  - Adopted `lucide_icons_flutter` (`LucideIcons.*`, outline stroke width 2px) as the single consistent UI icon library across all screens, forms, cards, dialogs, and navigation items.
  - Replaced custom PNG navigation/UI icons in the bottom navigation dock (`_NavBar`) and About sheet (`AboutLuneraSheet`) with Lucide outline icons while keeping the Eternal Dusk brand wordmark, crescent emblem, and launcher icon separate.
  - Added semantic icon design tokens in `lib/theme.dart` (`C.iconDefault #A29BBE`, `C.iconActive #C7B8FF`, `C.iconHighlight #8065E8`) and harmonized sizing across standard (24 px), navigation (22–24 px), and inline indicator (16–18 px) icons.

## [2.1.3] - 2026-11-21

### Changed
- **Eternal Dusk Visual Rebranding & Asset Integration (`lib/theme.dart`, `lib/ui/splash.dart`, `assets/images/`, `android/app/src/main/res/`, `web/`):**
  - Integrated the supplied Eternal Dusk brand assets: primary brand wordmark lockup (`eternal_dusk_logo.png`), crescent emblem & launcher icons (`eternal_dusk_emblem.png`, Android `mipmap-*` launcher icons, Web & docs icons), main backdrop (`eternal_dusk_bg.jpg`), splash backdrop (`eternal_dusk_splash_bg.jpg`), and decorative overlay (`eternal_dusk_overlay.png`).
  - Replaced Celestial Midnight & Arcane Astral tokens with the Eternal Dusk palette (Void `#090817`, Midnight `#11102B`, Nebula `#292052`, Aurora `#8065E8`, Violet `#A58BFF`, Lavender `#C7B8FF`, Magenta `#D76ABF`, Rose `#F09ABF`, Coral `#F2A17C`), `Plus Jakarta Sans` UI typography, and `Instrument Serif` editorial display headings.
  - Updated navigation dock, cards, buttons, forms, dialogs, bottom sheets, hormone visualization colors, splash screen, Android home widgets, and PWA manifest without altering any features, schemas, or HRT calculations.

## [2.1.2] - 2026-11-21

### Added
- **Standalone Dose History Export (`lib/history_export.dart`, `lib/ui/history.dart`, `lib/ui/settings_page.dart`):** Added a dedicated export flow for injection and dose administration history in both CSV (RFC 4180 with spreadsheet formula-injection sanitization) and structured JSON formats, accessible directly from the History tab and Settings → Manual Backup & Export without altering the full backup JSON schema.

## [2.1.1] - 2026-11-21

### Added
- **Encrypted PIN & Lockout Storage (`lib/lock.dart`, `pubspec.yaml`):** Adopted `flutter_secure_storage` (Android Keystore / iOS Keychain) for storing PIN hashes, salts, failed attempt counters, and lockout timestamps, with transparent migration from legacy `SharedPreferences` keys.
- **Per-UID Local Lock Isolation (`lib/lock.dart`, `lib/ui/lock_screen.dart`):** Scoped local lock credentials and settings per account UID (`lock.<key>.<uid>`) with auth-state tracking and `ensureLocalLoaded(uid)` so switching accounts never overwrites another user's PIN state.
- **Tiered Exponential Brute-Force Lockout & Clock Guards (`lib/lock.dart`):** Upgraded failed-PIN penalties to progressive tiers (30s → 120s → 300s), added a clock-rollback guard clamping manipulated lockout durations, and added `clampRemoteUpdatedAtMs` to reject tampered future timestamps during cloud lock sync.

### Changed
- **Biometric Hardware Detection & Lifecycle Hardening (`lib/lock.dart`, `lib/ui/security_page.dart`, `lib/ui/lock_screen.dart`):** Added live `Face Unlock` / `Fingerprint Unlock` hardware capability detection on `SecurityPage` resume, a 1200ms post-biometric lifecycle cooldown, biometric lockout enforcement, dynamic remaining-seconds lockout messages, and automatic root-navigator modal dismissal when `LockGate` re-engages.

## [2.1.0] - 2026-11-10

### Added
- **Major Milestone: Arcane Astral Redesign & System Overhaul:**
  - **Arcane Astral Design System (`lib/theme.dart`, `docs/style.css`):** Complete visual renaissance introducing a celestial midnight universe fused with Trans Pride palette tokens: Atmospheric Deep Indigo (`#17264D`), Midnight Slate (`#26334F`), Ice Blue (`#DDF6FF`), Lavender (`#B9A9E8`), Champagne Gold (`#E8D3A5`), Sky Cyan (`#5BC8E8` for Testosterone), Blush Pink (`#F1A4B8` for Estradiol), glowing astral halos, Cinzel decorative brand wordmark, Cormorant Garamond display headings, and Plus Jakarta Sans body typography.
  - **Dreamy Celestial Splash & Launch Experience (`lib/ui/splash.dart`, `lib/main.dart`, `android/app/src/main/res/`):** Full-screen starry night backdrop (`arcane_astral_bg.jpg`), glowing celestial crescent moon emblem with orbital rings, LUNERA wordmark, starlight diamond divider, and inspiring tagline `"YOUR JOURNEY, YOUR PACE."` with a smooth 1.5-second entrance cross-fade, paired with a solid `#171A35` cold-launch theme.
  - **Authentic Celestial Iconography Suite (`assets/icons/celestial/`, `assets/icons/`, `lib/ui/shell.dart`, `docs/images/icons/`):** 42 authentic celestial sprite icons sliced to 160×160 square transparent canvases with symmetrical padding, powering the bottom navigation dock, feature highlights, and lore storytelling.
  - **Ornate Celestial Profile Avatar Frame (`assets/images/avatar_frame_celestial.png`, `lib/profile.dart`):** Circular avatar framing with golden crescent moon crest, astral filigree, hanging stars, amethyst lotus accents, and centered auto-scaling overlays across Home, More, and Profile headers.
  - **Decoy Calculator Lock & Wall o' Pay Keypad (`lib/ui/lock_screen.dart`, `lib/lock.dart`):** Covert functional calculator camouflage concealing the PIN lock screen, paired with Wall o' Pay-inspired 72×72 circular keypad buttons, gold starlight borders (`#E8D3A5`), 14px glowing starlight indicators with 180ms easeOutCubic transitions, and discreet masked push notifications.
  - **Combination Medication Support (`lib/models.dart`, `lib/ui/sheets.dart`, `lib/sim.dart`, `lib/ui/history.dart`):** Per-dose `secondaryDose` overrides in `DoseLog`, dual dosage inputs in `DoseSheet`, inline "+ Add combination medication" configuration, and dual-curve pharmacokinetic simulation for combination therapies.
  - **Guided Calm Injection Assistant (`lib/ui/guided_injection.dart`, `lib/ui/sheets.dart`):** Step-by-step injection ceremony with breathing circles, countdown timers, angle guides, and responsive scrollable layouts.
  - **Restock Pickup Assistant (`lib/ui/supplies.dart`):** Smart logistics assistant generating Hold-at-Location courier templates and discreet pharmacy pickup notes.
  - **Immersive "About Lunera" Sheet (`lib/ui/about_sheet.dart`):** Full-fledged modal sheet presenting Lunera's guiding philosophy, circled cosmic MoonLogo, 4 Lore Pillars (Moon Phase Rhythms, Celestial Sanctuary, Guiding Star, Arcane Astral Canvas), core architectural principles, and open-source changelog access.

### Changed
- **Comprehensive UI/UX Streamlining Across All Application Hubs:**
  - **Home Dashboard (`lib/ui/home.dart`):** Compact hero layout with precision radial cycle dial, overdue alert banners, quick mood logging, and direct calendar bridge links.
  - **Hormone Levels & PK Simulations (`lib/ui/levels.dart`):** Streamlined minimal feed cards with sparklines and target status badges, moving deep analytical charts and period filters to the full `HormonePage`.
  - **Dose Logging & Injection Site Selection (`lib/ui/sheets.dart`):** Replaced bulky interactive body maps in `DoseSheet` ("Catat Suntikan" & "Ubah Catatan") with lightweight, responsive site chips (`Wrap` of `FilterChip`), reserving the full 2D interactive anatomical silhouette map for `SiteRotationSheet`.
  - **Settings & More Hub (`lib/ui/settings_page.dart`, `lib/ui/more.dart`):** Removed redundant appearance cards, priority-ordered settings sections, streamlined hormone units into compact choice chips, elevated contrast on all subtitles (`Pastel.mist`), and tactile haptic feedback across all controls.
  - **Calendar & Timeline (`lib/ui/calendar.dart`, `lib/ui/history.dart`):** Arcane Astral weekly day selector card with instant "Today" shortcut, daily completion chips, serene rest-day empty states, and high-contrast log histories.
- **Revamped Landing Page & Web Showcase (`docs/`):**
  - Modernized showcase with dual-layer smartphone hardware chassis architecture (Phone A: Home Screen, Phone B: Levels Screen) with Wall o' Pay-style metallic titanium rims, OLED display bezels, diagonal sheen reflection, and canonical in-app demo data.
  - Full-width solid acrylic midnight surface with deep backdrop blur and 2.5px radiant celestial gold horizon separators for both header and footer.
  - Direct APK download integration pointing to official GitHub Releases.

### Fixed
- **Biometric & PIN Lock Lifecycle Stabilization (`lib/lock.dart`, `lib/ui/lock_screen.dart`):** Eliminated OS prompt collisions during screen-off (`stickyAuth: false`), added auto-lock suppression (`suppressLockDuring`) with a 3-second grace window during photo picking and file backup/restore, and sub-second debounce protection.
- **Seamless Page Route Transitions (`lib/theme.dart`):** Configured transparent transition scrims and backgrounds, preventing the background wallpaper from flashing opaque purple during route navigation.
- **Layout Overflow Resilience (`lib/ui/site_map.dart`, `lib/ui/guided_injection.dart`, `lib/ui/levels.dart`):** Wrapped titles, technique chips, site rotation chips, and health status indicators in `Wrap`, `Expanded`, and ellipsis to eliminate RenderFlex overflow on narrow devices and localized text.

## [1.11.50] - 2026-11-09

### Added
- **Ornate Celestial Profile Avatar Frame (`assets/images/avatar_frame_celestial.png`, `lib/profile.dart`):**
  - Integrated an enchanting fantasy circular avatar frame featuring a golden crescent moon crest, starry astral filigree, delicate hanging stars, amethyst lotus flowers, and a radiant star gem brooch.
  - Enhanced `UserAvatar` with automatic frame overlay scaling (`size * 1.35`) and centered alignment, framing both custom profile photos and fallback initial avatars seamlessly across Home, More, and Profile pages.
  - Harmonized ambient glow in More page hero profile card by removing harsh static borders and allowing the celestial frame to shine naturally with warm honey gold and amethyst halos.

## [1.11.49] - 2026-11-09

### Changed
- **Enhanced More and Settings UI (`lib/ui/more.dart`, `lib/ui/settings_page.dart`):**
  - **Expansive Feature Hub Header**: Updated `More` title to full `display(40)` Cormorant Garamond typography.
  - **Elevated Typography Contrast**: Replaced low-opacity muted subtitle text throughout all settings and hub tiles with high-contrast `Pastel.mist` (85% opacity) and crisp white titles for effortless legibility on dark velvet surfaces.
  - **Tactile Haptic Feedback**: Embedded subtle haptic pulses across all interactive controls: navigation tiles, tab selectors, reminder switches, unit choice chips, site rotation buttons, and cloud backup actions.

## [1.11.48] - 2026-11-09

### Changed
- **Streamlined Calendar & History UI (`lib/ui/calendar.dart`, `lib/ui/history.dart`):**
  - **Weekly Navigator Card**: Anchored the week selector and month navigation bar inside a dedicated Arcane Astral card (`cardBox`) with glowing day indicators, subtle today borders, and an instant "Today" shortcut button to jump back when browsing past or future dates.
  - **Selected Day Status Header**: Added clear daily completion badges (`Completed` in mint, `{0} pending` in amber) beside the localized date header.
  - **Serene Empty State**: Replaced bare empty text with a peaceful Arcane Astral night-sky card (`iconBadge(Icons.nightlight_round, Pastel.lilac)`) indicating rest days with comforting guidance.
  - **History & Log Tile Refinements**: Elevated typography contrast on dosage log cards (`Colors.white` title, `Pastel.mist` subtitle), styled empty history with an icon badge, and added tactile haptic feedback (`HapticFeedback.selectionClick`, `lightImpact`, `mediumImpact`) across tab changes, date taps, week navigation, and log actions.
- **Indonesian Localization (`lib/l10n_id.dart`):**
  - Added translations for `Today, {0}`, `Previous week`, `Next week`, `Completed`, `{0} pending`, `No doses scheduled`, `Enjoy your rest day or log a dose manually if needed.`, `No history entries yet`, and `Doses you log will show up here with full administration history.`.

## [1.11.47] - 2026-11-09

### Changed
- **Decluttered & Streamlined Levels Screen UI (`lib/ui/levels.dart`):**
  - Expansive header layout: separated `Levels` title onto its own line with Cormorant Garamond typography and placed `Add Lab Result` (with glowing `C.peony`) and `Insights` into a balanced dual action bar.
  - Eliminated duplicate hormone cards: prevented hormones with active PK simulations from redundantly rendering standalone lab summary cards beneath their simulation panels, reserving `Blood Tests & Lab Markers` exclusively for non-simulated blood markers.
  - Simplified compact `LevelPanel`: streamlined the primary chart cards by tucking calibration options, retrospective date paginators, and deep clinical disclaimers into the dedicated full-page `HormonePage`, keeping the main dashboard clean and focused.
  - Added target range indicator badges (`In range`, `Below target`, `Above target`) and latest lab result quick info directly inside the simulation panel header.
  - Elevated card styling and contrast across lab result histories and added tactile haptic feedback (`HapticFeedback.selectionClick`, `lightImpact`, `mediumImpact`) across chart controls, time range pill tabs, date pickers, and lab sheets.
- **Indonesian Localization (`lib/l10n_id.dart`):**
  - Added translations for `Add Lab Result`, `Blood Tests & Lab Markers`, `No level data yet`, `Lab Results History`, `View lab history & calibrate`, `Latest lab: {0} {1} ({2})`, `estimated`, and `target`.

## [1.11.46] - 2026-11-09

### Changed
- **Streamlined Home Dashboard (`lib/ui/home.dart`):**
  - Eliminated visual clutter and redundant slot repetition: removed duplicate today's slot tiles beneath active dose dials and decommissioned bottom 7-day schedule list in favor of an elegant, focused bridge link to the dedicated Calendar tab.
  - Replaced expansive missed dose tiles with a sleek, high-priority `_OverdueAlertBanner` paired with a focused `_showOverdueSheet` for catching up on or skipping missed doses in one place.
  - Compacted supply alert notifications into an informative, single-line alert banner with direct access to the Supplies tab.
- **Enhanced Contrast & Visual Accessibility (`lib/ui/home.dart`, `lib/ui/journal.dart`, `lib/ui/calendar.dart`):**
  - Elevated secondary text and icon opacities across dark velvet cards using `Pastel.mist` and `Pastel.cream` with high contrast ratios for effortless legibility.
- **Tactile Haptic Feedback & Micro-Interactions:**
  - Added subtle haptic pulses across dose logging (`HapticFeedback.lightImpact`), dial interactions, quick mood logging, skip confirmations, and bottom navigation tab transitions (`HapticFeedback.selectionClick`).
- **Hero Avatar Transition:**
  - Connected the Home screen avatar to the Profile page using a smooth Hero animation transition.

## [1.11.45] - 2026-11-09

### Changed
- **Supplies Screen Header & Dual Action Bar Relocation (`lib/ui/supplies.dart`):**
  - Restructured the header of `SuppliesPage` by moving the action buttons out of the title row, giving the `Supplies` title expansive breathing room with its classic Cormorant Garamond typography.
  - Positioned the primary `Add Supply` button (`FilledButton.icon` in glowing amethyst `C.peony`) and secondary `Pickup Assistant` button (`OutlinedButton.icon` with delicate `#D6B277` starlight border and frosted indigo backing) into a balanced, dual-button action row immediately below the header.
  - Updated Indonesian localization with dedicated keys for `Add Supply` (`Tambah Stok`).

## [1.11.44] - 2026-11-09

### Changed
- **Web Landing Page Architecture & In-App UI Revamp (`docs/index.html`, `docs/style.css`, `docs/script.js`):**
  - **Removed Brand Identity Section:** Decommissioned the dedicated `#brand` section and its navigation anchor, streamlining the landing page experience towards core clinical features, interactive showcases, and downloads.
  - **Revamped Hero Mockup to Match In-App Home Screen (`lib/ui/home.dart` & `lib/ui/shell.dart`):**
    - Redesigned the hero mobile mockup from the ground up to faithfully reflect Lunera's actual UI components.
    - Added the personalized greeting header ("Good evening, Lunera"), daily wellness motto ("Take a moment for yourself today."), real-time dynamic date, quick action add button (`+`), and glowing circular `UserAvatar`.
    - Transformed the medication card into Lunera's authentic `DoseCard` structure: dual-column layout with a 100x100 precision dial on the left (completed days in mint, active cycle in lavender, idle days pudar, center countdown), alongside therapy dosage badge (`7.5 mg`), recurrence tag (`Every 7 days`), and dynamic site rotation hint (`next: Right thigh`).
    - Added full-fidelity action buttons: primary "Log injection" stadium button paired with the "Guided Calm Injection" companion button.
    - Updated the floating Arcane Astral dock to match the exact in-app tab order: *Levels*, *Calendar*, raised glowing *Home* center star, *Supplies*, and *More*.
  - **Dynamic Time-of-Day Greeting (`docs/script.js`):** Mockup greeting automatically adapts between "Good morning,", "Good afternoon,", and "Good evening," according to the visitor's local system time.

### Added
- **Featured Injection Site Map & Guided Calm Injections on Web Showcase (`docs/index.html`, `docs/style.css`):**
  - Added dedicated clinical feature cards for **Interactive Injection Site Map & Tissue Rest** and **Guided Calm Injections** in the core Features Grid.
  - Added a new interactive **Site Rotation & Tissue Rest** preview card in the Showcase section displaying site recovery metrics and optimal injection rotation recommendations.

## [1.11.43] - 2026-11-09

### Added
- **"About Lunera" Immersive Arcane Astral Modal Sheet (`lib/ui/about_sheet.dart`, `lib/ui/settings_page.dart`, `lib/ui/more.dart`):**
  - Re-architected "About Lunera" from a basic 3-line alert dialog into a rich, full-fledged draggable modal bottom sheet inspired by Wall o' Pay.
  - **Brand Header Card:** Displays the illuminated celestial crescent moon emblem (`MoonLogo(size: 76)`), Cinzel wordmark, version tag (`v1.11.43 • Release`), and italicized brand tagline.
  - **Mission / Lore Quote Card:** Features a highlighted blockquote with starlight gold quotes celebrating mindful hormone tracking and body harmony.
  - **4 Celestial Lore Pillars:** Detailed cards explaining the philosophy behind Lunera's identity—*The Moon Phase Rhythms*, *The Celestial Sanctuary*, *The Guiding Star*, and *The Arcane Astral Canvas*.
  - **Core Principles:** Clearly breaks down Offline-First Architecture, Biometric & Privacy Guard, Clinical Pharmacokinetics, and Smart Site Rotation.
  - **Medical Disclaimer & Project Metadata:** Outlines responsible clinical guidance and provides clickable links to the open-source repository and direct access to the Version Changelog sheet.
  - Integrated into both `SettingsPage` (under About & Support) and `MorePage` (under System).

## [1.11.42] - 2026-11-09

### Fixed
- **Bilingual Leak Prevention & Full Localization Audit (`lib/l10n_id.dart`, `lib/ui/`):**
  - Resolved English string leaks in Indonesian language mode by adding 40 missing translations across Settings, Profile, Body Measurements, and Home (e.g. `'Preferences'`, `'Reminders & Privacy'`, `'Sample Data'`, `'Home Screen Widgets'`, `'Active'`, `'Sign out'`, `'Height (cm)'`, `'Notes (optional)'`, and disclaimer texts).
  - Fixed malformed plural key `'{0?d} ago'` in Home dial card (`lib/ui/home.dart`) by updating it to `'{0?day|days} ago'` with full singular/plural support in both English and Indonesian.
  - Fixed double-escaped newlines in `lib/l10n_id.dart` that prevented data merge and courier pickup tip strings from matching their lookup keys.
  - Wrapped previously hardcoded labels in `tr()`: Data header and panel tags (`lib/ui/data_page.dart`), profile error toast and nickname hint (`lib/ui/profile_page.dart`), and signup text field labels (`lib/ui/auth.dart`).
  - Restored `Every Phase, Your Own.` brand tagline on `SplashPage` (`lib/ui/splash.dart`) to ensure visual and test suite consistency.

## [1.11.41] - 2026-11-09

### Changed
- Removed the forced 2.4-second splash screen delay on app launch. The splash screen now only appears while Firebase Auth is loading, then immediately transitions to the main content.
- Simplified `SplashPage` from 262 lines (dual animation controllers, sequenced intro, pulse glow, starlight loading bar) to a ~75-line static `StatelessWidget` with logo halo and brand name — appropriate for its now sub-second display time.
- Extracted `_NavBar` widget from `Shell` for clearer separation of navigation bar rendering.
- Extracted `_ExitDialog` widget from `Shell` for cleaner exit confirmation dialog ownership.

## [1.11.40] - 2026-11-09

### Changed
- **Revamped Arcane Astral Splash & Loading Screen (`lib/ui/splash.dart`, `lib/main.dart`):**
  - Replaced the legacy vector lake/mountain splash screen with an enchanting celestial nocturnal loading sequence featuring the Arcane Astral cosmic backdrop (`arcane_astral_bg.jpg`) and atmospheric scrims.
  - Added an illuminated circular orbital aura with dual-radial gradients (amethyst and celestial honey gold) and subtle breathing pulse animation.
  - Featured the Cinzel brand wordmark (`appName`), gold starlight ornament (`✦`), and Cormorant Garamond tagline (`tr('Every Phase, Your Own.')`).
  - Implemented an animated starlight shimmer loading bar with glowing pill gradient for seamless loading feedback.
  - Updated `AuthGate` in `lib/main.dart` so intermediate loading states render the celestial `SplashPage` rather than a blank scaffold with a raw spinner.
- **Updated In-App Celestial Crescent Moon Emblem (`assets/images/lunera_celestial_logo.png`, `lib/theme.dart`):**
  - Integrated the new high-resolution celestial crescent moon emblem with starry interior, golden crescent contour, and orbital rings for all in-app logo usages (`MoonLogo`, `WelcomePage`, `SignInPage`, `LockScreen`, and settings dialogs).
  - Preserved the existing Android home screen launcher icons (`ic_launcher.png`) untouched per user instructions.

## [1.11.39] - 2026-11-08

### Changed
- **Web Landing Page & Showcase Arcane Astral Overhaul (`docs/index.html`, `docs/style.css`, `docs/script.js`):**
  - Revamped the public landing page and GitHub Pages showcase to fully match Lunera's Arcane Astral design system.
  - Replaced legacy flat crescent SVG with the celestial planetary moon emblem (`docs/images/logo.png`, `docs/images/icon.png`) with luminous halo filter.
  - Integrated the 3-tier typography system: **Cinzel** for the brand wordmark, **Cormorant Garamond** for hero titles, display headers, greetings, and cycle numbers, and **Manrope** for clinical body, cards, and specifications.
  - Styled cards with nocturnal glassmorphism, thin celestial gold borders (`#D6B277`), and atmospheric background scrims over `arcane_astral_bg.jpg`.
  - Added an interactive mobile-style mockup featuring the signature floating navigation dock with 5 custom celestial icons (`nav_calendar.png`, `nav_levels.png`, `nav_home.png`, `nav_supplies.png`, `nav_more.png`) and the enlarged frameless central Beranda star.
  - Updated the brand visual identity and color palette specimen to showcase Celestial Gold, Nocturnal Midnight, Surface Indigo, Pastel Lavender, and Mint.

## [1.11.38] - 2026-11-08

### Changed
- **Revamped Celestial Exit & Application Update Cards (`lib/ui/shell.dart`, `lib/update_checker.dart`):**
  - Revamped the exit confirmation modal dialog (`_showExitDialog` in `lib/ui/shell.dart`) into an Arcane Astral celestial card featuring velvet midnight surface (`C.deepCard`), delicate starlight gold borders (`#D6B277`), a glowing halo power emblem with dual-radial gradients, soft reassuring copy, and refined frosted/glowing action buttons.
  - Upgraded the application update dialog (`showUpdateDialog` in `lib/update_checker.dart`) into an Arcane Astral release announcement card featuring glowing starburst badge, version transition chip (`vCurrent ➔ vLatest`), velvet scrollable release notes container with custom scrollbar, and glowing `Update Now` download action button.

## [1.11.37] - 2026-11-08

### Changed
- **Revamped Celestial PIN Security & Lock Screen (`LockScreen`, `PinPad`, `_PinFlow` in `lib/ui/lock_screen.dart`):**
  - Replaced legacy `NightScene` in PIN unlock and PIN setup screens with the celestial Arcane Astral backdrop (`AuthScene`) featuring atmospheric starlight scrims.
  - Upgraded `PinPad` with glowing animated celestial orb indicators (scaling up to 16px with lilac blur glow when entered).
  - Redesigned circular keypad keys with delicate frosted-glass borders, tactile haptic response, starlight highlight splashes, and international letter markings (ABC, DEF, etc.).
  - Added soft glowing halo container around the brand moon emblem and streamlined error message badges with warning icons.

## [1.11.36] - 2026-11-08

### Changed
- **Arcane Astral Celestial Authentication Background (`AuthScene` in `lib/ui/auth.dart`):**
  - Replaced legacy `LakeScene` and `NightScene` in authentication views (`WelcomePage`, `SignInPage`, and `SignUpPage`) with the high-resolution Arcane Astral celestial artwork (`assets/images/arcane_astral_bg.jpg`).
  - Implemented `AuthScene` with deep atmospheric gradient scrims and contrast compensation, ensuring optimal typography readability, form accessibility, and seamless visual consistency with Lunera's nocturnal sanctuary design language.

## [1.11.35] - 2026-11-08

### Changed
- **Arcane Astral Typography Hierarchy (`lib/theme.dart`, `lib/ui/splash.dart`):**
  - Integrated **Cinzel** for the Lunera brand logo, wordmarks, and splash screen brand identity.
  - Applied **Cormorant Garamond** across decorative headings, hero numbers, and page titles (`display()`).
  - Switched the entire Android UI body, input fields, labels, and chips to **Manrope** (`manropeTextTheme`) for clinical clarity.
- **New Celestial Crescent Moon App Icon & Splash Screen Artwork (`android/app/src/main/res/`, `assets/images/`, `lib/theme.dart`, `web/`, `docs/`):**
  - Updated all Android launcher mipmap icons (mdpi, hdpi, xhdpi, xxhdpi, xxxhdpi) to the new high-resolution celestial crescent moon emblem with orbital rings.
  - Updated web icons, favicons, and documentation brand images.
  - Upgraded in-app `MoonLogo` to render the celestial emblem across Splash, Lock Screen, Welcome, and About dialogues with graceful vector fallback.

## [1.11.34] - 2026-11-08

### Changed
- **Subtle Celestial Gold Card Borders & Slimmer Navbar Dock (`lib/theme.dart`, `lib/ui/shell.dart`, `lib/ui/more.dart`):**
  - Updated card border styling (`cardBox`, `AppCard`, and hero profile card) with a refined, delicate gold starlight tint (`#D6B277`).
  - Slimmed down the floating navbar capsule: reduced outer vertical padding, reduced inner padding, set a sleeker 26px corner radius, and proportioned icons for a more compact and elegant profile.

## [1.11.33] - 2026-11-08

### Changed
- **Frameless Full Celestial Home Navbar Icon (`lib/ui/shell.dart`):**
  - Removed artificial container border, background, and double-ring frame from the center Beranda (Home) button.
  - Rendered the celestial 8-point astrological star artwork full-size at 56x56 with active scaling and ethereal gold/peony halo drop-shadows.

## [1.11.32] - 2026-11-08

### Changed
- **Custom Celestial Navbar Icons & Prominent Center Home Button (`lib/ui/shell.dart`, `assets/icons/`, `pubspec.yaml`):**
  - Integrated high-resolution sliced celestial icon assets across all navigation tabs (Line Chart for Levels, Celestial Calendar for Calendar, Medication Pill for Supplies, and Profile Silhouette for More).
  - Redesigned and enlarged the center Beranda (Home) button into a 58px floating circular orb (elevated by 12px) with gold & amethyst halo glows, inspired by the center-docked action button from Pay o' Wall.
  - Added graceful asset fallback handling for headless test runners and widget test suites.

## [1.11.31] - 2026-11-08

### Added
- **Arcane Astral Wallpaper Backdrop (`assets/images/`, `lib/theme.dart`, `pubspec.yaml`):**
  - Integrated full-bleed Arcane Astral celestial artwork featuring an astrological clockwork dome, crescent moon, and temple sanctuary.
  - Layered with an atmospheric dark scrim gradient (0.58 to 0.85 opacity) ensuring cards, dials, and text retain optimal contrast and eye comfort.
  - Registered asset bundle directory in `pubspec.yaml` with graceful fallback handling for headless test environments.

## [1.11.30] - 2026-11-08

### Changed
- **Unified All-Dropdown Therapy Form Experience (`lib/ui/sheets.dart`):**
  - Fully transformed therapy category, administration route, injection method, patch unit type, combination categories, and repeat schedule into cohesive, styled `DropdownButtonFormField` controls.
  - Eliminated visual clutter and vertical scroll sprawl across the modal sheet, replacing multi-line wrapping choice chips with tidy, single-row inputs.
  - Converted custom pharmacokinetic simulation profile selectors into styled dropdowns when custom formulas are used.
  - Added Indonesian localization keys for therapy categories, injection methods, and repeat schedule definitions.

## [1.11.29] - 2026-11-08

### Changed
- **Streamlined Therapy Sheet with Active Compound Dropdown (`lib/ui/sheets.dart`):**
  - Replaced sprawling multi-row choice chips for active compounds with a clean, single-line `DropdownButtonFormField`.
  - Retained fast one-tap category chips at the top while dynamically updating the active compound dropdown options.
  - Automatically hid redundant pharmacokinetic (`pk`) simulation profile chips when a standard preset compound is selected, dramatically reducing vertical form clutter.
  - Applied the same streamlined single-line dropdown to secondary active compounds in combination medications.

## [1.11.28] - 2026-11-08

### Added
- **Standardized Active Compound Presets (`lib/models.dart`):**
  - Introduced `CompoundPreset` catalog (`compoundPresets`, `compoundsFor()`, `compoundOf()`) providing predefined active chemical compounds and esters across Estradiol, Testosterone, Progesterone, and Anti-androgens / Blockers.
  - Added Anti-androgen / Blocker category (`blocker`) to therapy molecule classification and presets.
  - Extended `Therapy` model with optional `compound` and `secondaryCompound` attributes, fully serialized across JSON and Firestore backups.
- **Active Compound Picker & Brand Name Separation (`lib/ui/sheets.dart`):**
  - Added interactive active compound chips in `TherapySheet` displayed directly under category selection.
  - Selecting an active compound automatically configures standard administration routes, default simulation profile (`pk`), and initial product name.
  - Added secondary active compound chip selection for combination treatments (e.g., Cyclofem containing Estradiol cypionate and Medroxyprogesterone acetate).
  - Clarified separation between user-customized Product/Brand names (e.g. Progynova, Androcur, Utrogestan) and active pharmaceutical ingredients.
- **Bilingual Terminology & Localization (`lib/l10n_id.dart`):**
  - Added comprehensive Indonesian translations for all active chemical compounds, anti-androgen options, and form labels.
- **Unit Testing Suite (`test/models_test.dart`):**
  - Added comprehensive unit tests covering active compound catalog retrieval across all categories and serialization fidelity in `Therapy`.

## [1.11.27] - 2026-11-08

### Changed
- **Home Header Refinements (`lib/ui/home.dart`):**
  - Removed the decorative heart symbol `(♡)` from the greeting banner to keep the user nickname clean.
  - Scaled user display name font size to 22pt with single-line truncation and added 12px right padding to prevent overlapping with header action buttons on compact screens.

## [1.11.26] - 2026-11-08

### Changed
- **Arcane Astral Profile Hero Card on More Page (`lib/ui/more.dart`):**
  - Redesigned the profile header into a centered cosmic hero card featuring a glowing celestial halo avatar, bold typography, identity subtitle, and top-right quick Settings gear action.
- **Direct Profile Navigation from Home Avatar (`lib/ui/home.dart`):**
  - Tapping the user avatar in the Home page header now navigates directly to `ProfilePage` for instant identity management.
- **Reordered Navigation Bar & Star Icon Assignment (`lib/ui/shell.dart`, `lib/repo.dart`):**
  - Swapped positions of Home and Levels in the floating navigation dock.
  - Beranda (Home) is now the prominent center button adorned with the 8-point astrological star (`CompassStarPainter`).
  - Levels is now positioned as tab 0 featuring clinical insights iconography (`Icons.insights_rounded`).
  - Updated default active shell tab to Home (index 2) and adjusted intra-app navigation links accordingly.

## [1.11.25] - 2026-11-08

### Changed
- **Compact Dose Cards & Prioritized Home Feed (`lib/ui/home.dart`):**
  - Re-engineered `DoseCard` into a compact, horizontal 100px dial card, reducing vertical height by over 50% while preserving cycle countdown, site recommendations, and direct logging actions.
  - Upgraded `DialPainter` and `HourDialPainter` with responsive tick scaling to render crisply at compact dimensions.
  - Restructured Home dashboard cards by clinical urgency and daily action priority:
    1. Supply and Expiry Alerts (`AlertsCard`)
    2. Missed / Overdue Doses (`section(tr('Missed'))`)
    3. Active Therapy Action Cards (`DoseCard`)
    4. Today's Scheduled Slots (`section(tr('Today'))`)
    5. Clinical Pharmacokinetics Trends (`WeekCard`)
    6. Daily Emotional Check-in (`MoodQuickCard`)
    7. Upcoming 7-Day Lookahead (`section(tr('Next 7 days'))`)

## [1.11.24] - 2026-11-08

### Changed
- **Unified Signature Aesthetic & Phase Accent Deprecation (`lib/ui/settings_page.dart`, `lib/theme.dart`):**
  - Consolidated app styling into the single bespoke **Arcane Astral** aesthetic, removing the redundant Phase Accent picker chips from Settings.
  - Redesigned the Appearance card in Settings with an elegant preview showcase highlighting the 5 core swatches of the Arcane Astral palette.
  - Locked `applyAccent` to permanently enforce the signature Mystical Amethyst and Celestial Honey Gold theme systemwide while preserving database backward compatibility.

## [1.11.23] - 2026-11-08

### Changed
- **Arcane Astral Floating Navigation & Compass Starburst (`lib/ui/shell.dart`, `lib/theme.dart`, `lib/ui/home.dart`):**
  - Transformed bottom navigation into a floating frosted glass pill dock with 32px rounded curvature, deep velvet starlight shadows, and starlight purple contour borders.
  - Introduced custom `CompassStarPainter` rendering an 8-point astrological celestial compass star for the center Levels tab with active starlight halo and cream highlights.
  - Polished Home screen hero greeting with delicate phase heart (`♡`), starlight subtitle (*"Take a moment for yourself today."*), and improved typography hierarchy.

## [1.11.22] - 2026-11-08

### Changed
- **Arcane Astral Hormone Trend & Clinical Visualizations (`lib/theme.dart`, `lib/ui/home.dart`, `lib/ui/levels.dart`, `lib/ui/journal.dart`):**
  - Introduced `hormoneColor(hormoneId)` theme token mapping Estradiol (E2) to Mystical Amethyst (`#9E7CC6`), Progesterone (P4) to Celestial Honey Gold (`#F1BA79`), and Testosterone to Periwinkle Astral Sky (`#B5DCFD`).
  - Upgraded Home `WeekCard` to **Hormone Trend** with multi-hormone concurrent curve rendering, color-coded legend, starlight now-line, and one-tap quick jump to the Levels tab.
  - Modernized hormone sparklines and PK simulation curves with smooth curved interpolation and gradient shading.
  - Harmonized clinical target ranges and adherence indicators to Sage Astral Mint (`Pastel.mint`, `#8EE3C3`) for *"Within range"* and logged doses.
  - Updated journal `moodColor` to align with Arcane Astral warm amber highlights for joyful moods.

## [1.11.21] - 2026-11-08

### Changed
- **Arcane Astral Design System & Color Palette (`lib/theme.dart`):**
  - Transformed Lunera's primary color system to the bespoke **Arcane Astral** palette (*Fantasy • Classic • Sophisticated*).
  - Upgraded atmospheric canvas to Deep Astral Midnight (`#120E2E` – `#19143F`) and surfaces to Velvet Arcane Glass (`#201A4B`) with luminous starlight contours (`#45397A`).
  - Introduced **Mystical Amethyst** (`#9E7CC6`) as the signature primary accent alongside **Celestial Honey Gold** (`#F1BA79`) and **Moonlight Cream** (`#FCE3BD`).
  - Refined `Pastel` and `C` design tokens with full compliance for `C.surface`, `C.midnight`, `C.lavender`, `C.indigo`, and `C.moonlight`.
  - Enhanced `MoonLogo` with warm moonlight cream lunar body and arcane lilac orbit ring.

## [1.11.20] - 2026-11-08

### Added
- **Wall o' Pay-Inspired Care & Feature Hub (`MorePage`):**
  - Redesigned the 5th tab (`MorePage`) into a clean, purpose-driven Feature Hub organizing Lunera's health and therapy capabilities into distinct, thematic card sections with colored icon badges (`iconBadge`).
  - Added **Health & Journey** section grouping *Insights & Patterns*, *Body & Changes (Journal Physical Milestones)*, and *Site Rotation & Health (Anatomical Map & Tissue Resting Tracker)*.
  - Added **Care & Assistant Tools** section featuring *Guided Calm Injection* (interactive step-by-step calming injection procedure with breathing exercise and 30-second drying timer) and *Discreet Pickup Assistant* (Hold-at-Location courier address generator for privacy).
  - Added **System** section providing a single, clear entry point into the comprehensive *Settings* control center.
- **Unified Design System Components (`lib/theme.dart`):**
  - Introduced `AppCard`, `SectionHeader`, and `iconBadge` reusable components in `lib/theme.dart` matching Lunera's nocturnal velvet surface (`C.deepCard`), moonlight borders, and pastel accent highlights (`Pastel.lilac`, `Pastel.rose`, `Pastel.mint`, `Pastel.sky`, `Pastel.butter`).

### Changed
- **Comprehensive Settings & Control Center (`SettingsPage`):**
  - Re-architected `SettingsPage` to adopt Wall o' Pay's all-in-one settings structure, consolidating preferences and system controls without redundant sub-screens.
  - Integrated live **Security & Privacy Lock** card showing real-time App PIN & Biometric status, timeout duration, and decoy calculator indicator.
  - Integrated **Cloud Sync & Storage** section displaying live Firebase Cloud Firestore status, auto-sync indicator, and one-tap cloud backup creation.
  - Integrated **Manual Backup & Export** section with direct JSON backup file export & import (merge/replace options) and links to snapshot history.
  - Consolidated Preferences (Language), Appearance (Phase accents), Reminders & Notification Privacy (lockscreen masking), Therapy & Clinical units, and About & Support (version check with NEW badge, changelog, GitHub repo, medical disclaimer).

## [1.11.19] - 2026-11-08

### Fixed
- **Injection Site Map Layout & Modal Sheet Stability:**
  - Fixed an unconstrained horizontal layout assertion failure (`RenderFlex children have non-zero flex but incoming width constraints are unbounded`) inside `InjectionSiteMap` when embedding `PillTabs` within a parent `Row`.
  - Wrapped `PillTabs` in `Expanded` and set `MainAxisSize.min` on the rotation health summary pill to prevent layout crashes that caused UI thread freezes (Android ANR / "Lunera Dev isn't responding") and dark opacity overlay hangs when opening the "Log injection" sheet.
  - Replaced unsafe `AsyncValue.value` reads with `valueOrNull` in `DoseSheet` and `SiteRotationSheet` to safeguard against unhandled Riverpod stream error states.
  - Wrapped `SiteRotationSheet` in a `SingleChildScrollView` to prevent viewport bottom overflows on compact displays.
  - Added comprehensive automated widget tests covering `InjectionSiteMap`, `DoseSheet` site rotation interactions, `SiteRotationSheet`, and `CalmInjectionSheet`.

## [1.11.18] - 2026-11-08

### Added
- **Dedicated Debug & Release Build Variants (Side-by-Side Installation):**
  - Configured `applicationIdSuffix = ".debug"` and `versionNameSuffix = "-debug"` in `android/app/build.gradle.kts`, enabling side-by-side installation of the debug build (`com.example.ritme.debug`) alongside the production release (`com.example.ritme`).
  - Added multi-client Firebase configuration in `android/app/google-services.json` supporting both release and debug package identifiers.
  - Implemented distinct Android app launcher labels via resource overlays: "Lunera Dev" for debug builds and "Lunera" for production releases.
- **In-App Developer Indicators & Flexible Privacy Shield:**
  - Added a subtle `DEV` pill badge in `HomePage` during debug mode (`kDebugMode`).
  - Updated `SettingsPage` to distinguish debug builds from production releases.
  - Added automatic Privacy Shield (`FLAG_SECURE`) bypass in `Lock.setSecureScreen` during debug mode, allowing developers to capture screenshots and record tests unimpeded.

## [1.11.17] - 2026-11-08

### Added
- **Android Privacy Shield (`FLAG_SECURE`):**
  - Added native Android window protection in `MainActivity.kt` via MethodChannel (`setSecureScreen`), preventing sensitive medical data leakage in Recent Apps / App Switcher previews and blocking screenshots.
  - Added `privacyShield` state to `AppLockState` and persistence in `lib/lock.dart`, automatically applying `FLAG_SECURE` upon application startup.
  - Added a dedicated "Privacy Shield" toggle in `SecurityPage` (`lib/ui/security_page.dart`) with Indonesian translation support.

### Changed
- **Device Security Parity & Cleanup:**
  - Synchronized secure screen lifecycle so disabling app security automatically releases `FLAG_SECURE`.

## [1.11.16] - 2026-11-08

### Added
- **Debounced Background Auto-Sync Queue (`lib/repo.dart`):**
  - Implemented centralized background auto-sync scheduling with a 1,500ms debounce interval (`scheduleDebounceSync`), coalescing rapid successive writes into a smooth background sync cycle.
  - Added reactive `SyncState` and `syncStateProvider` to track synchronization status (`idle`, `syncing`, `synced`, `error`), pending mutation counts, and last synced timestamp.
- **Auto-Sync Status Indicator in Data Management (`lib/ui/data_page.dart`):**
  - Integrated real-time background sync status pill and timestamp in `DataPage` with full Indonesian localization.

### Changed
- **Non-Blocking Safe Writes (`lib/repo.dart`):**
  - Wrapped all repository write mutations (`addTherapy`, `logDose`, `adjustSupply`, `addJournal`, `addMeasurement`, etc.) in `_safeWrite`, enforcing a 4-second bounded timeout so offline usage commits instantly to Firestore's local cache without freezing the UI thread.

## [1.11.15] - 2026-11-08

### Added
- **Interactive Profile Photo Cropper (`lib/ui/profile_page.dart`):**
  - Added pure Flutter circular avatar cropper (`ProfilePhotoCropPage`) featuring pan gestures, pinch-to-zoom (0.8x to 4.0x), 90-degree clockwise rotation, and rule-of-thirds grid guides without external heavy native image cropping libraries.
  - Implemented `_WhatsAppCropOverlayPainter` with circular mask, guideline grid, and corner focus brackets.
- **Full-Screen Photo Viewer & Action Sheet (`lib/ui/profile_page.dart`):**
  - Added `ProfilePhotoViewPage` for full-screen photo viewing with zoom, pan, and smooth `Hero(tag: 'profile_photo_hero')` transition from the profile avatar.
  - Added modern modal bottom sheet with quick actions for Camera, Gallery, View Photo, and Remove Photo.
- **Indonesian Localization Support (`lib/l10n_id.dart`):**
  - Added comprehensive Indonesian translations for profile photo cropping, viewing, camera/gallery selection, and confirmation dialogues.

### Changed
- **Pre-Decoded Avatar MemoryImage Caching (`lib/profile.dart`):**
  - Cached pre-decoded `MemoryImage` directly within `ProfileState` (`effectiveImage`) to eliminate redundant base64 decoding on repeated widget builds and list scrolling.
- **Enhanced UserAvatar (`lib/profile.dart`):**
  - Added `heroTag` support to `UserAvatar` and integrated light haptic feedback on avatar interactions.
- **Tactile Keypad Haptics (`lib/ui/lock_screen.dart`):**
  - Integrated `HapticFeedback.lightImpact()` across the Moon PIN pad and stealth Decoy Calculator buttons for responsive tactile feedback on every digit tap.

## [1.11.14] - 2026-11-08

### Added
- **Multi-Hormone Pharmacokinetic Simulations (`lib/sim.dart`):**
  - Expanded pharmacokinetic simulation models to support **Testosterone** (`t_enanthate`, `t_cypionate`, `t_propionate`, `t_undecanoate`, `t_gel`) in `ng/dL` and **Progesterone/Progestins** (`p4_oral`, `p4_rectal`, `mpa_susp`) in `ng/mL`, making hormone level curves universal across transfeminine, transmasculine, and TRT regimens.
  - Added helper `pkProfilesFor(hormoneId, route)` to filter simulation profiles dynamically according to selected hormone and administration route.
- **Combination Medication Support (`lib/models.dart`, `lib/ui/sheets.dart`, `lib/sim.dart`):**
  - Added support for dual-component combination medications (such as Cyclofem / Novafem with 5 mg Estradiol Cypionate + 25 mg Medroxyprogesterone Acetate) with `secondaryHormoneId`, `secondaryDose`, `secondaryDoseUnit`, and `secondaryPk`.
  - Updated `intakesFor()` to automatically distribute a single logged dose across both target hormone curves simultaneously with zero double-counting in inventory or reminders.
  - Added "Combination medication" toggle and secondary active ingredient configuration in `TherapySheet`.
- **Adaptive Level Displays (`lib/ui/levels.dart`, `lib/ui/home.dart`, `lib/widget_sync.dart`):**
  - Updated `WeekCard` on Home screen and `LevelPanel` to adaptively display the primary active hormone (Estradiol, Testosterone, or Progesterone) and properly format decimal values for progestins in `ng/mL`.
  - Updated `widget_sync.dart` to recognize secondary combination hormone curves in Android home screen widgets.

## [1.11.13] - 2026-11-05

### Changed
- **Modular Test Suite Architecture (`test/`):**
  - Partitioned monolithic `widget_test.dart` into domain-specific, maintainable test files: `test/models_test.dart`, `test/sim_test.dart`, `test/schedule_test.dart`, `test/security_test.dart`, `test/notifications_test.dart`, and `test/repo_test.dart`.
- **Update Checker Dialog Localization (`lib/update_checker.dart`, `lib/l10n_id.dart`):**
  - Wrapped app update prompts, status messages, and action buttons in `tr()` with complete Indonesian translations.
- **Project Structure & Module Cleanup (`lunera.iml`, `.idea/modules.xml`):**
  - Renamed legacy IDE module descriptor `ritme.iml` to `lunera.iml` and updated project configuration while strictly preserving native Android package identity and backup schema compatibility.

### Removed
- **Redundant Root Android Widget Scaffolding (`android_widget/`):**
  - Removed duplicate `android_widget/` folder from project root as all native Kotlin widget implementations, layouts, and resource snippet files are permanently wired inside `android/app/src/main/`.

## [1.11.12] - 2026-11-05

### Fixed
- **Discreet Notifications for Low Supply & Expiry (`lib/notifications.dart`, `lib/l10n_id.dart`):**
  - Extended lockscreen notification privacy masking (`discreetNotify`: *Wellness & Routine* and *Minimal*) to low-supply and medication expiry reminders so sensitive item names and medication labels never leak on the lockscreen.
- **Persistent PIN & Decoy Calculator Brute-Force Protection (`lib/lock.dart`, `lib/ui/lock_screen.dart`):**
  - Added persistent 5-attempt lockout tracking in `SharedPreferences` across the Moon PIN screen, stealth Decoy Calculator, and PIN verification sheet so app restarts cannot bypass cooldowns.
  - Hardened Decoy Calculator `=` PIN verification to check single 6-digit candidates silently without breaking calculator stealth or counting normal math operations as failed guesses.

### Changed
- **Pure Celestial Dark Theme (`lib/main.dart`):**
  - Streamlined theme architecture to Lunera's signature single dark sanctuary theme (Midnight & Pastel) with dynamic phase accents, eliminating redundant theme mode switching.
- **Robust Backup Schema Validation (`lib/repo.dart`):**
  - Enhanced JSON backup validation with per-row schema and date integrity checks across all data collections, while supporting both Lunera and legacy 'ritme' file formats.
- **PBKDF2-HMAC-SHA256 PIN Key Derivation (`lib/lock.dart`):**
  - Upgraded PIN hashing from single-round SHA-256 to 60,000-iteration PBKDF2-HMAC-SHA256 with constant-time verification and seamless automatic migration for existing legacy PIN hashes.
- **Release Signing Security & CI Quality Gate (`android/app/build.gradle.kts`, `.github/workflows/release.yml`, `.gitignore`):**
  - Removed tracked Android release keystore and credential files from Git version control while preserving local signing support.
  - Updated GitHub Actions release workflow to enforce `flutter analyze` and `flutter test` before building and to load release signing credentials securely from GitHub Repository Secrets with automatic post-build cleanup.

### Removed
- **Legacy Asteria AI Leftovers (`lib/models.dart`, `lib/repo.dart`, `lib/l10n_id.dart`, `.github/workflows/release.yml`):**
  - Removed unused `DEFAULT_GEMINI_API_KEY` build flag, `Prefs.geminiApiKey` / `Prefs.asteriaMode` persistence (while preserving legacy backup import compatibility), and 74 unused translation strings.

---

## [1.11.11] - 2026-11-01

### Added
- **Guided Calm Injection (`lib/ui/guided_injection.dart`, `lib/ui/home.dart`, `lib/ui/sheets.dart`):**
  - Interactive 4-step guided injection modal specifically designed to ease injection anxiety, needle fatigue, and rushed administration.
  - Step 1: Mindful grounding with an animated pulsing breathing orb, site rotation indicator, and calming prompts.
  - Step 2: 30-second alcohol evaporation countdown timer with haptic cues to prevent stinging and skin irritation.
  - Step 3: Technique guide comparing Intramuscular (90°, muscle relaxation tips) and Subcutaneous (45°–90°, skin fold pinching tips).
  - Step 4: Heartwarming affirmation, dose recap, and seamless 1-tap logging with automatic supply deduction.
- **Discreet Shipping & Pickup Assistant (`lib/ui/pickup_assistant_sheet.dart`, `lib/ui/supplies.dart`):**
  - "Hold at Location / Ambil Sendiri di Agen Ekspedisi" template generator supporting J&T Express, JNE Express, SiCepat, Pos Indonesia, and generic couriers.
  - Generates standardized shipping notes instructing logistics couriers to keep sensitive parcels at the drop point rather than delivering to family households.
  - Integrated 1-tap clipboard copying with haptic feedback, real-time monospace preview, and practical safe pickup tips.
  - Added a restock alert banner in the Supplies tab highlighting low items and providing instant access to the Pickup Assistant.

---

## [1.11.10] - 2026-11-01

### Added
- **Decoy Calculator Lock (`lib/lock.dart`, `lib/ui/lock_screen.dart`, `lib/ui/security_page.dart`):**
  - Integrated stealth calculator lock screen disguise that acts as a real, functional dark-themed calculator performing genuine mathematical operations.
  - Owners securely unlock the application by entering their 6-digit PIN followed by `=` (or biometric authentication when enabled).
  - Added dedicated toggle in Security Settings allowing users to choose between the celestial Moon PIN pad and the stealth Decoy Calculator.
- **Discreet Notifications / Lockscreen Masking (`lib/models.dart`, `lib/notifications.dart`, `lib/ui/settings_page.dart`):**
  - Added notification text masking to prevent sensitive medication names and dosages from appearing on device lockscreens in public or family environments.
  - Introduced customizable privacy modes: *Standard*, *Wellness & Routine* (*"Routine Reminder ✦ Time for your daily hydration and wellness routine"*), and *Minimal* (*"Lunera ✦ Gentle reminder."*).
  - Integrated live test notification preview directly from the Dose Reminders settings card.

---

## [1.11.9] - 2026-10-31

### Removed
- **Asteria AI Chatbot (`lib/asteria.dart` & `lib/ui/asteria_chat.dart`):**
  - Removed Asteria AI chatbot companion and associated UI entry points (Floating Action Button in Home, Asteria navigation tile in More screen, and Asteria Connection card in Settings).
  - Streamlined application codebase and APK bundle size, optimizing resource efficiency and reaffirming Lunera's pure, lightweight offline-first health and therapy tracking philosophy.

---

## [1.11.8] - 2026-10-31

### Fixed
- **Ultra-Low Latency Asteria Conversational Replies (`lib/asteria.dart`):**
  - Integrated model-aware thinking configuration: applied `thinkingLevel: 'low'` for Gemini 3.8 and `thinkingBudget: 0` for Gemini 2.5 Flash, preventing 15–30 second internal reasoning pauses and delivering instant companion replies.
  - Added robust candidate part extraction filtering out internal reasoning thoughts (`part.thought == true`), ensuring Asteria surfaces only compassionate and soothing dialogue.
  - Eliminated pre-flight model discovery latency by directly attempting generation with active candidates first, saving up to 10 seconds of round-trip downloads on mobile connections.
- **Connection Hang Prevention & Timeout Safeguards (`lib/asteria.dart` & `lib/ui/asteria_chat.dart`):**
  - Implemented strict per-phase HTTP timeouts (10s connect, 18s stream body read) preventing unbounded socket hangs on cellular networks.
  - Added a 22-second UI safeguard in `AsteriaChatPage` with graceful fallback handling and friendly localized timeout messages, guaranteeing Asteria never remains indefinitely stuck on "Asteria is reflecting...".

---

## [1.11.7] - 2026-10-31

### Fixed
- **Gemini 3.8 Flash & Gemini 3.6 Flash Flagship Prioritization (`lib/asteria.dart`):**
  - Updated candidate endpoints to prioritize active Gemini 3.x Flash models (`gemini-3.8-flash` and `gemini-3.6-flash`), removing obsolete fallback dependencies.
  - Implemented universal fallback: if model discovery finds any active model supporting `generateContent`, Asteria dynamically binds to it regardless of model identifier changes.

### Added
- **In-Dialog Live Connection Testing (`lib/ui/asteria_chat.dart` & `lib/l10n_id.dart`):**
  - Introduced a **[Tes Koneksi / Test Connection]** button directly inside the Asteria Connection Modal.
  - Users can now verify their Gemini API Key with one tap, receiving instant live feedback confirming active model availability or detailed server diagnostics.

---

## [1.11.6] - 2026-10-31

### Fixed
- **Official GA v1 Endpoint Routing with Multi-Tier Fallback (`lib/asteria.dart`):**
  - Resolved `Unknown Gemini API error` by routing `gemini-1.5-flash` to its official GA endpoint (`https://generativelanguage.googleapis.com/v1/models/gemini-1.5-flash:generateContent`).
  - Added dual-version `AsteriaEndpoint` architecture supporting both GA (`v1`) and preview (`v1beta`) endpoints with automatic failover across multiple model tiers (`gemini-1.5-flash`, `gemini-1.5-pro`, `gemini-2.0-flash`, `gemini-2.5-flash`).
  - Preserved comprehensive error messaging from Google's response payloads so diagnostic information is transparently displayed if API key permissions or project quotas are rejected.

---

## [1.11.5] - 2026-10-31

### Fixed
- **Dynamic Gemini Flash Model Discovery & Resilient Fallback (`lib/asteria.dart`):**
  - Resolved `models/gemini-1.5-flash is not found for API version v1beta` (404) by upgrading to Google's active Flash family (`gemini-2.5-flash` and `gemini-2.0-flash`).
  - Added programmatic runtime model discovery via `https://generativelanguage.googleapis.com/v1beta/models` to automatically bind to whichever Flash model is enabled for the provided API key.
  - Implemented multi-model fallback queue in `_postGenerateContent`: if any candidate returns 404, Asteria immediately shifts to the next active model in the queue without interrupting the conversation or throwing exceptions to the user.

---

## [1.11.4] - 2026-10-31

### Added
- **Celestial Mode Switcher for Asteria AI (`lib/models.dart`, `lib/asteria.dart`, `lib/ui/asteria_chat.dart`):**
  - Introduced seamless mode selection between **Shared Star** (*Bintang Bersama* - free community connection provided out-of-the-box) and **Personal Star** (*Bintang Pribadi* - dedicated connection powered by user's own Google Gemini API key).
  - Designed elegant and intuitive `showAsteriaConnectionDialog` accessible directly from both the Asteria chat screen and the application Settings page.
  - Added bidirectional quota fallback: if either Shared Star or Personal Star reaches its daily resting limit (HTTP 429), users are gently prompted with a one-tap option to switch to the alternative mode immediately without disruption.

### Changed
- **Softened and Welcoming Celestial Terminology (`lib/l10n_id.dart` & `lib/ui/settings_page.dart`):**
  - Completely replaced cold technical developer jargon ("Public Key", "Private Key", "BYOK") with warm, poetic, and friendly celestial language tailored for all users.
  - Full bilingual localization (English and Indonesian) across all modal dialogs, status badges, and resting notification banners.

---

## [1.11.3] - 2026-10-31

### Added
- **Hybrid Asteria Architecture with Zero-Setup Instant Venting (`lib/asteria.dart` & `lib/ui/asteria_chat.dart`):**
  - Integrated built-in public key support (`DEFAULT_GEMINI_API_KEY`) compiled via GitHub Actions Secret for zero-friction chat experience for general users.
  - Retained private key override in Settings for users desiring dedicated, unshared quota.
  - Implemented compassionate HTTP 429 quota exhaustion handler: Asteria displays a soothing "Asteria is resting" celestial status card rather than technical errors when public daily limits are reached.
  - Added live status dot indicators in Asteria's header bar reflecting active, offline, and resting states.

---

## [1.11.2] - 2026-10-31

### Added
- **Asteria AI Companion (`lib/asteria.dart` & `lib/ui/asteria_chat.dart`):**
  - Integrated Asteria, an empathetic, validating, non-judgmental conversational sanctuary for sharing transition dysphoria, mood fluctuations, self-doubt, and personal milestones.
  - Powered by Google Gemini 1.5 Flash Cloud API using lightweight REST requests with zero additional third-party dependencies.
  - Dedicated Home screen Floating Action Button (FAB) for instant, one-tap access to heart-to-heart venting.
  - Graceful real-time offline detection: gently locks the interface with a peaceful celestial starry illustration when internet is unavailable and unlocks automatically upon reconnecting.
  - Session Summarizer & Save to Journal: creates a warm 2-3 sentence reflection with estimated mood rating and saves directly to the user's personal Journal, while wiping the chat history clean for a fresh start.
  - Secure Bring-Your-Own-Key (BYOK) architecture: Gemini API Key stored privately in user account preferences, editable via Chat modal or Settings page.

---

## [1.11.1] - 2026-10-31

### Fixed
- **Responsive Body Silhouette Proportions on Tablets (`lib/ui/body.dart`):**
  - Resolved distorted and flattened ("gepeng") anatomical silhouette drawing when viewed in landscape mode on tablet and wide-screen devices.
  - Decoupled body shoulder width scale factor (`sw`) and center offset (`cx`) in `_BodyPainter` from unbounded viewport width, bounding it to anatomical height proportions (`h * 0.25`).
  - Centered the overview silhouette and callout badges within a responsive `diagramW` constraint (capped at 440px on tablets) while preserving 100% natural full-width rendering on mobile devices.

---

## [1.11.0] - 2026-10-31

### Added
- **Body Measurement Progression Trend Charts (`lib/ui/body.dart`):**
  - Integrated interactive FlChart progression curves in the *Size & Measures* tab (`_MeasurementTrendsCard`) for visualizing long-term physical transition metrics.
  - Multi-metric selector supporting Waist-to-Hip Ratio (WHR), Bust & Ribcage (dual curves), Waist & Hips (dual curves), Weight, and Lower Body (Thigh & Calf).
  - Live baseline vs current comparison cards showing net change ($\Delta$), touch tooltips with dates, and smooth gradient area curves.
- **Interactive Visual Injection Site Map & Tissue Rest Heatmap (`lib/ui/site_map.dart` & `lib/ui/sheets.dart`):**
  - Integrated 2D anatomical silhouette body map with dual-perspective views (Front for arms, abdomen, thighs; Back for gluteal/buttocks).
  - Intelligent tissue rest status indicators displaying days since last injection, color-coded health badges ("Resting" vs "Ready"), and celestial suggested site highlight.
  - Direct toggle integration into dose logging modal (`DoseSheet`) and standalone rotation overview in Settings (`SiteRotationSheet`).

---

## [1.10.2] - 2026-10-31

### Added
- **Multi-Standard Shoe Size Calculator & Tracking (`lib/models.dart` & `lib/ui/body.dart`):**
  - Integrated Foot Length (*Panjang Telapak Kaki*) measurement and dual-standard **Shoe Size Calculator** (`calculateShoeSize`) converting foot length into EU/ID (e.g. `39`), US Women's (e.g. `8.5`), US Men's (e.g. `7`), and UK sizing.
  - Added dedicated Shoe Size metric tile to the Estimated Clothing Fit grid in the *Size & Measures* tab.
  - Added live shoe size preview banner in the measurement entry sheet with manual shoe size override support.
  - Guaranteed 100% backward-compatibility for existing measurements stored on device and Cloud Firestore.

---

## [1.10.1] - 2026-10-31

### Added
- **Lower Body Measurements & Sizing (`lib/models.dart` & `lib/ui/body.dart`):**
  - Added support for lower body measurement tracking: Thigh (*Paha*), Calf (*Betis*), and Inseam (*Panjang Kaki*).
  - Enhanced pants sizing calculator (`bottomSize`) with automatic inseam length notation (e.g., `27–28 (S) / L30`).
  - Implemented 100% backward-compatibility ensuring existing cloud and local measurement records seamlessly load with zero errors.

### Fixed
- **Home Screen Profile Sync Discrepancy (`lib/ui/home.dart`):**
  - Synchronized home screen greeting and avatar with `displayNameProvider` and `UserAvatar`, resolving the issue where home screen displayed username handle and fallback letter instead of user's custom nickname and uploaded profile picture.
  - Hardened timestamp deserialization (`_d`) in `lib/models.dart` supporting multiple date representations (Timestamp, DateTime, String ISO, and Map).

---

## [1.10.0] - 2026-10-31

### Added
- **Body Measurements & Clothing Sizing Calculator (`lib/models.dart` & `lib/ui/body.dart`):**
  - Integrated smart body measurements tracking with dual-unit support (cm and inches) for bust, underbust, waist, hips, shoulder, weight, and height.
  - Implemented accurate **Bra & Chest Size Calculator** (`calculateBraSize`) displaying dual standard sizing (US/UK e.g., 34C and EU/ID e.g., 75C), full cup ladder (AA through G+), and snug/comfort sister size recommendations.
  - Implemented estimated clothing size calculations for Top/Shirt sizing (XS to XXL), Bottom/Pants sizing (waist inch equivalent 26–35+), and Waist-to-Hip Ratio (WHR).
  - Added interactive measurement modal bottom sheet (`MeasurementSheet`) with live interactive bra size preview and history management with deletion and edit support.
- **Native Android Bilingual Home Screen Widgets (`android_widget/` & `lib/widget_sync.dart`):**
  - Integrated native Android home screen widgets for HRT Duration (`HrtWidget.kt`), Therapy Schedule (`ScheduleWidget.kt`), and Level Curves (`LevelWidget.kt`) with full bilingual string support (`res/values/lunera_widget_strings.xml` and `res/values-in/lunera_widget_strings.xml`).
  - Added dynamic language sync via `widget_sync.dart` transmitting active language preference (`lang`) to SharedPreferences so home screen widgets dynamically match the app's selected language.
- **Biometric Security & Authentication (`lib/lock.dart` & `lib/ui/security_page.dart`):**
  - Added biometric fingerprint and face unlock via `local_auth` (`Lock.instance.bioAvailable()` and `Lock.instance.authBio()`) alongside existing cloud-synced PIN security.
  - Added configurable auto-lock delay selector (Immediately, 1 minute, 5 minutes) and `sessionUnlocked` persistence preventing unnecessary re-locks on locale rebuilds.

### Changed
- **High-Performance Global Translation Architecture (`lib/l10n.dart` & `lib/l10n_id.dart`):**
  - Re-architected localization into a centralized, reactive translation engine (`L10n` with `tr()`) featuring singular/plural interpolations (`{0?day|days}`) and reactive rebuilds via `langProvider`.
  - Expanded comprehensive English-to-Indonesian dictionary in `lib/l10n_id.dart` with over 430 curated entries covering all user flows, medical routes, notification alerts, profile settings, and dialogs.

---

## [1.9.0] - 2026-10-31

### Added
- **Web Showcase Celestial Panorama Banner (`docs/index.html` & `docs/style.css`):**
  - Integrated a panoramic banner showcase presenting the brand identity, core therapeutic pillars, and nocturnal lake landscape.
  - Locked the web landing page to the app's unified **Celestial Midnight & Pastel** signature aesthetic (`#0B0D21` canvas, `#16193E` velvet midnight cards, and pastel accent palette), removing generic light mode toggles.

### Fixed
- **Comprehensive Bilingual Localization Audit & Leak Elimination:**
  - Audited the entire Flutter codebase to eradicate all language leakages (*misslanguage*) between English (default) and Indonesian across all screens:
    - **Home Screen (`lib/ui/home.dart`)**: Localized therapy status indicators ("Overdue", "Today", "Next 7 days", "Done", "Day off", relative overdue/remaining counters, and alert cards).
    - **Calendar & Schedule (`lib/ui/calendar.dart`)**: Dynamic date header formatting respecting `AppLocale.code` and localized tab navigation.
    - **Levels & Simulation (`lib/ui/levels.dart`)**: Localized target band indicators ("In range", "Below target", "Above target"), target configuration dialogs, and timeline ranges.
    - **Physical Journal & Mood (`lib/ui/journal.dart` & `lib/ui/body.dart`)**: Fully localized filter tabs, quick mood check-in banners, body transition cards, and note prompts.
    - **Supplies & Inventory (`lib/ui/supplies.dart`)**: Localized supply cards, generic types (Syringe, Alcohol wipe, Needle, Gloves, Bandage), refill warnings, and modal sheets.
    - **History & Logging (`lib/ui/history.dart` & `lib/ui/sheets.dart`)**: Localized administration route options, time selectors, confirmation alerts, and undo actions.
    - **Data & Security (`lib/ui/data_page.dart` & `lib/ui/auth.dart`)**: Bilingual error toasts, Firebase Auth feedback messages, and import/export prompts.
- **Dynamic Date & Locale Parsing:**
  - Eliminated static `'id'` locale parameters in `DateFormat` calls across `calendar.dart`, `levels.dart`, `journal.dart`, and `history.dart` in favor of dynamic `AppLocale.code`.
- **System Notifications & Android Widget Sync:**
  - Dynamic bilingual notification scheduling and home screen widget summaries reflecting active user language preferences.

---

## [1.8.0] - 2026-10-31

### Added
- **Unified Signature "Celestial Midnight & Pastel" Theme (`lib/theme.dart`):**
  - Consolidated application visual architecture into an iconic, proprietary signature theme combining deep atmospheric midnight lake canvas (`#0B0D21`) and velvet midnight card surfaces (`#16193E`).
  - Infused tender Celestial Pastel palette accents across key user touchpoints:
    - **Moonlight Lilac (`#D8B4FE`)**: Hero countdown banners, highlighted dose cards, and active releases.
    - **Rose Quartz Mist (`#FBCFE8`)**: Emotional mood check-ins and body transformation logs.
    - **Sage Cloud Mint (`#A7F3D0`)**: Taken dose indicators, schedule compliance, and safe inventory stock.
    - **Periwinkle Twilight (`#BAE6FD`)**: Pharmacokinetic level simulation curves, lab result markers, and calendar dots.
    - **Warm Butter Glow (`#FEF08A`)**: Friendly supply reminders and gentle notifications.
- **Bespoke Phase Accents System:**
  - Redesigned Appearance settings to highlight the signature aesthetic alongside customizable celestial Phase Accents (*Celestial Lilac & Mint*, *Rose Quartz & Peony*, *Lagoon Mint & Sky*, *Solstice Sunset & Gold*).

---

## [1.7.0] - 2026-10-31

### Added
- **In-App Version Changelog Viewer (`lib/ui/app_changelog.dart`):**
  - Integrated offline changelog bottom sheet modal (`showAppChangelogSheet`) accessible directly from Settings and More dashboards.
  - Release history tracking from v1.7.0 down to v1.0.0 with categorical change tags (**Added**, **Changed**, **Fixed**), current version badges (**LATEST** / **TERBARU**), and complete bilingual (English & Indonesian) support.
- **Reactive Update Notification & State Management (`availableUpdateProvider`):**
  - Added Riverpod notifier provider (`availableUpdateProvider`) dynamically tracking GitHub release status across the application.
  - Interactive "NEW" badge indicator displayed on the "Check for Updates" tile when a newer release is published on GitHub, displaying transition versions (`v1.7.0 ➔ v1.7.1`).
  - Automated startup check with `UpdateCheckerService.checkAndNotify(ref, context: context)`.

### Changed
- **Revamped Settings Dashboard & Multilingual Localization:**
  - Modernized Settings structure with a unified **About & Support** section featuring "Check for Updates", "Version Changelog", "GitHub Repository", and "Medical Disclaimer".
  - Refactored entire Settings interface to utilize dynamic runtime translation (`context.tr`) across English and Bahasa Indonesia.

### Fixed
- **CI/CD Pipeline & Gradle Build Resilience:**
  - Added Google Cloud Maven Central mirror (`https://maven-central.storage-download.googleapis.com/maven2/`) in Android `build.gradle.kts` and `settings.gradle.kts` to eliminate HTTP 429 rate limit errors.
  - Integrated `gradle/actions/setup-gradle@v4` with build cache and a 3-attempt retry loop on release APK compilation in `.github/workflows/release.yml`.

---

## [1.6.0] - 2026-10-30

### Added
- **In-App Animated Lake Splash Screen (`SplashPage` & `AppRoot`):**
  - Atmospheric nighttime lake landscape with starry skies, mountain ranges, illuminated crescent moon, and water horizon reflections.
  - Multi-stage entrance animation: background scenery fade, tagline slide & fade (`GoogleFonts.cormorantGaramond`), subtle divider rule, and brand logo mark.
  - Smooth 500ms `AnimatedSwitcher` transition between splash screen and authentication gate once auth status is resolved (minimum 2.4s display).
  - Full localization support for both English (*"Every phase, your own."*) and Indonesian (*"Setiap fase, milikmu."*).
- **Celestial Orbit Ring Moon Icon (`_MoonPainter`):**
  - Enhanced vector moon logo with an elliptical orbital ring seamlessly rendered in front of and behind the crescent moon.
- **Lake Landscape Scenery Component (`LakeScene`):**
  - Integrated `LakeScene` with customizable moon rendering in `theme.dart`, replacing `NightScene` in `WelcomePage` for visual continuity.

---

## [1.5.0] - 2026-10-29

### Added
- **Cloud-Synchronized PIN Security Architecture:**
  - Streamlined security to focus on 6-digit PIN lock with salted SHA-256 cryptographic hashing.
  - PIN credentials automatically sync with your account via Cloud Firestore (`users/$uid/meta/security`).
  - Seamless multi-device support: logging in with the same account on a second device immediately restores the existing PIN without requiring re-setup.
  - Local security cache is securely cleared upon account sign-out.
- **English Default Localization (`lib/l10n.dart`):**
  - Set **English** as the primary default display language across the entire application.
  - Added language selector in **Settings > Appearance > Language / Bahasa** with full support for **Bahasa Indonesia**.
  - Integrated `flutter_localizations` with dynamic runtime switching across date formatters and interface elements.

---

## [1.4.0] - 2026-10-29

### Added
- **Native Android Home Screen Widgets (`home_widget`):**
  - Integrated 3 native Android AppWidgets accessible directly from the home screen:
    - **Lama Terapi (HRT Counter):** Displays continuous transition duration (years, months, days) and total taken dose tally.
    - **Jadwal Dosis (Schedule):** Real-time list of the next 3 upcoming or overdue doses with scheduled timestamps, dose units, and recommended injection rotation sites.
    - **Level Hormon (Level Chart):** Crisp pharmacokinetic level simulation curve rendered off-screen with custom painters, displaying current estimated levels and lab result markers.
  - Automated background synchronizer (`lib/widget_sync.dart`) updating home screen widgets whenever doses are logged, therapies modified, or lab results added.
  - Added privacy switch in **Pengaturan > Widget Layar Utama > Sembunyikan detail di widget** to mask medical data when the phone is viewed by others.
  - Integrated clean cache clearing upon user sign-out (`WidgetSync.clear()`).

---

## [1.3.0] - 2026-10-29

### Added
- **Dedicated Profile Management & Avatar Customization (`lib/profile.dart` & `lib/ui/profile_page.dart`):**
  - Integrated customizable **Nickname** and **Profile Photo** avatar matching the *Wall o' Pay* experience.
  - Interactive camera button overlay allowing photo selection from gallery (`image_picker`) with desktop file dialog fallback (`file_selector`).
  - Automatic on-device caching via `shared_preferences` and real-time cloud synchronization to Firestore (`users/$uid/meta/profile`).
  - Background cloud restoration so user profile and avatar automatically sync when logging in across multiple devices.
- **Enhanced Home & More Navigation:**
  - Dynamic personalized greeting in `lib/ui/home.dart` prioritizing Nickname over username/email.
  - Replaced static avatar placeholder with interactive `UserAvatar` widget in both Home header and More dashboard.
  - Added dedicated Profile Card and menu action in `lib/ui/more.dart` for 1-tap navigation to profile customization.
- **Biometric Security Grace Period:**
  - Preserved strict 3-second grace window when opening system file/photo pickers to avoid unintentional lock triggers.

---

## [1.2.0] - 2026-10-29

### Added
- **Refreshed High-Precision Moon Orbital Emblem:**
  - Regenerated all Android launcher mipmaps (`mdpi` through `xxxhdpi`), Web progressive web app icons & favicon, and Docs showcase brand assets from 1024x1024 high-resolution artwork.
- **Interactive Body Changes Visualizer (`lib/ui/body.dart`):**
  - Anatomical body silhouette with interactive callouts for hair, breast development, skin, and body shape.
  - Category-based observation timelines tracking physical changes and transition progress over time.
- **Insights & Cycle Correlation Engine (`lib/ui/insights.dart`):**
  - 30-day dose adherence metrics measuring taken, skipped, and overdue medication slots.
  - Emotional distribution analysis across 5 mood states (*Senang, Tenang, Biasa, Murung, Cemas*).
  - Algorithmic hormone cycle correlation (`moodByCycleDay`) highlighting emotional trends relative to dosage intervals.
- **Comprehensive Mood Integration:**
  - Added `MoodQuickCard` on the Home screen for quick 1-tap daily mood check-ins.
  - Placed interactive mood spots and tooltips directly on pharmacokinetic level charts in `lib/ui/levels.dart`.
  - Integrated 3rd tab (`Jurnal`) in the Calendar view (`lib/ui/calendar.dart`) with filterable category chips (*Semua, Suasana, Tubuh, Catatan*).
- **Model & Architecture Enhancements:**
  - Upgraded `JournalEntry` schema with structured per-area observations (`bodyAreas`), mood ratings, and numeric scoring (`moodScore`).
  - Seamlessly harmonized new features with biometrics, exit warning confirmations (`PopScope`), and in-app update checker.

---

## [1.1.0] - 2026-10-29

### Added
- **Comprehensive UI & Navigation Overhaul:**
  - Modernized visual experience with NightScene dynamic backdrops, orbital crescent moon emblem (`MoonLogo`), and curated Manrope & Jost typography.
  - Reorganized into a streamlined 5-tab navigation shell: Beranda (Home), Kalender (Calendar), Level (Insights/Labs), Stok (Supplies), and Lainnya (More).
- **Dedicated PIN & Biometric Security Engine (`lib/lock.dart` & `lock_screen.dart`):**
  - Salted SHA-256 6-digit PIN hashing stored safely on-device with `crypto`.
  - Biometric authentication (Fingerprint and Face ID) with configurable auto-lock timeouts (Immediate, 1 min, 5 min) and 30-second cooldown on failed attempts.
  - Full-screen PIN flow for secure PIN setup, verification, and change in dedicated Security dashboard (`security_page.dart`).
- **Interactive Weekly Calendar & Agenda (`calendar.dart`):**
  - Week strip date selector with schedule indicators, dynamic agenda list, and 1-tap view switcher between upcoming doses and full intake history.
- **Automated Stock & Expiration Reminders:**
  - Automatic daily 09:00 notifications for depleted supplies and medications.
  - Advance expiration alerts at 14 days, 3 days, and day-of expiry.
- **Username Registration & Cloud Rules:**
  - Seamless account sign-up and sign-in using customized `@username` handles or email addresses.
  - Preserved in-app update checking and exit warning confirmation across all tabs.

---

## [1.0.1] - 2026-10-28

### Added
- **Exit Warning & Confirmation Dialog (`PopScope`):**
  - Integrated graceful back navigation and exit confirmation dialog matching *Wall o' Pay*.
  - When pressing back on secondary tabs (Timeline, Insights, Journal), automatically navigates back to the Home tab first.
  - When pressing back on the Home tab, displays a themed Lunera exit dialog with Cancel and Exit actions, preventing accidental app closure.

---

## [1.0.0] - 2026-10-28

### Added
- **Rebranding to Lunera:**
  - Modernized brand identity with *"Every Phase, Your Own."* motto and orbital crescent moon emblem.
  - Curated Midnight UI palette with Midnight (`#0F122B`), Indigo (`#3B3F7A`), and Lavender (`#A997FF`).
- **Biometric Security & Privacy (`local_auth`):**
  - Integrated Fingerprint and Face ID authentication gate (`pin_lock_gate.dart`) protecting all private health records.
  - Implemented 3-second grace period protection for seamless camera/file-picker transitions.
- **Pharmacokinetic Level Simulations (`fl_chart`):**
  - Interactive multi-compartment pharmacokinetic curves for Estradiol and Testosterone esters.
  - Configurable target hormone ranges with visual target zone overlays and lab result calibration.
- **Dose Schedule & Dual View Timeline:**
  - Interactive calendar picker, rolling interval schedule calculations, and historical dose logs.
  - Real-time HRT duration counter tracking years, months, and days since therapy start.
- **Mood & Body Observation Journal:**
  - Daily emotional status logging, physical observation notes, and category filters.
- **Supply & Inventory Management:**
  - Track medication vials, syringes, alcohol wipes, and needles with automatic stock deduction upon dose intake.
  - Low stock reminders and expiration warning alerts.
- **Local & Cloud Data Safety:**
  - Completely offline JSON backup export and import with validation.
  - Cloud backup synchronization via Firebase Cloud Firestore.
- **Cross-Platform Support:**
  - Optimized for Android mobile devices, Windows desktop, and clean Flutter Web runtime.
- **In-App Update Checker (`UpdateCheckerService`):**
  - Integrated automatic release polling via GitHub Releases public API.
  - Displays a dedicated update dialog showing new version numbers, release notes, and a direct 1-tap "Update Now" button.
  - Added on-demand "Check for Updates" option in Settings dashboard.
  - Added background check 3 seconds after application launch.
- **Dedicated Web Showcase Library:**
  - Standalone web landing page in `docs/` with dynamic release detection and responsive layouts.

### Fixed
- **Persistent Release Key Signing for Seamless Updates:**
  - Configured repository-level release signing credentials (`key.properties` and `release-keystore.jks`) for GitHub Actions CI and local builds.
  - Ensures every GitHub Actions build is signed with the identical cryptographic signature, eliminating Android's `INSTALL_FAILED_UPDATE_INCOMPATIBLE` ("App not installed as package conflicts with an existing package") error when updating in-place.
- **Scheduled Dose Notifications:**
  - Registered `ScheduledNotificationReceiver` and `ScheduledNotificationBootReceiver` in Android manifest to prevent scheduled alarms from being dropped by the OS.
  - Added `USE_EXACT_ALARM` permission and explicit high-importance `doses` notification channel with sound & vibration.
  - Resilient timezone offset fallback ensuring notifications fire at exact local device clock times.
  - Automatic notification permission prompt upon entering app dashboard.
- **Profile Photo Cropping:**
  - Resolved avatar photo aspect distortion in crop dialog using `paintImage` with `BoxFit.cover`.
  - Added in-memory RAM image cache (`_avatarCache`) for butter-smooth profile rendering.
- **Injection Site Localization:**
  - On-the-fly translation converting legacy Indonesian site names to standardized English (`Left thigh`, `Right thigh`, etc.).
