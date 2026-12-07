// Lunera v3.0.16 - Deep Twilight Lavender Interactive Studio & Kinetic Controller
// Powers V5 vertical sliding liquid-glass sidebar lens, Play/Pause Auto-Tour,
// staggered blur-resolve panel transitions, SVG curve draw & numeric count-ups,
// interactive Deep-Dive micro-apps, interactive Android widgets, pointer sheen,
// EN/ID i18n, and offline file:// compatibility.

const REPO_NAME = "valynlove/lunera";
let APP_VERSION = "3.0.16";
let activeLang = "en";
let activeUnit = "pgml";
let activeView = "today";
let activeCalStep = 3;
let activeSiteKey = "rthigh";
let activeBreathKey = "sleep";
let activeDvFocus = "trough";
let activeDoseMg = "4";
let activeCompanionPose = "cheer";
let discreetMasked = false;
let demoLogged = false;
let widgetDose1Logged = false;
let widgetDose2Logged = true;
let widgetCoachResting = false;
let widgetWaterCups = 6;
let tourPlaying = false;
let tourTimer = 0;
let tourIndex = 0;

const I18N = {
  en: {
    skipLink: "Skip to main content",
    splashTagline: "A softer way to grow",
    splashSkipHint: "Click or press Esc to skip",
    navStudio: "Studio",
    navDepth: "Overview",
    navWidgets: "Widgets",
    navPrivacy: "Privacy",
    navMenuLabel: "Menu",
    downloadApkShort: "Download APK",
    heroTitle: 'A softer way<br><span class="accent-text">to grow at your own pace</span>',
    heroLead:
      "A private, offline-first personal wellness and daily rhythm sanctuary for Android. Keep your care routines, mindful movement, voice practice, calm rituals, and reflections in one quiet vault behind biometric and decoy lock.",
    heroNotesBtn: "Release notes",
    heroMetaLine:
      "Android APK · Offline-first SQLite & encrypted JSON · Biometric & decoy lock · Open source",
    tabToday: "Today",
    tabCurve: "Hormone curve",
    tabSites: "Site rotation",
    tabCalm: "Calm space",
    sbLocalOnly: "Local vault",
    studioDate: "Thursday, 3 Dec",
    viewTitleToday: "Today",
    viewTitleCurve: "Hormone curve",
    viewTitleSites: "Site rotation",
    viewTitleCalm: "Calm space",
    tourPlay: "Play tour",
    tourPause: "Pause tour",
    maskOff: "Discreet",
    maskOn: "Masked",
    pillActive: "Active",
    daysLeft: "days left",
    daysFresh: "day 0",
    metaNextDose: "Next scheduled",
    metaSuggestedSite: "Suggested site",
    metaEstLevel: "Estimated level",
    logInjectionBtn: "Log injection",
    logInjectionDone: "Logged · Reset demo",
    toastLogged: "Dose logged locally · Cycle restarted",
    weekLabel: "This week",
    companionLabel: "Companion",
    companionNoteTitle: "Steady mid-cycle",
    companionNoteDesc: "Levels are settling smoothly. Hydration 6 of 8 cups logged today.",
    calEstLabel: "Estimated E2",
    calPhaseLabel: "Cycle phase",
    calLabLabel: "Bloodwork window",
    scrubberAria: "Inspect cycle day",
    siteRThigh: "Right Thigh",
    siteVastus: "Vastus Lateralis",
    siteRGlute: "Right Ventrogluteal",
    siteHip: "Upper outer hip",
    siteLThigh: "Left Thigh",
    siteVastus2: "Vastus Lateralis",
    siteLGlute: "Left Ventrogluteal",
    siteHip2: "Upper outer hip",
    days14: "14d rested",
    days21: "21d rested",
    days7: "7d resting",
    days28: "28d rested",
    siteDetailKicker: "Selected zone",
    tissueRecovery: "Tissue recovery",
    calmBreathKicker: "Gentle Breath",
    calmCoachKicker: "Movement Coach",
    calmCoachTitle: "Low-energy trough flow",
    calmCoachDesc:
      "Adapts around sore injection sites and trough days with NHS/ACSM warm-ups and zero streak penalties.",
    d1Label: "Pharmacokinetics",
    d1Title: "Real two-compartment curves, calibrated to your labs",
    d1Desc:
      "Lunera models Estradiol and Testosterone esters plus transdermal gels locally on your phone. Add lab results in pg/mL, pmol/L, ng/L, or censored comparators to calibrate the curve to your own physiology and plan trough blood draws accurately.",
    d1Fact1: "Multi-ester absorption & elimination math offline",
    d1Fact2: "Trough countdown & doctor visit PDF summary export",
    d1Fact3: "Syringe dead-space loss & open-vial expiry alerts",
    dv1Kicker: "Lab calibration",
    dvPeak: "Peak",
    dvTrough: "Trough",
    dvScale: "Calibration",
    d2Label: "Safety & rotation",
    d2Title: "Every injection site tracked, every vial accounted for",
    d2Desc:
      "Log doses in two taps without guessing where you injected last week. Lunera counts tissue rest days across front and back sites, suggests the freshest zone automatically, and computes draw volumes from mg to mL and U-100 units.",
    d2Fact1: "Guided Calm Injection mode with step-by-step pacing",
    d2Fact2: "Automatic supply deduction & refill horizon alerts",
    d2Fact3: "Gradual timezone dose-shift calculator for travel",
    dv2Kicker: "Supply & draw math",
    dvDrawVol: "Draw volume (4 mg)",
    dvHubLoss: "Dead-space buffer",
    dvVialLife: "Remaining doses in vial",
    dvNextSite: "Top rested site",
    d3Label: "Calm space",
    d3Title: "Supportive daily rituals with zero streak guilt",
    d3Desc:
      "Consistency works better when an app does not punish rest days. Open Calm Space for guided breathing, an HRT-aware Movement Coach, offline Care Guides, and an on-device Voice Pitch Studio that analyzes pitch in RAM without saving audio.",
    d3Fact1: "Gentle Breath, Warm Lantern, and 60-second daily check-in",
    d3Fact2: "In-RAM voice pitch & resonance analysis (zero recordings saved)",
    d3Fact3: "Full English and Bahasa Indonesia localization",
    dv3Kicker: "Interactive companion",
    dv3Title: "Calm & steady",
    dv3Desc:
      "20 expressive companion poses and 16 sporty coach poses tuned to your cycle rhythm and rest days.",
    widgetsEyebrow: "Android home screen",
    widgetsTitle: "Five twilight widgets built for quick glances",
    widgetsLead:
      "Pin directly from Lunera Settings. Try tapping the widgets below to preview quick dose logging, hydration check-ins, and rest-day toggles.",
    wSchedule: "Schedule",
    wCycle: "HRT Cycle Dial",
    wCycleSub: "until next dose · Day 2 of 5",
    wLevels: "Hormone Levels",
    wLevelsSub: "In target band · Calibrated",
    wCoach: "Movement Coach",
    wCoachTitle: "15m Lower Body",
    wCoachDesc: "Tap Start or mark Rest today directly from home.",
    wCoachRestBtn: "Rest today",
    wCoachStartBtn: "Resume 15m",
    wCompanion: "Interactive Companion",
    wWaterAddBtn: "+1 cup",
    privEyebrow: "Privacy architecture",
    privTitle: "Your health records stay under your control",
    privLead:
      "Lunera works completely offline without an account. Cloud Firestore sync is optional, and backups can be exported locally in plain or encrypted form.",
    specLockTitle: "Biometric & PIN lock",
    specLockDesc:
      "Salted PBKDF2-HMAC-SHA256 6-digit PIN, hardware biometrics, 3-second photo picker grace period, and an optional working Decoy Calculator.",
    specBackupTitle: "Encrypted backups",
    specBackupDesc:
      "Passphrase-protected AES-256-GCM (.enc.json) exports validated on restore so older backups migrate safely.",
    specNotifyTitle: "Discreet reminders",
    specNotifyDesc:
      "Exact Android alarm-manager notifications masked by default on lock screens with Mark taken and snooze actions.",
    specOpenTitle: "Open source",
    specOpenDesc:
      "Built in Flutter and published transparently via GitHub Actions split-ABI APK releases.",
    faqEyebrow: "Questions",
    faq1Q: "Does Lunera require an account or internet?",
    faq1A:
      "No. Dose logging, pharmacokinetic simulations, site rotation, journaling, and encrypted JSON backups all run 100% offline. Optional Firebase sign-in only adds multi-device sync if you turn it on.",
    faq2Q: "Are hormone curve estimates medical advice?",
    faq2A:
      "No. Curves are informational pharmacokinetic estimates designed to help you visualize trends and prepare questions for your clinician, never a substitute for blood tests or medical guidance.",
    faq3Q: "How do I keep Lunera discreet on my phone?",
    faq3A:
      "Enable Biometric/PIN lock, turn on the Decoy Calculator camouflage, keep discreet notification wording enabled, and toggle widget privacy masking in Settings.",
    faq4Q: "Will my older backup restore into v3.x?",
    faq4A:
      "Yes. The v3.x Deep Twilight Lavender redesign preserves the exact backup schema and validation pipeline so existing plain and encrypted backups restore cleanly.",
    ctaTitle: "Ready for a calmer daily companion?",
    ctaDesc:
      "Download the latest open-source Android APK directly from GitHub Releases or inspect every version in the changelog.",
    ctaChangelogBtn: "Browse changelog",
    footerTagline:
      "A softer way to grow. A private, offline-first personal wellness and daily rhythm sanctuary in Deep Twilight Lavender, protected by biometric and decoy privacy.",
    footerNavTitle: "Navigation",
    footerCommunityTitle: "Open source",
    footerChangelog: "Full changelog",
    footerGithub: "GitHub repository",
    footerReleases: "GitHub Releases",
    footerLicense: "License",
    footerDisclaimer: "Informational wellness tool, not medical advice."
  },
  id: {
    skipLink: "Lewati ke konten utama",
    splashTagline: "Cara yang lebih lembut untuk bertumbuh",
    splashSkipHint: "Klik atau tekan Esc untuk melewati",
    navStudio: "Studio",
    navDepth: "Ringkasan",
    navWidgets: "Widget",
    navPrivacy: "Privasi",
    navMenuLabel: "Menu",
    downloadApkShort: "Unduh APK",
    heroTitle: 'Cara yang lebih lembut<br><span class="accent-text">untuk bertumbuh sesuai ritmemu</span>',
    heroLead:
      "Ruang tenang kebugaran personal dan ritme harian yang privat dan offline-first untuk Android. Simpan rutinitas perawatan, latihan gerak, latihan suara, ritual tenang, dan refleksi pribadi dalam satu brankas aman di balik kunci biometrik dan kalkulator kamuflase.",
    heroNotesBtn: "Catatan rilis",
    heroMetaLine:
      "Android APK · Penyimpanan lokal & JSON terenkripsi · Kunci biometrik & kalkulator kamuflase · Open source",
    tabToday: "Hari ini",
    tabCurve: "Kurva hormon",
    tabSites: "Rotasi titik",
    tabCalm: "Ruang tenang",
    sbLocalOnly: "Brankas lokal",
    studioDate: "Kamis, 3 Des",
    viewTitleToday: "Hari ini",
    viewTitleCurve: "Kurva hormon",
    viewTitleSites: "Rotasi titik",
    viewTitleCalm: "Ruang tenang",
    tourPlay: "Putar tur",
    tourPause: "Jeda tur",
    maskOff: "Samarkan",
    maskOn: "Tersamar",
    pillActive: "Aktif",
    daysLeft: "hari lagi",
    daysFresh: "hari 0",
    metaNextDose: "Jadwal berikut",
    metaSuggestedSite: "Rekomendasi titik",
    metaEstLevel: "Estimasi kadar",
    logInjectionBtn: "Catat injeksi",
    logInjectionDone: "Tercatat · Ulang demo",
    toastLogged: "Dosis tercatat lokal · Siklus dimulai ulang",
    weekLabel: "Minggu ini",
    companionLabel: "Companion",
    companionNoteTitle: "Tengah siklus stabil",
    companionNoteDesc: "Kadar hormon bergerak tenang. Hidrasi 6 dari 8 gelas tercatat hari ini.",
    calEstLabel: "Estimasi E2",
    calPhaseLabel: "Fase siklus",
    calLabLabel: "Jendela cek lab",
    scrubberAria: "Periksa hari siklus",
    siteRThigh: "Paha Kanan",
    siteVastus: "Vastus Lateralis",
    siteRGlute: "Ventrogluteal Kanan",
    siteHip: "Pinggul atas luar",
    siteLThigh: "Paha Kiri",
    siteVastus2: "Vastus Lateralis",
    siteLGlute: "Ventrogluteal Kiri",
    siteHip2: "Pinggul atas luar",
    days14: "14h pulih",
    days21: "21h pulih",
    days7: "7h istirahat",
    days28: "28h pulih",
    siteDetailKicker: "Zona terpilih",
    tissueRecovery: "Pemulihan jaringan",
    calmBreathKicker: "Napas Tenang",
    calmCoachKicker: "Pelatih Gerak",
    calmCoachTitle: "Alur ringan hari trough",
    calmCoachDesc:
      "Menyesuaikan dengan titik suntik dan hari trough lewat pemanasan NHS/ACSM tanpa hukuman streak.",
    d1Label: "Farmakokinetik",
    d1Title: "Kurva dua-kompartemen yang dikalibrasi ke hasil lab",
    d1Desc:
      "Lunera memodelkan ester Estradiol, Testosteron, dan gel transdermal langsung di perangkat. Masukkan hasil lab dalam pg/mL, pmol/L, ng/L, atau komparator untuk menyelaraskan kurva dan menentukan waktu cek trough secara akurat.",
    d1Fact1: "Perhitungan serapan & eliminasi multi-ester sepenuhnya offline",
    d1Fact2: "Hitung mundur trough & ekspor ringkasan PDF kunjungan dokter",
    d1Fact3: "Perhitungan dead-space jarum & pengingat masa pakai vial terbuka",
    dv1Kicker: "Kalibrasi lab",
    dvPeak: "Puncak",
    dvTrough: "Trough",
    dvScale: "Skala kalibrasi",
    d2Label: "Keamanan & rotasi",
    d2Title: "Setiap titik suntik terpantau, setiap stok vial terhitung",
    d2Desc:
      "Catat dosis dalam dua ketukan tanpa menebak lokasi minggu lalu. Lunera menghitung hari istirahat jaringan depan dan belakang, menyarankan zona paling siap, dan menghitung volume tarik dari mg ke mL serta satuan U-100.",
    d2Fact1: "Mode Panduan Injeksi Tenang dengan ritme napas bertahap",
    d2Fact2: "Pengurangan stok otomatis & prediksi waktu isi ulang",
    d2Fact3: "Kalkulator pergeseran jadwal dosis saat bepergian lintas zona waktu",
    dv2Kicker: "Stok & kalkulator tarik",
    dvDrawVol: "Volume tarik (4 mg)",
    dvHubLoss: "Kompensasi dead-space",
    dvVialLife: "Sisa dosis dalam vial",
    dvNextSite: "Titik paling siap",
    d3Label: "Ruang tenang",
    d3Title: "Ritual harian yang suportif tanpa tekanan streak",
    d3Desc:
      "Konsistensi jauh lebih ringan saat aplikasi menghargai hari istirahat. Buka Ruang Tenang untuk napas terpandu, Pelatih Gerak ramah HRT, Panduan Perawatan offline, serta Voice Pitch Studio di RAM tanpa menyimpan audio.",
    d3Fact1: "Napas Tenang, Lentera Tenang, dan check-in harian 60 detik",
    d3Fact2: "Analisis pitch & resonansi suara di RAM (nol rekaman disimpan)",
    d3Fact3: "Dukungan dwibahasa penuh Bahasa Inggris dan Bahasa Indonesia",
    dv3Kicker: "Companion interaktif",
    dv3Title: "Tenang & stabil",
    dv3Desc:
      "20 pose maskot companion dan 16 pose pelatih gerak yang mengikuti ritme siklus dan hari istirahatmu.",
    widgetsEyebrow: "Layar beranda Android",
    widgetsTitle: "Lima widget twilight untuk pantauan sekilas",
    widgetsLead:
      "Sematkan langsung dari Pengaturan Lunera. Coba ketuk widget di bawah untuk mencoba pencatatan dosis cepat, hidrasi, dan tombol hari istirahat.",
    wSchedule: "Jadwal",
    wCycle: "Dial Siklus HRT",
    wCycleSub: "menuju dosis berikut · Hari 2 dari 5",
    wLevels: "Kadar Hormon",
    wLevelsSub: "Dalam rentang target · Terkalibrasi",
    wCoach: "Pelatih Gerak",
    wCoachTitle: "15m Tubuh Bawah",
    wCoachDesc: "Ketuk Mulai atau tandai Istirahat langsung dari beranda.",
    wCoachRestBtn: "Istirahat hari ini",
    wCoachStartBtn: "Lanjut 15m",
    wCompanion: "Companion Interaktif",
    wWaterAddBtn: "+1 gelas",
    privEyebrow: "Arsitektur privasi",
    privTitle: "Catatan kesehatanmu tetap di bawah kendalimu",
    privLead:
      "Lunera berjalan sepenuhnya offline tanpa akun. Sinkronisasi Cloud Firestore bersifat opsional, dan cadangan dapat diekspor secara lokal dalam bentuk biasa maupun terenkripsi.",
    specLockTitle: "Kunci biometrik & PIN",
    specLockDesc:
      "PIN 6 digit dengan PBKDF2-HMAC-SHA256 bersalt, biometrik perangkat, masa tenggang 3 detik saat memilih foto, dan Kalkulator Kamuflase opsional.",
    specBackupTitle: "Cadangan terenkripsi",
    specBackupDesc:
      "Ekspor AES-256-GCM (.enc.json) berfrasa sandi yang divalidasi saat dipulihkan agar cadangan versi lama tetap aman.",
    specNotifyTitle: "Pengingat tersamar",
    specNotifyDesc:
      "Notifikasi alarm-manager Android presisi yang disamarkan secara bawaan di layar kunci dengan tombol Tandai selesai dan tunda.",
    specOpenTitle: "Open source",
    specOpenDesc:
      "Dibangun dengan Flutter dan dirilis secara transparan melalui GitHub Actions split-ABI APK.",
    faqEyebrow: "Pertanyaan",
    faq1Q: "Apakah Lunera mewajibkan akun atau internet?",
    faq1A:
      "Tidak. Pencatatan dosis, simulasi farmakokinetik, rotasi titik suntik, jurnal, dan cadangan JSON terenkripsi semuanya berjalan 100% offline. Login Firebase opsional hanya untuk sinkronisasi lintas perangkat jika diaktifkan.",
    faq2Q: "Apakah estimasi kurva hormon adalah nasihat medis?",
    faq2A:
      "Bukan. Kurva adalah estimasi farmakokinetik informatif untuk membantu memvisualisasikan tren dan menyiapkan pertanyaan bagi dokter, bukan pengganti tes darah atau arahan medis.",
    faq3Q: "Bagaimana cara menjaga privasi Lunera di ponsel?",
    faq3A:
      "Aktifkan kunci Biometrik/PIN, nyalakan kamuflase Kalkulator Decoy, pertahankan teks notifikasi tersamar, dan aktifkan penyamaran widget di Pengaturan.",
    faq4Q: "Apakah cadangan versi lama bisa dipulihkan di v3.x?",
    faq4A:
      "Ya. Pembaruan v3.x Deep Twilight Lavender mempertahankan skema cadangan dan validasi yang sama sehingga file JSON biasa maupun terenkripsi lama pulih dengan aman.",
    ctaTitle: "Siap untuk pendamping harian yang lebih tenang?",
    ctaDesc:
      "Unduh APK Android open-source terbaru langsung dari GitHub Releases atau telusuri setiap versi di halaman changelog.",
    ctaChangelogBtn: "Buka changelog",
    footerTagline:
      "Cara yang lebih lembut untuk bertumbuh. Ruang tenang kebugaran personal dan ritme harian offline-first bertema Deep Twilight Lavender dengan privasi biometrik dan kamuflase.",
    footerNavTitle: "Navigasi",
    footerCommunityTitle: "Open source",
    footerChangelog: "Changelog lengkap",
    footerGithub: "Repositori GitHub",
    footerReleases: "Rilis GitHub",
    footerLicense: "Lisensi",
    footerDisclaimer: "Alat informasi kesehatan mandiri, bukan nasihat medis."
  }
};

