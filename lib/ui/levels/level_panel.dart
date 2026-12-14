part of '../levels.dart';

/// Grafik satu hormon: kurva perkiraan dari catatan dosis (semua cara pakai yang punya profil)
/// ditambah titik hasil lab dan area target. Satuan mengikuti pengaturan.
class LevelPanel extends ConsumerStatefulWidget {
  const LevelPanel(this.hormoneId, {super.key, this.compact = false});
  final String hormoneId;
  final bool compact;
  @override
  ConsumerState<LevelPanel> createState() => _LevelPanelState();
}

class _LevelPanelState extends ConsumerState<LevelPanel> {
  int? days;
  int off = 0; // geser jendela ke belakang, kelipatan lebar jendela
  bool cal = false;
  bool showMood = true; // penanda suasana hati di bawah grafik
  bool project = false;

  @override
  Widget build(BuildContext context) {
    final p = presetOf(widget.hormoneId);
    final theme = Theme.of(context);
    final fg = theme.colorScheme.onSurface, surface = theme.colorScheme.surface;
    final ths = ref.watch(therapiesProvider).value ?? <Therapy>[];
    final logs = ref.watch(logsProvider).value ?? <DoseLog>[];
    final labs = (ref.watch(labsProvider).value ?? <Lab>[])
        .where((l) => l.hormoneId == widget.hormoneId)
        .toList()
      ..sort((a, b) => a.at.compareTo(b.at));
    final band = ref.watch(targetsProvider).value?[widget.hormoneId];
    final prefs = ref.watch(prefsProvider).value ?? const Prefs();
    final u = prefs.unitOf(widget.hormoneId);
    final f = p.units[u] ?? 1.0; // nilai tampil = nilai dasar / f
    final intakes = intakesFor(widget.hormoneId, ths, logs);
    final hasSim = intakes.isNotEmpty;
    final hasTherapyPk = ths.any((t) =>
        (t.hormoneId == widget.hormoneId && pkOf(t.pk) != null) ||
        (t.secondaryHormoneId == widget.hormoneId &&
            pkOf(t.secondaryPk) != null));
    final projected = project && off == 0
        ? projectedIntakes(widget.hormoneId, ths, logs, prefs)
        : const <Intake>[];
    final chartIntakes = project && off == 0
        ? intakesWithProjection(widget.hormoneId, ths, logs, prefs)
        : intakes;
    final hColor = hormoneColor(widget.hormoneId);

    Widget box(List<Widget> kids) => GlassHeroCard(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          radius: R.card,
          accentColor: hColor,
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: kids),
        );