const CAL_STEPS = [
  {
    pgml: 128,
    x: 40,
    y: 120,
    phaseEn: "Fresh dose uptake",
    phaseId: "Penyerapan awal",
    winEn: "Wait 5 days for trough",
    winId: "Tunggu 5 hari untuk trough",
    noteEn: "Day 0 right after injection. Ester absorption ramps up smoothly over the first 24 hours.",
    noteId: "Hari ke-0 tepat setelah injeksi. Penyerapan ester meningkat bertahap selama 24 jam pertama."
  },
  {
    pgml: 248,
    x: 132,
    y: 36,
    phaseEn: "Peak absorption",
    phaseId: "Puncak serapan",
    winEn: "Wait 4 days for trough",
    winId: "Tunggu 4 hari untuk trough",
    noteEn: "Day 1 reaches peak serum concentration. Labs taken here read higher than baseline trough.",
    noteId: "Hari ke-1 mencapai konsentrasi puncak. Cek darah di sini lebih tinggi dari nilai trough."
  },
  {
    pgml: 204,
    x: 218,
    y: 44,
    phaseEn: "High plateau",
    phaseId: "Dataran tinggi stabil",
    winEn: "Wait 3 days for trough",
    winId: "Tunggu 3 hari untuk trough",
    noteEn: "Day 2 holds steady within target range with gradual ester clearance.",
    noteId: "Hari ke-2 bertahan stabil dalam rentang target dengan peluruhan ester bertahap."
  },
  {
    pgml: 164,
    x: 310,
    y: 72,
    phaseEn: "Mid-cycle plateau",
    phaseId: "Tengah siklus stabil",
    winEn: "Wait 2 days for trough",
    winId: "Tunggu 2 hari untuk trough",
    noteEn: "Day 3 sits near the calm midpoint of a 5-day Estradiol Valerate cycle. Bloodwork is most informative just before your next scheduled dose.",
    noteId: "Hari ke-3 berada di titik tengah siklus 5 hari Estradiol Valerate. Tes darah paling informatif dilakukan tepat sebelum dosis berikutnya."
  },
  {
    pgml: 138,
    x: 402,
    y: 96,
    phaseEn: "Approaching trough",
    phaseId: "Mendekati trough",
    winEn: "Ideal draw tomorrow morning",
    winId: "Ideal cek darah besok pagi",
    noteEn: "Day 4 transitions gently toward trough. Lunera reminds you to schedule lab draws before dosing.",
    noteId: "Hari ke-4 mulai turun perlahan ke titik trough. Lunera mengingatkan jadwal cek lab sebelum dosis berikut."
  },
  {
    pgml: 126,
    x: 492,
    y: 122,
    phaseEn: "Trough window",
    phaseId: "Jendela trough optimal",
    winEn: "Draw blood before next dose",
    winId: "Ambil sampel sebelum dosis",
    noteEn: "Day 5 trough window: the standard clinical moment to measure baseline levels before injecting.",
    noteId: "Hari ke-5 adalah jendela trough: waktu standar klinis untuk mengukur kadar dasar sebelum injeksi."
  },
  {
    pgml: 102,
    x: 566,
    y: 136,
    phaseEn: "Late trough",
    phaseId: "Trough lanjut",
    winEn: "Next dose due",
    winId: "Waktunya dosis berikut",
    noteEn: "Day 6 reflects a slightly delayed cycle; logging your next dose resets the curve cleanly.",
    noteId: "Hari ke-6 menunjukkan jadwal sedikit mundur; mencatat dosis baru akan menyelaraskan kurva kembali."
  }
];

const SITE_DATA = {
  rthigh: {
    titleEn: "Right Thigh",
    titleId: "Paha Kanan",
    descEn: "Fully rested for 14 days. Recommended next site to keep subcutaneous and intramuscular tissue healthy.",
    descId: "Pulih penuh selama 14 hari. Direkomendasikan sebagai titik berikut agar jaringan tetap sehat.",
    pct: 100
  },
  rglute: {
    titleEn: "Right Ventrogluteal",
    titleId: "Ventrogluteal Kanan",
    descEn: "Fully rested for 21 days. Deep muscle site with generous tissue recovery.",
    descId: "Pulih penuh selama 21 hari. Area otot yang nyaman dengan pemulihan jaringan penuh.",
    pct: 100
  },
  lthigh: {
    titleEn: "Left Thigh",
    titleId: "Paha Kiri",
    descEn: "Used 7 days ago. Give this area another week of rest before rotating back.",
    descId: "Dipakai 7 hari lalu. Beri waktu istirahat satu minggu lagi sebelum dipakai kembali.",
    pct: 52
  },
  lglute: {
    titleEn: "Left Ventrogluteal",
    titleId: "Ventrogluteal Kiri",
    descEn: "Fully rested for 28 days. Ready anytime as an alternate rotation zone.",
    descId: "Pulih penuh selama 28 hari. Siap digunakan kapan pun sebagai zona rotasi alternatif.",
    pct: 100
  }
};

const BREATH_DATA = {
  sleep: {
    titleEn: "4-7-8 Sleep",
    titleId: "Tidur 4-7-8",
    descEn: "Inhale 4s, hold 7s, exhale 8s with soft phase haptics and zero countdown pressure.",
    descId: "Tarik 4 detik, tahan 7 detik, embuskan 8 detik dengan getaran halus tanpa tekanan waktu."
  },
  box: {
    titleEn: "Box 4-4-4-4",
    titleId: "Box 4-4-4-4",
    descEn: "Equal four-second cadence to steady heart rate before an injection or busy day.",
    descId: "Ritme seimbang 4 detik untuk menenangkan detak jantung sebelum injeksi atau beraktivitas."
  },
  sigh: {
    titleEn: "Calm Sigh",
    titleId: "Helaan Tenang",
    descEn: "Double nasal inhale followed by a slow, unhurried exhale to release shoulder tension.",
    descId: "Tarik napas ganda perlahan diikuti embusan panjang untuk melepas ketegangan tubuh."
  }
};

const DOSE_MATH_DATA = {
  "2": {
    val: "0.05 mL · 5 U",
    dosesEn: "~32 doses left",
    dosesId: "~32 dosis tersisa"
  },
  "4": {
    val: "0.10 mL · 10 U",
    dosesEn: "~20 doses left",
    dosesId: "~20 dosis tersisa"
  },
  "6": {
    val: "0.15 mL · 15 U",
    dosesEn: "~14 doses left",
    dosesId: "~14 dosis tersisa"
  }
};