    if (!hasSim && labs.isEmpty) {
      final targetText = band == null
          ? null
          : '${tr('Target')}: ${fmtHormone(band[0] / f, widget.hormoneId, u)}–${fmtHormone(band[1] / f, widget.hormoneId, u)} $u';
      if (widget.compact) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: AppCard(
            padding: const EdgeInsets.all(20),
            accentColor: hColor,
            onTap: () {
              HapticFeedback.selectionClick();
              Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => HormonePage(widget.hormoneId)));
            },
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: hColor,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: hColor.withValues(alpha: 0.6),
                                  blurRadius: 6,
                                  spreadRadius: 1,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              p.name,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: C.mist,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        hasTherapyPk
                            ? tr('Log your first dose to see estimated levels')
                            : tr('No blood test logged yet'),
                        style: TextStyle(
                          fontSize: 12,
                          color: Pastel.mist.withValues(alpha: 0.85),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      gap(8),
                      Text.rich(
                        TextSpan(
                          text: '—',
                          style: display(32,
                              color: C.mist.withValues(alpha: 0.55)),
                          children: [
                            TextSpan(
                              text: ' $u',
                              style: TextStyle(
                                fontSize: 14,
                                color: Pastel.cream.withValues(alpha: 0.78),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (targetText != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          targetText,
                          style: tabular(TextStyle(
                            fontSize: 11.5,
                            color: Pastel.mint.withValues(alpha: 0.90),
                            fontWeight: FontWeight.w600,
                          )),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton.tonalIcon(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    showSheet(
                      context,
                      LabSheet(initialHormoneId: widget.hormoneId),
                    );
                  },
                  icon: const Icon(LucideIcons.plus, size: 15),
                  label: Text(tr('Add Lab')),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ),
          ),
        );
      }
      return box([
        Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: hColor,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: hColor.withValues(alpha: 0.6),
                    blurRadius: 6,
                    spreadRadius: 1,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                hasTherapyPk ? tr('Estimated {0}', [p.name]) : p.name,
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700, color: C.mist),
              ),
            ),
          ],
        ),
        gap(8),
        Text(
          hasTherapyPk
              ? tr('Log your first dose on the Home tab to see estimated levels.')
              : tr('No blood test results logged for {0} yet. Add a lab result to track your levels over time.',
                  [p.name]),
          style: TextStyle(color: Pastel.mist.withValues(alpha: 0.88)),
        ),
        if (targetText != null) ...[
          gap(8),
          Text(
            targetText,
            style: tabular(TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Pastel.mint,
            )),
          ),
        ],
        gap(14),
        FilledButton.tonalIcon(
          onPressed: () {
            HapticFeedback.lightImpact();
            showSheet(context, LabSheet(initialHormoneId: widget.hormoneId));
          },
          icon: const Icon(LucideIcons.plus, size: 16),
          label: Text(tr('Add Lab Result')),
        ),
      ]);
    }

    final (k, nCal) = calibration(intakes, labs);
    final scale = cal && nCal > 0 ? k : 1.0;
    final now = DateTime.now();
    var d = days ?? (hasSim ? (widget.compact ? 30 : 90) : 0);
    if (d == 0 && labs.isEmpty) d = 30;
    final DateTime from, to;
    if (d == 0) {
      from = labs.first.at.subtract(const Duration(days: 1));
      to = (labs.last.at.isAfter(now) ? labs.last.at : now)
          .add(const Duration(days: 1));
    } else {
      final end = now.subtract(Duration(days: off * d));
      from = end.subtract(Duration(days: d));
      to = end.add(Duration(
          days: off == 0 ? (hasSim ? (project ? 60 : 14) : 1) : 1));
    }
    final total = to.difference(from).inMinutes / 1440;
    final sim = simSpots(chartIntakes, from, to,
        scale: scale / f, n: math.max(40, math.min(1200, (total * 8).round())));
    final visibleLabs = [
      for (final l in labs)
        if (!l.at.isBefore(from) && !l.at.isAfter(to)) l,
    ];
    final dots = [
      for (final l in visibleLabs)
        FlSpot(l.at.difference(from).inMinutes / 1440, l.base / f),
    ];
    final bandD = band == null ? null : [band[0] / f, band[1] / f];
    final ys = <double>[
      ...sim.map((s) => s.y),
      ...dots.map((s) => s.y),
      ...?bandD
    ];
    final twoDec = usesTwoDecimals(widget.hormoneId, u);
    final maxVal = ys.isEmpty ? 10.0 : ys.reduce(math.max);
    final top = maxVal <= 0
        ? (twoDec ? 1.0 : 10.0)
        : maxVal * 1.15 + (twoDec ? 0.05 : 1.0);
    final nowX =
        (now.difference(from).inMinutes / 1440).clamp(0.0, total).toDouble();
    final journal = ref.watch(journalProvider).value ?? <JournalEntry>[];
    final moodEntries = [
      for (final e in journal)
        if (e.mood != null && !e.at.isBefore(from) && !e.at.isAfter(to)) e
    ]..sort((a, b) => a.at.compareTo(b.at));
    final moodSpots = [
      for (final e in moodEntries)
        FlSpot(e.at.difference(from).inMinutes / 1440, top * .05)
    ];
    final drawMood = showMood && moodSpots.isNotEmpty;
    final dotBar = dots.isNotEmpty ? (sim.isNotEmpty ? 1 : 0) : -1;
    final moodBar =
        drawMood ? (sim.isNotEmpty ? 1 : 0) + (dots.isNotEmpty ? 1 : 0) : -1;

    final tokens = context.lunera;
    final chart = RepaintBoundary(
      child: LineChart(LineChartData(
      minX: 0,
      maxX: total,
      minY: 0,
      maxY: top,
      gridData: FlGridData(
        drawVerticalLine: false,
        getDrawingHorizontalLine: (_) => FlLine(
          color: fg.withValues(alpha: .08),
          strokeWidth: 1,
          dashArray: [3, 5],
        ),
      ),
      borderData: FlBorderData(show: false),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(),
        rightTitles: const AxisTitles(),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: twoDec ? 44 : 38,
            getTitlesWidget: (v, m) {
              if (v == m.max || v == m.min && v != 0) {
                return const SizedBox.shrink();
              }
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Text(
                  twoDec
                      ? (v == 0 ? '0' : v.toStringAsFixed(2))
                      : (v >= 100 ? v.round().toString() : fmt(v)),
                  style: tabular(TextStyle(
                    fontSize: 10.5,
                    color: tokens.textSecondary.withValues(alpha: 0.78),
                    fontWeight: FontWeight.w500,
                  )),
                  textAlign: TextAlign.right,
                ),
              );
            },
          ),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 28,
            interval: math.max(total / 4, 1),
            getTitlesWidget: (v, m) {
              if (v <= 0.01 || v >= total - 0.01) {
                return const SizedBox.shrink();
              }
              return Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  DateFormat('d MMM', L10n.code)
                      .format(from.add(Duration(minutes: (v * 1440).round()))),
                  style: tabular(TextStyle(
                    fontSize: 10.5,
                    color: tokens.textSecondary.withValues(alpha: 0.78),
                    fontWeight: FontWeight.w500,
                  )),
                ),
              );
            },
          ),
        ),
      ),
      rangeAnnotations: bandD == null
          ? null
          : RangeAnnotations(horizontalRangeAnnotations: [
              HorizontalRangeAnnotation(
                y1: bandD[0],
                y2: bandD[1],
                color: Pastel.mint.withValues(alpha: .10),
              ),
            ]),
      lineTouchData: LineTouchData(
        handleBuiltInTouches: true,
        getTouchedSpotIndicator: (barData, spotIndexes) => [
          for (final _ in spotIndexes)
            TouchedSpotIndicatorData(
              FlLine(
                color: tokens.textPrimary.withValues(alpha: 0.34),
                strokeWidth: 1.2,
                dashArray: [3, 3],
              ),
              FlDotData(
                show: true,
                getDotPainter: (spot, percent, bar, idx) => FlDotCirclePainter(
                  radius: 5.5,
                  color: tokens.textPrimary,
                  strokeWidth: 2.5,
                  strokeColor: hColor,
                ),
              ),
            ),
        ],
        touchTooltipData: LineTouchTooltipData(
          tooltipPadding:
              const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          tooltipRoundedRadius: 12,
          tooltipBorder: BorderSide(
            color: hColor.withValues(alpha: 0.45),
            width: 1,
          ),
          getTooltipColor: (_) =>
              tokens.elevatedSurface.withValues(alpha: 0.94),
          getTooltipItems: (touched) => [
            for (final s in touched)
              LineTooltipItem(
                s.barIndex == moodBar
                    ? tr(moods[moodEntries[s.spotIndex].mood]?.$1 ?? '')
                    : (s.barIndex == dotBar && s.spotIndex < visibleLabs.length
                        ? '${visibleLabs[s.spotIndex].prefix}${fmtHormone(s.y, widget.hormoneId, u)} $u'
                        : '${fmtHormone(s.y, widget.hormoneId, u)} $u'),
                tabular(TextStyle(
                  color: tokens.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                )),
                children: [
                  TextSpan(
                    text:
                        '\n${DateFormat('d MMM · HH:mm', L10n.code).format(from.add(Duration(minutes: (s.x * 1440).round())))}',
                    style: tabular(TextStyle(
                      color: tokens.textSecondary,
                      fontWeight: FontWeight.w500,
                      fontSize: 10.5,
                    )),
                  ),
                ],
              ),
          ],
        ),
      ),
      extraLinesData: ExtraLinesData(
        horizontalLines: [
          if (bandD != null) ...[
            HorizontalLine(
              y: bandD[0],
              color: Pastel.mint.withValues(alpha: 0.28),
              strokeWidth: 1,
              dashArray: [3, 4],
            ),
            HorizontalLine(
              y: bandD[1],
              color: Pastel.mint.withValues(alpha: 0.28),
              strokeWidth: 1,
              dashArray: [3, 4],
            ),
          ],
        ],
        verticalLines: [
          VerticalLine(
            x: nowX,
            color: Pastel.lilac.withValues(alpha: .48),
            strokeWidth: 1.4,
            dashArray: [3, 4],
            label: VerticalLineLabel(
              show: true,
              alignment: Alignment.topRight,
              padding: const EdgeInsets.only(left: 5, top: 2),
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
                color: Pastel.lilac.withValues(alpha: 0.92),
              ),
              labelResolver: (_) => tr('NOW'),
            ),
          ),
        ],
      ),
      lineBarsData: [
        if (sim.isNotEmpty)
          LineChartBarData(
            spots: sim,
            isCurved: true,
            curveSmoothness: 0.36,
            preventCurveOverShooting: true,
            color: hColor,
            barWidth: 2.8,
            isStrokeCapRound: true,
            shadow: Shadow(
              color: hColor.withValues(alpha: 0.50),
              blurRadius: 9,
            ),
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  hColor.withValues(alpha: .30),
                  tokens.brandLavender.withValues(alpha: .09),
                  hColor.withValues(alpha: .0),
                ],
                stops: const [0.0, 0.58, 1.0],
              ),
            ),
          ),
        if (dots.isNotEmpty)
          LineChartBarData(
            spots: dots,
            isCurved: !hasSim,
            preventCurveOverShooting: true,
            color: hColor,
            barWidth: hasSim ? 0 : 2.8,
            isStrokeCapRound: true,
            dotData: FlDotData(
              getDotPainter: (s, pc, b, i) => FlDotCirclePainter(
                radius: 5.5,
                color: surface,
                strokeWidth: 2.8,
                strokeColor: tokens.secondary,
              ),
            ),
          ),
        if (drawMood)
          LineChartBarData(
            spots: moodSpots,
            color: Colors.transparent,
            barWidth: 0,
            dotData: FlDotData(
              getDotPainter: (s, pc, b, i) => FlDotCirclePainter(
                radius: 4.5,
                color: moodColor(moodEntries[i].mood),
                strokeWidth: 0,
              ),
            ),
          ),
      ],
    )),
    );

    String lvl(double v) =>
        fmtHormone(v, widget.hormoneId, u, estimate: true);
    final est = hasSim ? levelAt(intakes, now) * scale / f : null;
    final estText = est == null ? '' : lvl(est);
    final pt = !widget.compact && hasSim ? peakTrough(sim) : null;
    final lastLab = labs.isNotEmpty ? labs.last : null;
    bool? inRange;
    if (band != null && lastLab != null) {
      inRange = lastLab.base >= band[0] && lastLab.base <= band[1];
    }

    if (widget.compact) {
      final sparkPoints = sim.isNotEmpty
          ? [for (final s in sim) s.y]
          : [for (final l in labs) l.base / f];
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: AppCard(
          padding: const EdgeInsets.all(20),
          accentColor: hColor,
          onTap: () {
            HapticFeedback.selectionClick();
            Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => HormonePage(widget.hormoneId)));
          },
          child: Row(
            children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: hColor,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                      color: hColor.withValues(alpha: 0.6),
                                      blurRadius: 6,
                                      spreadRadius: 1),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                p.name,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: C.mist,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          hasSim
                              ? tr('Estimated level now')
                              : (lastLab != null
                                  ? tr('Lab result, {0}', [_date(lastLab.at)])
                                  : tr('No recent data')),
                          style: TextStyle(
                            fontSize: 12,
                            color: Pastel.mist.withValues(alpha: 0.85),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        gap(8),
                        if (est != null)
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text.rich(
                              TextSpan(
                                text: estText,
                                style: display(36, color: C.mist),
                                children: [
                                  TextSpan(
                                    text: ' $u',
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: Pastel.cream.withValues(alpha: 0.88),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else if (lastLab != null)
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text.rich(
                              TextSpan(
                                text: '${lastLab.prefix}${fmtHormone(lastLab.base / f, widget.hormoneId, u)}',
                                style: display(36, color: C.mist),
                                children: [
                                  TextSpan(
                                    text: ' $u',
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: Pastel.cream.withValues(alpha: 0.88),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (lastLab != null && hasSim) ...[
                          const SizedBox(height: 2),
                          Text(
                            tr('Latest lab: {0} {1} ({2})',
                                ['${lastLab.prefix}${fmtHormone(lastLab.base / f, widget.hormoneId, u)}', u, _date(lastLab.at)]),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Pastel.mist.withValues(alpha: 0.75),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                        if (band != null && lastLab != null && inRange != null) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(
                              color: (inRange ? Pastel.mint : C.amber)
                                  .withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: (inRange ? Pastel.mint : C.amber)
                                    .withValues(alpha: 0.45),
                                width: 1,
                              ),
                            ),
                            child: Text(
                              inRange
                                  ? tr('In range')
                                  : (lastLab.base < band[0]
                                      ? tr('Below target')
                                      : tr('Above target')),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: inRange ? Pastel.mint : C.amber,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (sparkPoints.isNotEmpty)
                    SizedBox(
                      width: 116,
                      height: 62,
                      child: _spark(sparkPoints, hColor),
                    )
                  else
                    Icon(LucideIcons.chevronRight,
                        size: 16, color: Pastel.lilac),
                ],
              ),
        ),
      );
    }

    return box([
      Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: hColor,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                    color: hColor.withValues(alpha: 0.6),
                    blurRadius: 6,
                    spreadRadius: 1),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              hasSim ? tr('Estimated {0}', [p.name]) : p.name,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: C.mist,
              ),
            ),
          ),
          if (band != null && lastLab != null && inRange != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color:
                    (inRange ? Pastel.mint : C.amber).withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color:
                      (inRange ? Pastel.mint : C.amber).withValues(alpha: 0.45),
                  width: 1,
                ),
              ),
              child: Text(
                inRange
                    ? tr('In range')
                    : (lastLab.base < band[0]
                        ? tr('Below target')
                        : tr('Above target')),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: inRange ? Pastel.mint : C.amber,
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
          if (widget.compact)
            IconButton(
              tooltip: tr('Open details'),
              onPressed: () {
                HapticFeedback.selectionClick();
                Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => HormonePage(widget.hormoneId)));
              },
              icon: Icon(LucideIcons.chevronRight,
                  size: 18, color: C.iconActive),
            ),
        ],
      ),
      if (est != null) ...[
        gap(12),
        if (pt != null)
          Row(
            children: [
              Expanded(
                child: _GlassKpiTile(
                  label: tr('Est. now'),
                  value: estText,
                  unit: u,
                  accent: hColor,
                  focal: true,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _GlassKpiTile(
                  label: tr('Window peak'),
                  value: lvl(pt.peak),
                  unit: u,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _GlassKpiTile(
                  label: tr('Window trough'),
                  value: lvl(pt.trough),
                  unit: u,
                  valueColor: tokens.brandLavender,
                ),
              ),
            ],
          )
        else
          Text.rich(TextSpan(
              text: estText,
              style: display(38, color: C.mist),
              children: [
                TextSpan(
                    text: tr(' {0} now', [u]),
                    style: TextStyle(
                        fontSize: 13.5,
                        color: Pastel.cream.withValues(alpha: 0.88),
                        fontWeight: FontWeight.w500)),
              ])),
        if (lastLab != null) ...[
          gap(8),
          Text(
            tr('Latest lab: {0} {1} ({2})',
                ['${lastLab.prefix}${fmtHormone(lastLab.base / f, widget.hormoneId, u)}', u, _date(lastLab.at)]),
            style: tabular(TextStyle(
                fontSize: 11.5,
                color: Pastel.mist.withValues(alpha: 0.85),
                fontWeight: FontWeight.w500)),
          ),
        ],
        gap(12),
      ],
      if (!widget.compact && d != 0)
        Row(children: [
          IconButton(
            tooltip: tr('Previous range'),
            onPressed: () {
              HapticFeedback.selectionClick();
              setState(() => off++);
            },
            icon: const Icon(LucideIcons.chevronLeft, size: 18),
            visualDensity: VisualDensity.compact,
          ),
          Expanded(
            child: Center(
              child: Text(
                tr('{0} to {1}',
                    [DateFormat('d MMM', L10n.code).format(from), _date(to)]),
                style: tabular(TextStyle(
                    fontSize: 12,
                    color: Pastel.mist.withValues(alpha: 0.88),
                    fontWeight: FontWeight.w600)),
              ),
            ),
          ),
          IconButton(
            tooltip: tr('Next range'),
            onPressed: off > 0
                ? () {
                    HapticFeedback.selectionClick();
                    setState(() => off--);
                  }
                : null,
            icon: const Icon(LucideIcons.chevronRight, size: 18),
            visualDensity: VisualDensity.compact,
          ),
        ]),
      Container(
        padding: const EdgeInsets.fromLTRB(8, 14, 12, 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              tokens.sectionBackground.withValues(alpha: 0.62),
              tokens.background.withValues(alpha: 0.36),
            ],
          ),
          border: Border.all(
            color: tokens.glassHighlight.withValues(alpha: 0.28),
            width: 0.9,
          ),
        ),
        child: SizedBox(height: widget.compact ? 180 : 256, child: chart),
      ),
      gap(12),
      PillTabs<int>(
        items: [
          for (final w in [
            if (!widget.compact) 7,
            30,
            90,
            180,
            365,
            if (!hasSim && labs.isNotEmpty) 0
          ])
            (
              w,
              switch (w) {
                0 => tr('All'),
                7 => tr('1 wk'),
                30 => tr('1 mo'),
                90 => tr('3 mo'),
                180 => tr('6 mo'),
                _ => tr('1 yr')
              }
            ),
        ],
        value: d,
        onChanged: (w) {
          HapticFeedback.selectionClick();
          setState(() {
            days = w;
            off = 0;
          });
        },
      ),
      if (!widget.compact && (hasSim || moodEntries.isNotEmpty)) ...[
        gap(10),
        Wrap(spacing: 8, runSpacing: 6, children: [
          if (hasSim)
            _GlassFilterPill(
              icon: LucideIcons.calendarClock,
              label: tr('Include upcoming doses'),
              selected: project,
              accent: hColor,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => project = !project);
              },
            ),
          if (hasSim && nCal > 0)
            _GlassFilterPill(
              icon: LucideIcons.sparkles,
              label: tr('Fit to lab results ({0})', [nCal]),
              selected: cal,
              accent: tokens.secondary,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => cal = !cal);
              },
            ),
          if (moodEntries.isNotEmpty)
            _GlassFilterPill(
              icon: LucideIcons.smile,
              label: tr('Mood'),
              selected: showMood,
              accent: tokens.brandLavender,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => showMood = !showMood);
              },
            ),
        ]),
      ],
      gap(10),
      Wrap(
        spacing: 14,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (hasSim) ...[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                    width: 14,
                    height: 3,
                    decoration: BoxDecoration(
                        color: hColor, borderRadius: BorderRadius.circular(2))),
                const SizedBox(width: 5),
                Text(tr('estimated'),
                    style: TextStyle(
                        fontSize: 11.5,
                        color: Pastel.mist.withValues(alpha: 0.85),
                        fontWeight: FontWeight.w500)),
              ],
            ),
          ],
          if (dots.isNotEmpty) ...[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(LucideIcons.circle, size: 12, color: tokens.secondary),
                const SizedBox(width: 5),
                Text(tr('lab result'),
                    style: TextStyle(
                        fontSize: 11.5,
                        color: Pastel.mist.withValues(alpha: 0.85),
                        fontWeight: FontWeight.w500)),
              ],
            ),
          ],
          if (bandD != null) ...[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                        color: Pastel.mint.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(2))),
                const SizedBox(width: 5),
                Text(tr('target'),
                    style: TextStyle(
                        fontSize: 11.5,
                        color: Pastel.mist.withValues(alpha: 0.85),
                        fontWeight: FontWeight.w500)),
              ],
            ),
          ],
        ],
      ),
      if (widget.compact) ...[
        gap(10),
        Center(
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              HapticFeedback.selectionClick();
              Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => HormonePage(widget.hormoneId)));
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(tr('View lab history & calibrate'),
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Pastel.lilac)),
                  const SizedBox(width: 4),
                  Icon(LucideIcons.arrowRight,
                      size: 13, color: Pastel.lilac),
                ],
              ),
            ),
          ),
        ),
      ] else ...[
        if (hasSim) ...[
          gap(8),
          Text(
            tr('Estimates use an average model, not lab results. Everyone\'s levels differ, and dosing decisions stay with your doctor.'),
            style: TextStyle(
                fontSize: 11, color: Pastel.mist.withValues(alpha: 0.75)),
          ),
          if (project && projected.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              tr('Projection assumes upcoming doses are taken as scheduled.'),
              style: TextStyle(
                  fontSize: 11, color: Pastel.mist.withValues(alpha: 0.75)),
            ),
          ],
        ],
        if (drawMood) ...[
          gap(8),
          Wrap(spacing: 12, runSpacing: 4, children: [
            for (final m in moods.entries)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(LucideIcons.circle, size: 10, color: moodColor(m.key)),
                const SizedBox(width: 4),
                Text(tr(m.value.$1),
                    style: TextStyle(
                        fontSize: 11,
                        color: Pastel.mist.withValues(alpha: 0.85))),
              ]),
          ]),
        ],
      ],
    ]);
  }
}