const COMPANION_POSES = {
  cheer: {
    img: "images/companion/cheer.webp",
    altEn: "Lunera companion cheering",
    altId: "Companion Lunera menyemangati",
    titleEn: "Calm & steady",
    titleId: "Tenang & stabil",
    descEn: "20 expressive companion poses and 16 sporty coach poses tuned to your cycle rhythm and rest days.",
    descId: "20 pose maskot companion dan 16 pose pelatih gerak yang mengikuti ritme siklus dan hari istirahatmu."
  },
  wave: {
    img: "images/companion/wave.webp",
    altEn: "Lunera companion waving hello",
    altId: "Companion Lunera melambaikan tangan",
    titleEn: "Gentle check-in",
    titleId: "Sapaan harian lembut",
    descEn: "Greets you on open with quiet hydration prompts and cycle context without noisy popups.",
    descId: "Menyapa saat dibuka dengan pengingat hidrasi halus dan konteks siklus tanpa popup berisik."
  },
  explain: {
    img: "images/companion/explain.webp",
    altEn: "Lunera companion explaining care guide",
    altId: "Companion Lunera menjelaskan panduan",
    titleEn: "Clear care guides",
    titleId: "Panduan perawatan jelas",
    descEn: "Walks through injection prep, needle gauges, and lab timing in calm plain language offline.",
    descId: "Memandu persiapan injeksi, ukuran jarum, dan waktu cek lab dengan bahasa tenang secara offline."
  },
  coach: {
    img: "images/companion/coach_greet.webp",
    altEn: "Lunera movement coach ready",
    altId: "Pelatih gerak Lunera siap",
    titleEn: "HRT-aware coach",
    titleId: "Pelatih paham siklus HRT",
    descEn: "Adjusts warm-ups around sore injection sites and celebrates rest days with zero streak guilt.",
    descId: "Menyesuaikan pemanasan di sekitar titik suntik dan menghargai hari istirahat tanpa rasa bersalah."
  }
};

const POSE_ORDER = ["cheer", "wave", "explain", "coach"];

const TOUR_STEPS = [
  { view: "today" },
  { view: "curve", calStep: 1 },
  { view: "curve", calStep: 3 },
  { view: "curve", calStep: 5 },
  { view: "sites", siteKey: "rthigh" },
  { view: "sites", siteKey: "rglute" },
  { view: "calm", breathKey: "sleep" },
  { view: "calm", breathKey: "box" }
];

function prefersReducedMotion() {
  return window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
}

function formatE2(pgml) {
  if (discreetMasked) return "•••";
  if (activeUnit === "pmoll") {
    return `${Math.round(pgml * 3.671)} pmol/L`;
  }
  return `${pgml} pg/mL`;
}

function animateNumber(el, from, to, duration, formatter) {
  if (!el) return;
  if (el._animRaf) {
    cancelAnimationFrame(el._animRaf);
    el._animRaf = 0;
  }
  if (prefersReducedMotion() || duration <= 0) {
    el.textContent = formatter(to);
    return;
  }
  const start = performance.now();
  const step = (now) => {
    const t = Math.min(1, (now - start) / duration);
    const eased = 1 - Math.pow(1 - t, 3);
    const val = from + (to - from) * eased;
    el.textContent = formatter(val);
    if (t < 1) {
      el._animRaf = requestAnimationFrame(step);
    } else {
      el._animRaf = 0;
      el.textContent = formatter(to);
    }
  };
  el._animRaf = requestAnimationFrame(step);
}

function animateSvgPathDraw(pathEl) {
  if (!pathEl || typeof pathEl.getTotalLength !== "function") return;
  if (prefersReducedMotion()) {
    pathEl.style.transition = "none";
    pathEl.style.strokeDasharray = "none";
    pathEl.style.strokeDashoffset = "0";
    return;
  }
  const len = Math.ceil(pathEl.getTotalLength());
  if (!len) return;
  pathEl.style.transition = "none";
  pathEl.style.strokeDasharray = `${len}`;
  pathEl.style.strokeDashoffset = `${len}`;
  void pathEl.getBoundingClientRect();
  pathEl.style.transition = "stroke-dashoffset 720ms cubic-bezier(0.22, 1, 0.36, 1)";
  pathEl.style.strokeDashoffset = "0";
}

let syncNavGlassPill = () => {};
let syncStudioSidebarLens = () => {};

function setupNavGlassPill() {
  const navList = document.querySelector(".site-header .nav-list");
  if (!navList) return;

  let pill = navList.querySelector(".nav-glass-pill");
  if (!pill) {
    pill = document.createElement("span");
    pill.className = "nav-glass-pill";
    pill.setAttribute("aria-hidden", "true");
    navList.prepend(pill);
  }
  navList.classList.add("has-glass-pill");

  const moveToLink = (targetLink) => {
    if (!targetLink || window.innerWidth <= 1024) {
      pill.classList.remove("is-ready");
      return;
    }
    const listRect = navList.getBoundingClientRect();
    const linkRect = targetLink.getBoundingClientRect();
    if (linkRect.width <= 0) return;
    pill.style.width = `${Math.round(linkRect.width)}px`;
    pill.style.transform = `translate3d(${Math.round(linkRect.left - listRect.left)}px, 0, 0)`;
    pill.classList.add("is-ready");
  };

  syncNavGlassPill = () => {
    const activeLink = navList.querySelector(".nav-link.on") || navList.querySelector(".nav-link");
    moveToLink(activeLink);
  };

  navList.querySelectorAll(".nav-link").forEach((link) => {
    link.addEventListener("mouseenter", () => moveToLink(link));
    link.addEventListener("focus", () => moveToLink(link));
  });
  navList.addEventListener("mouseleave", () => syncNavGlassPill());
  navList.addEventListener("focusout", (e) => {
    if (!navList.contains(e.relatedTarget)) syncNavGlassPill();
  });
  window.addEventListener("resize", () => requestAnimationFrame(syncNavGlassPill), { passive: true });
  if (document.fonts && document.fonts.ready) {
    document.fonts.ready.then(() => requestAnimationFrame(syncNavGlassPill));
  }
  requestAnimationFrame(syncNavGlassPill);
}

function setupStudioSidebarLens() {
  const group = document.getElementById("studio-sb-group");
  const lens = document.getElementById("studio-sb-lens");
  if (!group || !lens) return;

  group.classList.add("has-lens");

  const moveToBtn = (btn) => {
    if (!btn || window.innerWidth <= 1024) {
      lens.classList.remove("is-ready");
      return;
    }
    const y = btn.offsetTop;
    const h = btn.offsetHeight;
    if (h <= 0) return;
    lens.style.height = `${Math.round(h)}px`;
    lens.style.transform = `translate3d(0, ${Math.round(y)}px, 0)`;
    lens.classList.add("is-ready");
  };

  syncStudioSidebarLens = () => {
    const activeBtn = group.querySelector(".studio-nav-btn.active") || group.querySelector(".studio-nav-btn");
    moveToBtn(activeBtn);
  };

  group.querySelectorAll(".studio-nav-btn").forEach((btn) => {
    btn.addEventListener("mouseenter", () => moveToBtn(btn));
    btn.addEventListener("focus", () => moveToBtn(btn));
  });
  group.addEventListener("mouseleave", () => syncStudioSidebarLens());
  group.addEventListener("focusout", (e) => {
    if (!group.contains(e.relatedTarget)) syncStudioSidebarLens();
  });
  window.addEventListener("resize", () => requestAnimationFrame(syncStudioSidebarLens), { passive: true });
  requestAnimationFrame(syncStudioSidebarLens);
}

function setupPointerSheen() {
  if (prefersReducedMotion()) return;
  if (!window.matchMedia || !window.matchMedia("(hover: hover) and (pointer: fine)").matches) return;
  let activeEl = null;
  let activeRect = null;
  let rafId = 0;
  let lastClientX = 0;
  let lastClientY = 0;

  const invalidateRect = () => {
    activeRect = null;
  };
  window.addEventListener("scroll", invalidateRect, { passive: true });
  window.addEventListener("resize", invalidateRect, { passive: true });

  document.addEventListener(
    "pointermove",
    (e) => {
      const target = e.target && e.target.closest ? e.target.closest(".glass-hover-sheen") : null;
      if (!target) {
        activeEl = null;
        activeRect = null;
        return;
      }
      if (target !== activeEl) {
        activeEl = target;
        activeRect = null;
      }
      lastClientX = e.clientX;
      lastClientY = e.clientY;
      if (rafId) return;
      rafId = requestAnimationFrame(() => {
        rafId = 0;
        if (!activeEl) return;
        if (!activeRect) activeRect = activeEl.getBoundingClientRect();
        activeEl.style.setProperty("--mx", `${Math.round(lastClientX - activeRect.left)}px`);
        activeEl.style.setProperty("--my", `${Math.round(lastClientY - activeRect.top)}px`);
      });
    },
    { passive: true }
  );

  document.addEventListener(
    "pointerout",
    (e) => {
      if (!activeEl) return;
      const related = e.relatedTarget;
      if (!related || !activeEl.contains(related)) {
        activeEl = null;
        activeRect = null;
      }
    },
    { passive: true }
  );
}

function updateTourButtonUI() {
  const btn = document.getElementById("studio-tour-btn");
  const ico = document.getElementById("studio-tour-ico");
  const label = document.getElementById("studio-tour-label");
  const dict = I18N[activeLang] || I18N.en;
  if (btn) {
    btn.classList.toggle("is-playing", tourPlaying);
    btn.setAttribute("aria-pressed", String(tourPlaying));
  }
  if (label) {
    label.textContent = tourPlaying ? dict.tourPause : dict.tourPlay;
  }
  if (ico) {
    ico.innerHTML = tourPlaying
      ? '<rect x="6" y="4" width="4" height="16" rx="1"/><rect x="14" y="4" width="4" height="16" rx="1"/>'
      : '<polygon points="6 4 20 12 6 20 6 4"/>';
  }
}

function stopStudioTour() {
  if (!tourPlaying && !tourTimer) return;
  tourPlaying = false;
  if (tourTimer) {
    clearInterval(tourTimer);
    tourTimer = 0;
  }
  updateTourButtonUI();
}

function advanceTourStep() {
  tourIndex = (tourIndex + 1) % TOUR_STEPS.length;
  const step = TOUR_STEPS[tourIndex];
  const sameView = step.view === activeView;
  if (!sameView) {
    selectStudioView(step.view, true);
  }
  if (step.calStep !== undefined) renderCalibrator(step.calStep, true);
  if (step.siteKey) renderSiteDetail(step.siteKey);
  if (step.breathKey) renderBreath(step.breathKey);
}

function toggleStudioTour() {
  if (tourPlaying) {
    stopStudioTour();
    return;
  }
  tourPlaying = true;
  updateTourButtonUI();
  advanceTourStep();
  tourTimer = window.setInterval(() => {
    if (document.hidden) return;
    advanceTourStep();
  }, 2700);
}

function triggerStudioViewMotion(view) {
  const panel = document.getElementById(`panel-${view}`);
  if (panel && !prefersReducedMotion()) {
    panel.classList.remove("is-entering");
    void panel.offsetWidth;
    panel.classList.add("is-entering");
  }

  if (view === "today") {
    const ringFill = document.getElementById("studio-ring-fill");
    const targetOffset = demoLogged ? "268" : "116";
    if (ringFill && !prefersReducedMotion()) {
      ringFill.style.transition = "none";
      ringFill.style.strokeDashoffset = "289.03";
      void ringFill.getBoundingClientRect();
      ringFill.style.transition = "stroke-dashoffset 560ms cubic-bezier(0.22, 1, 0.36, 1), stroke 260ms ease";
      ringFill.style.strokeDashoffset = targetOffset;
    }
    const estLevel = document.getElementById("studio-est-level");
    const targetPg = demoLogged ? 128 : 164;
    if (estLevel && !discreetMasked) {
      animateNumber(estLevel, Math.round(targetPg * 0.72), targetPg, 420, (v) => formatE2(Math.round(v)));
    }
    const adh = document.getElementById("studio-adherence-val");
    if (adh) {
      animateNumber(adh, 82, 100, 440, (v) => `${Math.round(v)}%`);
    }
  } else if (view === "curve") {
    animateSvgPathDraw(document.getElementById("studio-e2-path"));
    const item = CAL_STEPS[activeCalStep] || CAL_STEPS[3];
    const lvl = document.getElementById("cal-level-val");
    if (lvl && !discreetMasked) {
      animateNumber(lvl, Math.round(item.pgml * 0.75), item.pgml, 400, (v) => formatE2(Math.round(v)));
    }
  } else if (view === "sites") {
    const data = SITE_DATA[activeSiteKey] || SITE_DATA.rthigh;
    const bar = document.getElementById("site-detail-bar");
    if (bar && !prefersReducedMotion()) {
      bar.style.transition = "none";
      bar.style.transform = "scaleX(0.08)";
      void bar.getBoundingClientRect();
      bar.style.transition = "transform 420ms cubic-bezier(0.22, 1, 0.36, 1), background-color 240ms ease";
      bar.style.transform = `scaleX(${data.pct / 100})`;
    }
  }
}

function renderDynamicValues() {
  const dict = I18N[activeLang] || I18N.en;
  const isId = activeLang === "id";

  // Today spotlight
  const therapyName = document.getElementById("demo-therapy-name");
  const therapyMeta = document.getElementById("demo-therapy-meta");
  const nextDose = document.getElementById("studio-next-dose");
  const nextSite = document.getElementById("studio-next-site");
  const estLevel = document.getElementById("studio-est-level");
  const ringNum = document.getElementById("studio-ring-num");
  const ringUnit = document.getElementById("studio-ring-unit");
  const ringFill = document.getElementById("studio-ring-fill");
  const logLabel = document.getElementById("studio-log-label");
  const toastEl = document.getElementById("studio-toast");

  if (therapyName) {
    therapyName.textContent = discreetMasked
      ? (isId ? "Rutinitas Harian" : "Daily Wellness")
      : "Estradiol Valerate";
  }
  if (therapyMeta) {
    therapyMeta.textContent = discreetMasked
      ? (isId ? "Tersamar · Siklus 5 hari" : "Masked · 5-day schedule")
      : (isId ? "4 mg · Tiap 5 hari · IM" : "4 mg · Every 5 days · IM");
  }
  if (nextDose) {
    nextDose.textContent = demoLogged
      ? (isId ? "Sel, 8 Des · 20:00" : "Tue, 8 Dec · 20:00")
      : (isId ? "Min, 6 Des · 20:00" : "Sun, 6 Dec · 20:00");
  }
  if (nextSite) {
    nextSite.textContent = discreetMasked
      ? "••••••"
      : (isId ? "Paha Kanan (14h pulih)" : "Right Thigh (14d rest)");
  }
  if (estLevel) estLevel.textContent = formatE2(demoLogged ? 128 : 164);
  if (ringNum) ringNum.textContent = demoLogged ? "5" : "3";
  if (ringUnit) ringUnit.textContent = demoLogged ? dict.daysFresh : dict.daysLeft;
  if (ringFill) {
    ringFill.style.strokeDashoffset = demoLogged ? "268" : "116";
    ringFill.style.stroke = demoLogged ? "#7AC9A6" : "#E594B8";
  }
  if (logLabel) {
    logLabel.textContent = demoLogged ? dict.logInjectionDone : dict.logInjectionBtn;
  }
  const logBtnEl = document.getElementById("studio-log-btn");
  if (logBtnEl) {
    logBtnEl.setAttribute("aria-pressed", String(demoLogged));
  }
  if (toastEl) {
    toastEl.textContent = demoLogged ? dict.toastLogged : "";
  }

  // Mask button & Tour button
  const maskBtn = document.getElementById("studio-mask-btn");
  const maskLabel = document.getElementById("studio-mask-label");
  if (maskBtn) maskBtn.setAttribute("aria-pressed", String(discreetMasked));
  if (maskLabel) maskLabel.textContent = discreetMasked ? dict.maskOn : dict.maskOff;
  updateTourButtonUI();

  // Deep-dive Curve Peak/Trough unit sync
  const dvPeakNum = document.getElementById("dv-peak-num");
  const dvTroughNum = document.getElementById("dv-trough-num");
  const peakVal = activeUnit === "pmoll" ? Math.round(248 * 3.671) : 248;
  const troughVal = activeUnit === "pmoll" ? Math.round(126 * 3.671) : 126;
  const unitText = activeUnit === "pmoll" ? "pmol/L" : "pg/mL";
  if (dvPeakNum) {
    dvPeakNum.textContent = String(peakVal);
    const small = dvPeakNum.parentElement && dvPeakNum.parentElement.querySelector("small");
    if (small) small.textContent = unitText;
  }
  if (dvTroughNum) {
    dvTroughNum.textContent = String(troughVal);
    const small = dvTroughNum.parentElement && dvTroughNum.parentElement.querySelector("small");
    if (small) small.textContent = unitText;
  }

  // Widget E2 readout
  const wE2 = document.getElementById("widget-e2-val");
  if (wE2) wE2.textContent = formatE2(164);

  renderCalibrator(activeCalStep, false);
  renderSiteDetail(activeSiteKey);
  renderBreath(activeBreathKey);
  renderDeepDiveFocus(activeDvFocus);
  renderDoseMath(activeDoseMg);
  renderCompanionPose(activeCompanionPose, false);
  renderWidgetStates();
}