class _GlassKpiTile extends StatelessWidget {
  const _GlassKpiTile({
    required this.label,
    required this.value,
    required this.unit,
    this.accent,
    this.valueColor,
    this.focal = false,
  });

  final String label;
  final String value;
  final String unit;
  final Color? accent;
  final Color? valueColor;
  final bool focal;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    final tint = accent ?? tokens.brandLavender;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(15),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: focal
              ? [
                  tint.withValues(alpha: 0.22),
                  tokens.surface.withValues(alpha: 0.78),
                ]
              : [
                  tokens.elevatedSurface.withValues(alpha: 0.62),
                  tokens.sectionBackground.withValues(alpha: 0.72),
                ],
        ),
        border: Border.all(
          color: focal
              ? tint.withValues(alpha: 0.42)
              : tokens.glassHighlight.withValues(alpha: 0.32),
          width: 0.9,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: tabular(TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: valueColor ?? tokens.textPrimary,
                height: 1.1,
              )),
            ),
          ),
          const SizedBox(height: 1),
          Text(
            unit,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              color: tokens.textSecondary.withValues(alpha: 0.80),
            ),
          ),
        ],
      ),
    );
  }
}

class _GlassFilterPill extends StatelessWidget {
  const _GlassFilterPill({
    required this.icon,
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              color: selected
                  ? accent.withValues(alpha: 0.18)
                  : tokens.sectionBackground.withValues(alpha: 0.50),
              border: Border.all(
                color: selected
                    ? accent.withValues(alpha: 0.55)
                    : tokens.glassHighlight.withValues(alpha: 0.30),
                width: 0.9,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 14,
                  color: selected ? accent : tokens.textSecondary,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? tokens.textPrimary : tokens.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