function renderCalibrator(step, animateVal = false) {
  const idx = Math.max(0, Math.min(CAL_STEPS.length - 1, Number(step) || 0));
  activeCalStep = idx;
  const item = CAL_STEPS[idx];
  const isId = activeLang === "id";

  const slider = document.getElementById("cycle-scrubber-range");
  if (slider) slider.value = String(idx);

  const lvl = document.getElementById("cal-level-val");
  const phase = document.getElementById("cal-phase-val");
  const win = document.getElementById("cal-window-val");
  const note = document.getElementById("cal-note-text");
  const guide = document.getElementById("cal-guide-line");
  const dot = document.getElementById("cal-marker-dot");
  const ring = document.getElementById("cal-marker-ring");

  if (lvl) {
    if (animateVal && !discreetMasked) {
      const prev = parseInt(lvl.getAttribute("data-last-pg") || String(item.pgml), 10);
      animateNumber(lvl, prev, item.pgml, 280, (v) => formatE2(Math.round(v)));
    } else {
      lvl.textContent = formatE2(item.pgml);
    }
    lvl.setAttribute("data-last-pg", String(item.pgml));
  }
  if (phase) phase.textContent = isId ? item.phaseId : item.phaseEn;
  if (win) win.textContent = isId ? item.winId : item.winEn;
  if (note) note.textContent = isId ? item.noteId : item.noteEn;
  if (guide) {
    guide.setAttribute("x1", String(item.x));
    guide.setAttribute("x2", String(item.x));
  }
  if (dot) {
    dot.setAttribute("cx", String(item.x));
    dot.setAttribute("cy", String(item.y));
  }
  if (ring) {
    ring.setAttribute("cx", String(item.x));
    ring.setAttribute("cy", String(item.y));
  }

  document.querySelectorAll(".curve-tick").forEach((btn) => {
    const s = parseInt(btn.getAttribute("data-step") || "0", 10);
    const on = s === idx;
    btn.classList.toggle("active", on);
    btn.setAttribute("aria-pressed", String(on));
  });
}

function renderSiteDetail(key) {
  const data = SITE_DATA[key] || SITE_DATA.rthigh;
  activeSiteKey = key;
  const isId = activeLang === "id";

  const title = document.getElementById("site-detail-title");
  const desc = document.getElementById("site-detail-desc");
  const pct = document.getElementById("site-detail-pct");
  const bar = document.getElementById("site-detail-bar");
  const meter = document.getElementById("site-detail-meter");

  if (title) title.textContent = isId ? data.titleId : data.titleEn;
  if (desc) desc.textContent = isId ? data.descId : data.descEn;
  if (pct) pct.textContent = `${data.pct}%`;
  if (meter) meter.setAttribute("aria-valuenow", String(data.pct));
  if (bar) {
    bar.style.transform = `scaleX(${data.pct / 100})`;
    bar.style.background = data.pct >= 90 ? "#7AC9A6" : "#E6B87A";
  }

  document.querySelectorAll(".site-item").forEach((btn) => {
    const on = btn.getAttribute("data-site") === key;
    btn.classList.toggle("active", on);
    btn.setAttribute("aria-pressed", String(on));
  });
}

function renderBreath(key) {
  const data = BREATH_DATA[key] || BREATH_DATA.sleep;
  activeBreathKey = key;
  const isId = activeLang === "id";

  const title = document.getElementById("breath-title");
  const desc = document.getElementById("breath-desc");
  if (title) title.textContent = isId ? data.titleId : data.titleEn;
  if (desc) desc.textContent = isId ? data.descId : data.descEn;

  document.querySelectorAll(".breath-pill").forEach((btn) => {
    const on = btn.getAttribute("data-breath") === key;
    btn.classList.toggle("active", on);
    btn.setAttribute("aria-pressed", String(on));
  });
}

function renderDeepDiveFocus(focusKey) {
  activeDvFocus = focusKey === "peak" ? "peak" : "trough";
  const halo = document.getElementById("dv-focus-halo");
  const dot = document.getElementById("dv-focus-dot");
  const isPeak = activeDvFocus === "peak";
  const cx = isPeak ? "78" : "214";
  const cy = isPeak ? "28" : "90";
  const stroke = isPeak ? "#E594B8" : "#7AC9A6";
  const haloFill = isPeak ? "rgba(229, 148, 184, 0.34)" : "rgba(122, 201, 166, 0.28)";

  if (halo) {
    halo.setAttribute("cx", cx);
    halo.setAttribute("cy", cy);
    halo.setAttribute("fill", haloFill);
  }
  if (dot) {
    dot.setAttribute("cx", cx);
    dot.setAttribute("cy", cy);
    dot.setAttribute("stroke", stroke);
  }

  document.querySelectorAll("[data-dv-focus]").forEach((btn) => {
    const on = btn.getAttribute("data-dv-focus") === activeDvFocus;
    btn.classList.toggle("active", on);
    btn.setAttribute("aria-pressed", String(on));
  });
}

function renderDoseMath(mgKey) {
  activeDoseMg = DOSE_MATH_DATA[mgKey] ? mgKey : "4";
  const item = DOSE_MATH_DATA[activeDoseMg];
  const isId = activeLang === "id";

  const label = document.getElementById("dv-draw-label");
  const val = document.getElementById("dv-draw-val");
  const doses = document.getElementById("dv-vial-doses");

  if (label) label.textContent = isId ? `Volume tarik (${activeDoseMg} mg)` : `Draw volume (${activeDoseMg} mg)`;
  if (val) val.textContent = item.val;
  if (doses) doses.textContent = isId ? item.dosesId : item.dosesEn;

  document.querySelectorAll("[data-dose-mg]").forEach((btn) => {
    const on = btn.getAttribute("data-dose-mg") === activeDoseMg;
    btn.classList.toggle("active", on);
    btn.setAttribute("aria-pressed", String(on));
  });
}

function renderCompanionPose(poseKey, animatePop = true) {
  activeCompanionPose = COMPANION_POSES[poseKey] ? poseKey : "cheer";
  const item = COMPANION_POSES[activeCompanionPose];
  const isId = activeLang === "id";

  const img = document.getElementById("dv-companion-img");
  const title = document.getElementById("dv-companion-title");
  const desc = document.getElementById("dv-companion-desc");

  if (img) {
    img.src = item.img;
    img.alt = isId ? item.altId : item.altEn;
    if (animatePop && !prefersReducedMotion()) {
      img.classList.remove("is-popping");
      void img.offsetWidth;
      img.classList.add("is-popping");
    }
  }
  if (title) title.textContent = isId ? item.titleId : item.titleEn;
  if (desc) desc.textContent = isId ? item.descId : item.descEn;

  document.querySelectorAll("[data-pose]").forEach((btn) => {
    const on = btn.getAttribute("data-pose") === activeCompanionPose;
    btn.classList.toggle("active", on);
    btn.setAttribute("aria-pressed", String(on));
  });
}

function renderWidgetStates() {
  const isId = activeLang === "id";
  const dict = I18N[activeLang] || I18N.en;

  const d1Row = document.getElementById("aw-dose-1");
  const d1Tag = document.getElementById("aw-dose-1-tag");
  if (d1Row && d1Tag) {
    d1Row.classList.toggle("is-on", !widgetDose1Logged);
    d1Row.setAttribute("aria-pressed", String(widgetDose1Logged));
    d1Tag.classList.toggle("is-mint", widgetDose1Logged);
    d1Tag.textContent = widgetDose1Logged ? (isId ? "Tercatat" : "Logged") : "4 mg";
  }

  const d2Row = document.getElementById("aw-dose-2");
  const d2Tag = document.getElementById("aw-dose-2-tag");
  if (d2Row && d2Tag) {
    d2Row.classList.toggle("is-on", !widgetDose2Logged);
    d2Row.setAttribute("aria-pressed", String(widgetDose2Logged));
    d2Tag.classList.toggle("is-mint", widgetDose2Logged);
    d2Tag.textContent = widgetDose2Logged ? (isId ? "Tercatat" : "Logged") : "100 mg";
  }

  const coachTitle = document.getElementById("aw-coach-title");
  const coachDesc = document.getElementById("aw-coach-desc");
  const coachBtn = document.getElementById("aw-coach-toggle");
  if (coachTitle && coachDesc && coachBtn) {
    coachBtn.setAttribute("aria-pressed", String(widgetCoachResting));
    if (widgetCoachResting) {
      coachTitle.textContent = isId ? "Hari istirahat tercatat" : "Rest day logged";
      coachDesc.textContent = isId
        ? "Tanpa penalti streak · Peregangan ringan siap besok."
        : "Zero streak penalty · Gentle stretch ready tomorrow.";
      coachBtn.textContent = dict.wCoachStartBtn;
      coachBtn.classList.remove("is-primary");
      coachBtn.classList.add("is-resting");
    } else {
      coachTitle.textContent = dict.wCoachTitle;
      coachDesc.textContent = dict.wCoachDesc;
      coachBtn.textContent = dict.wCoachRestBtn;
      coachBtn.classList.add("is-primary");
      coachBtn.classList.remove("is-resting");
    }
  }

  const waterTitle = document.getElementById("aw-water-title");
  const waterBar = document.getElementById("aw-water-bar");
  const waterMeter = document.getElementById("aw-water-meter");
  if (waterTitle) {
    waterTitle.textContent = isId ? `Hidrasi ${widgetWaterCups}/8` : `Hydration ${widgetWaterCups}/8`;
  }
  if (waterMeter) {
    waterMeter.setAttribute("aria-valuenow", String(widgetWaterCups));
  }
  if (waterBar) {
    waterBar.style.transform = `scaleX(${Math.max(0.08, Math.min(1, widgetWaterCups / 8))})`;
  }
}

function selectStudioView(view, animate = true) {
  const valid = ["today", "curve", "sites", "calm"];
  activeView = valid.includes(view) ? view : "today";
  const dict = I18N[activeLang] || I18N.en;
  const titleMap = {
    today: dict.viewTitleToday,
    curve: dict.viewTitleCurve,
    sites: dict.viewTitleSites,
    calm: dict.viewTitleCalm
  };

  const heading = document.getElementById("studio-view-title");
  if (heading) heading.textContent = titleMap[activeView];

  document.querySelectorAll(".studio-nav-btn").forEach((btn) => {
    const on = btn.getAttribute("data-view") === activeView;
    btn.classList.toggle("active", on);
    btn.setAttribute("aria-selected", String(on));
    btn.setAttribute("tabindex", on ? "0" : "-1");
  });

  valid.forEach((v) => {
    const panel = document.getElementById(`panel-${v}`);
    if (panel) panel.hidden = v !== activeView;
  });

  requestAnimationFrame(syncStudioSidebarLens);
  if (animate) triggerStudioViewMotion(activeView);
}

function syncDownloadLabels() {
  const label =
    activeLang === "id"
      ? `Unduh APK (v${APP_VERSION})`
      : `Download APK (v${APP_VERSION})`;
  document.querySelectorAll(".apk-download-label").forEach((el) => {
    el.textContent = label;
  });
  document.querySelectorAll(".app-version-tag").forEach((el) => {
    const suffix = el.getAttribute("data-ver-suffix") || "";
    el.textContent = `v${APP_VERSION}${suffix}`;
  });
}

function applyLanguage(lang, persist = true) {
  activeLang = lang === "id" ? "id" : "en";
  document.documentElement.lang = activeLang;

  if (persist) {
    try {
      localStorage.setItem("lunera_lang", activeLang);
    } catch (_) {}
  }

  const dict = I18N[activeLang] || I18N.en;
  document.querySelectorAll("[data-i18n]").forEach((el) => {
    const key = el.getAttribute("data-i18n");
    if (key && dict[key] !== undefined) el.textContent = dict[key];
  });
  document.querySelectorAll("[data-i18n-html]").forEach((el) => {
    const key = el.getAttribute("data-i18n-html");
    if (key && dict[key] !== undefined) el.innerHTML = dict[key];
  });

  document.querySelectorAll(".lang-btn").forEach((btn) => {
    const on = btn.getAttribute("data-lang") === activeLang;
    btn.classList.toggle("active", on);
    btn.setAttribute("aria-pressed", String(on));
  });

  syncDownloadLabels();
  selectStudioView(activeView, false);
  renderDynamicValues();
  requestAnimationFrame(() => {
    syncNavGlassPill();
    syncStudioSidebarLens();
  });
}

function setupStudioControls() {
  const shell = document.getElementById("studio-shell");
  const collapseBtn = document.getElementById("studio-collapse-btn");
  if (shell && collapseBtn) {
    collapseBtn.addEventListener("click", () => {
      const collapsed = shell.classList.toggle("is-collapsed");
      collapseBtn.setAttribute("aria-expanded", String(!collapsed));
      setTimeout(() => requestAnimationFrame(syncStudioSidebarLens), 260);
    });
  }

  const tourBtn = document.getElementById("studio-tour-btn");
  if (tourBtn) {
    tourBtn.addEventListener("click", toggleStudioTour);
  }

  const tabButtons = Array.from(document.querySelectorAll(".studio-nav-btn"));
  const tabList = document.getElementById("studio-sb-group");
  const syncTabOrientation = () => {
    if (tabList) {
      tabList.setAttribute("aria-orientation", window.innerWidth <= 1024 ? "horizontal" : "vertical");
    }
  };
  syncTabOrientation();
  window.addEventListener("resize", syncTabOrientation, { passive: true });

  tabButtons.forEach((btn, idx) => {
    btn.addEventListener("click", () => {
      stopStudioTour();
      selectStudioView(btn.getAttribute("data-view"), true);
    });
    btn.addEventListener("keydown", (e) => {
      let nextIdx = -1;
      if (e.key === "ArrowDown" || e.key === "ArrowRight") {
        nextIdx = (idx + 1) % tabButtons.length;
      } else if (e.key === "ArrowUp" || e.key === "ArrowLeft") {
        nextIdx = (idx - 1 + tabButtons.length) % tabButtons.length;
      } else if (e.key === "Home") {
        nextIdx = 0;
      } else if (e.key === "End") {
        nextIdx = tabButtons.length - 1;
      }
      if (nextIdx >= 0) {
        e.preventDefault();
        stopStudioTour();
        const target = tabButtons[nextIdx];
        selectStudioView(target.getAttribute("data-view"), true);
        target.focus();
      }
    });
  });

  document.addEventListener("keydown", (e) => {
    if (!e.altKey) return;
    const map = { "1": "today", "2": "curve", "3": "sites", "4": "calm" };
    if (map[e.key]) {
      e.preventDefault();
      stopStudioTour();
      selectStudioView(map[e.key], true);
    }
  });

  document.querySelectorAll(".unit-btn").forEach((btn) => {
    btn.addEventListener("click", () => {
      const u = btn.getAttribute("data-unit");
      activeUnit = u === "pmoll" ? "pmoll" : "pgml";
      document.querySelectorAll(".unit-btn").forEach((b) => {
        const on = b.getAttribute("data-unit") === activeUnit;
        b.classList.toggle("active", on);
        b.setAttribute("aria-pressed", String(on));
      });
      renderDynamicValues();
    });
  });

  const maskBtn = document.getElementById("studio-mask-btn");
  if (maskBtn) {
    maskBtn.addEventListener("click", () => {
      discreetMasked = !discreetMasked;
      renderDynamicValues();
    });
  }

  const logBtn = document.getElementById("studio-log-btn");
  if (logBtn) {
    logBtn.addEventListener("click", () => {
      stopStudioTour();
      demoLogged = !demoLogged;
      renderDynamicValues();
    });
  }

  const slider = document.getElementById("cycle-scrubber-range");
  if (slider) {
    slider.addEventListener("input", (e) => {
      stopStudioTour();
      renderCalibrator(parseInt(e.target.value, 10), false);
    });
  }
  document.querySelectorAll(".curve-tick").forEach((btn) => {
    btn.addEventListener("click", () => {
      stopStudioTour();
      renderCalibrator(parseInt(btn.getAttribute("data-step") || "0", 10), true);
    });
  });

  document.querySelectorAll(".site-item").forEach((btn) => {
    btn.addEventListener("click", () => {
      stopStudioTour();
      renderSiteDetail(btn.getAttribute("data-site") || "rthigh");
    });
  });

  document.querySelectorAll(".breath-pill").forEach((btn) => {
    btn.addEventListener("click", () => {
      stopStudioTour();
      renderBreath(btn.getAttribute("data-breath") || "sleep");
    });
  });
}

function setupDeepDiveInteractions() {
  document.querySelectorAll("[data-dv-focus]").forEach((btn) => {
    btn.addEventListener("click", () => {
      renderDeepDiveFocus(btn.getAttribute("data-dv-focus") || "trough");
    });
  });

  document.querySelectorAll("[data-dose-mg]").forEach((btn) => {
    btn.addEventListener("click", () => {
      renderDoseMath(btn.getAttribute("data-dose-mg") || "4");
    });
  });

  document.querySelectorAll("[data-pose]").forEach((btn) => {
    btn.addEventListener("click", () => {
      renderCompanionPose(btn.getAttribute("data-pose") || "cheer", true);
    });
  });

  const mascotTrigger = document.getElementById("dv-mascot-trigger");
  if (mascotTrigger) {
    mascotTrigger.addEventListener("click", () => {
      const idx = POSE_ORDER.indexOf(activeCompanionPose);
      const next = POSE_ORDER[(idx + 1) % POSE_ORDER.length];
      renderCompanionPose(next, true);
    });
  }
}

function setupWidgetInteractions() {
  const dose1 = document.getElementById("aw-dose-1");
  if (dose1) {
    dose1.addEventListener("click", () => {
      widgetDose1Logged = !widgetDose1Logged;
      renderWidgetStates();
    });
  }

  const dose2 = document.getElementById("aw-dose-2");
  if (dose2) {
    dose2.addEventListener("click", () => {
      widgetDose2Logged = !widgetDose2Logged;
      renderWidgetStates();
    });
  }

  const coachToggle = document.getElementById("aw-coach-toggle");
  if (coachToggle) {
    coachToggle.addEventListener("click", () => {
      widgetCoachResting = !widgetCoachResting;
      renderWidgetStates();
    });
  }

  const waterBtn = document.getElementById("aw-water-btn");
  if (waterBtn) {
    waterBtn.addEventListener("click", () => {
      widgetWaterCups = widgetWaterCups >= 8 ? 1 : widgetWaterCups + 1;
      renderWidgetStates();
    });
  }
}

function setupScrollProgressFallback() {
  const supportsTimeline =
    typeof CSS !== "undefined" &&
    typeof CSS.supports === "function" &&
    CSS.supports("animation-timeline: scroll()");
  if (supportsTimeline) return;

  let rafId = 0;
  const update = () => {
    rafId = 0;
    const doc = document.documentElement;
    const max = Math.max(1, doc.scrollHeight - window.innerHeight);
    const p = Math.max(0, Math.min(1, (window.scrollY || 0) / max));
    doc.style.setProperty("--scroll-p", p.toFixed(4));
  };
  const schedule = () => {
    if (!rafId) rafId = requestAnimationFrame(update);
  };
  window.addEventListener("scroll", schedule, { passive: true });
  window.addEventListener("resize", schedule, { passive: true });
  update();
}

function setupActiveNav() {
  const navLinks = Array.from(document.querySelectorAll(".nav-list a.nav-link"));
  const header = document.getElementById("site-header");
  const targets = navLinks
    .map((link) => {
      const href = link.getAttribute("href") || "";
      const id = href.startsWith("#") ? href.slice(1) : "";
      const el = id ? document.getElementById(id) : null;
      return el ? { id, el, link, top: 0 } : null;
    })
    .filter(Boolean);

  if (!targets.length) return;
  let currentId = "";
  let scrollRaf = 0;
  let cachedDocHeight = 0;

  const measureTargets = () => {
    const y = window.scrollY || 0;
    cachedDocHeight = document.documentElement.scrollHeight;
    targets.forEach((t) => {
      t.top = t.el.getBoundingClientRect().top + y;
    });
  };

  const setActive = (id) => {
    const changed = id !== currentId;
    currentId = id;
    targets.forEach((t) => {
      const on = t.id === id;
      t.link.classList.toggle("on", on);
      if (on) t.link.setAttribute("aria-current", "location");
      else t.link.removeAttribute("aria-current");
    });
    if (changed) requestAnimationFrame(syncNavGlassPill);
  };

  const updateOnScroll = () => {
    scrollRaf = 0;
    const y = window.scrollY || 0;
    const docHeight = document.documentElement.scrollHeight;
    if (docHeight !== cachedDocHeight) measureTargets();
    if (header) header.classList.toggle("scrolled", y > 24);
    if (y < 80) {
      setActive("studio");
      return;
    }
    const probe = y + Math.min(200, window.innerHeight * 0.3);
    let chosen = "studio";
    targets.forEach((t) => {
      if (probe >= t.top) chosen = t.id;
    });
    if (window.innerHeight + y >= docHeight - 24) {
      chosen = targets[targets.length - 1].id;
    }
    setActive(chosen);
  };

  const onScroll = () => {
    if (!scrollRaf) scrollRaf = requestAnimationFrame(updateOnScroll);
  };

  const onResize = () => {
    measureTargets();
    onScroll();
  };

  targets.forEach((t) => t.link.addEventListener("click", () => setActive(t.id)));
  window.addEventListener("scroll", onScroll, { passive: true });
  window.addEventListener("resize", onResize, { passive: true });
  if (document.fonts && document.fonts.ready) {
    document.fonts.ready.then(onResize);
  }
  measureTargets();
  updateOnScroll();
}

function setupMobileNav() {
  const toggle = document.getElementById("mobile-toggle");
  const navList = document.querySelector(".nav-list");
  const header = document.getElementById("site-header");
  if (!toggle || !navList) return;
  const close = () => {
    navList.classList.remove("active");
    toggle.setAttribute("aria-expanded", "false");
  };
  toggle.addEventListener("click", () => {
    const open = navList.classList.toggle("active");
    toggle.setAttribute("aria-expanded", String(open));
  });
  navList.querySelectorAll("a").forEach((a) => a.addEventListener("click", close));
  document.addEventListener("click", (e) => {
    if (navList.classList.contains("active") && header && !header.contains(e.target)) {
      close();
    }
  });
  document.addEventListener("keydown", (e) => {
    if (e.key === "Escape" && navList.classList.contains("active")) {
      close();
      toggle.focus();
    }
  });
}

function setupScrollReveals() {
  const nodes = document.querySelectorAll("[data-reveal]");
  if (!nodes.length || prefersReducedMotion() || typeof IntersectionObserver === "undefined") {
    return;
  }
  document.documentElement.classList.add("motion-ready");
  const observer = new IntersectionObserver(
    (entries) => {
      entries.forEach((entry) => {
        if (!entry.isIntersecting) return;
        entry.target.classList.add("is-visible");
        if (entry.target.querySelector("#dv-curve-card")) {
          animateSvgPathDraw(document.getElementById("dv-e2-path"));
          const peakTarget = activeUnit === "pmoll" ? Math.round(248 * 3.671) : 248;
          const troughTarget = activeUnit === "pmoll" ? Math.round(126 * 3.671) : 126;
          animateNumber(document.getElementById("dv-peak-num"), Math.round(peakTarget * 0.65), peakTarget, 520, (v) => String(Math.round(v)));
          animateNumber(document.getElementById("dv-trough-num"), Math.round(troughTarget * 0.65), troughTarget, 520, (v) => String(Math.round(v)));
        }
        observer.unobserve(entry.target);
      });
    },
    { threshold: 0.1 }
  );
  nodes.forEach((n) => observer.observe(n));
}

async function fetchLatestReleaseVersion() {
  if (window.location.protocol === "file:") return;
  const controller = typeof AbortController !== "undefined" ? new AbortController() : null;
  const timer = controller ? window.setTimeout(() => controller.abort(), 4000) : 0;
  try {
    const res = await fetch(`https://api.github.com/repos/${REPO_NAME}/releases/latest`, {
      headers: { Accept: "application/vnd.github+json" },
      signal: controller ? controller.signal : undefined
    });
    if (!res.ok) return;
    const data = await res.json();
    const tag = typeof data.tag_name === "string" ? data.tag_name.replace(/^v/i, "") : "";
    if (!tag) return;
    const parseVer = (v) => v.split(".").map((n) => parseInt(n, 10) || 0);
    const a = parseVer(tag);
    const b = parseVer(APP_VERSION);
    if (a[0] > b[0] || (a[0] === b[0] && a[1] > b[1]) || (a[0] === b[0] && a[1] === b[1] && a[2] > b[2])) {
      APP_VERSION = tag;
      syncDownloadLabels();
    }
  } catch (_) {
  } finally {
    if (timer) clearTimeout(timer);
  }
}

function setupIntroSplash() {
  const root = document.documentElement;
  const splash = document.getElementById("v35-splash");
  if (!splash || !root.classList.contains("splash-active")) {
    triggerStudioViewMotion("today");
    return;
  }

  try {
    sessionStorage.setItem("lunera_splash_seen", "1");
  } catch (_) {}

  let finished = false;
  let exiting = false;
  let holdTimer = 0;
  let cleanupTimer = 0;

  const finishNow = () => {
    if (finished) return;
    finished = true;
    clearTimeout(holdTimer);
    clearTimeout(cleanupTimer);
    document.removeEventListener("keydown", onKey);
    root.classList.remove("splash-active", "splash-revealing");
    splash.remove();
    requestAnimationFrame(() => {
      syncNavGlassPill();
      syncStudioSidebarLens();
    });
  };

  const beginExit = (immediate = false) => {
    if (finished) return;
    if (immediate) {
      root.classList.add("splash-revealing");
      triggerStudioViewMotion("today");
      finishNow();
      return;
    }
    if (exiting) return;
    exiting = true;
    root.classList.add("splash-revealing");
    splash.classList.add("is-exiting");
    triggerStudioViewMotion("today");
    cleanupTimer = window.setTimeout(finishNow, 680);
  };

  const onKey = (e) => {
    if (e.key === "Escape") beginExit(true);
  };

  const skipBtn = document.getElementById("v35-splash-skip");
  if (skipBtn) {
    skipBtn.addEventListener("click", (e) => {
      e.stopPropagation();
      beginExit(true);
    });
  }
  splash.addEventListener("click", () => beginExit(true));
  document.addEventListener("keydown", onKey);

  holdTimer = window.setTimeout(() => beginExit(false), 500);
  window.setTimeout(finishNow, 1700);
}

document.addEventListener("DOMContentLoaded", () => {
  if (window.location.protocol === "file:") {
    document.querySelectorAll("[data-changelog-link]").forEach((a) => {
      a.setAttribute("href", "changelog/index.html");
    });
  }

  let savedLang = "en";
  try {
    const stored = localStorage.getItem("lunera_lang");
    if (stored === "id" || stored === "en") savedLang = stored;
  } catch (_) {}

  document.querySelectorAll(".lang-btn").forEach((btn) => {
    btn.addEventListener("click", () => {
      const next = btn.getAttribute("data-lang");
      if (next !== activeLang) applyLanguage(next, true);
    });
  });

  setupStudioControls();
  setupStudioSidebarLens();
  setupDeepDiveInteractions();
  setupWidgetInteractions();
  setupActiveNav();
  setupNavGlassPill();
  setupPointerSheen();
  setupScrollProgressFallback();
  setupMobileNav();
  setupScrollReveals();
  applyLanguage(savedLang, false);
  setupIntroSplash();
  fetchLatestReleaseVersion();
});
