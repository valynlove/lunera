import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../models.dart';
import '../repo.dart';
import '../schedule.dart';
import '../theme.dart';
import '../l10n.dart';
import 'pickup_assistant_sheet.dart';
import 'responsive.dart';

class SuppliesPage extends ConsumerWidget {
  const SuppliesPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = <Supply>[...(ref.watch(suppliesProvider).value ?? <Supply>[])]
      ..sort((a, b) => a.name.compareTo(b.name));
    final ths = items.isEmpty
        ? const <Therapy>[]
        : (ref.watch(therapiesProvider).valueOrNull ?? const <Therapy>[]);
    final meds = items.where((s) => !s.generic).toList();
    final gens = items.where((s) => s.generic).toList();
    final lowCount = items.where((s) => s.low).length;

    final forecasts = {for (final s in items) s.id: estimateSupplyForecast(s, ths)};
    final criticalCount = forecasts.values.where((f) => f != null && (f.urgency == RefillUrgency.critical || f.urgency == RefillUrgency.depleted)).length;
    final reorderSoonCount = forecasts.values.where((f) => f != null && f.urgency == RefillUrgency.reorderSoon).length;

    final bannerColor = criticalCount > 0
        ? C.coral
        : (reorderSoonCount > 0 || lowCount > 0 ? C.amber : C.peony);
    final bannerIcon = criticalCount > 0
        ? LucideIcons.alertTriangle
        : (reorderSoonCount > 0
            ? LucideIcons.truck
            : (lowCount > 0 ? LucideIcons.package : LucideIcons.truck));
    final bannerTitle = criticalCount > 0
        ? tr('{0} {0?item needs|items need} urgent reorder', [criticalCount])
        : (reorderSoonCount > 0
            ? tr('Refill window approaching for {0} {0?item|items}', [reorderSoonCount])
            : (lowCount > 0
                ? tr('{0} {0?item is|items are} running low', [lowCount])
                : tr('Discreet Shipping & Pickup Assistant')));
    final bannerSubtitle = criticalCount > 0
        ? tr('Stock is under 7 days. Plan your reorder now to prevent gaps in therapy.')
        : (reorderSoonCount > 0
            ? tr('Recommended reorder date approaching within the next 7–14 days.')
            : (lowCount > 0
                ? tr('Generate a discreet "Hold at Agent" delivery order template.')
                : tr('Generate "Hold at Agent" delivery templates to prevent packages arriving at family home.')));
    Widget head(String s) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 0, 10),
        child: Text(s,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w700)));
    final isWide = context.isWide;
    final addSupplyBtn = FilledButton.icon(
      onPressed: () => showSheet(context, const SupplySheet()),
      icon: const Icon(LucideIcons.plus, size: 20),
      label: Text(tr('Add Supply'),
          maxLines: 1, overflow: TextOverflow.ellipsis),
      style: FilledButton.styleFrom(
        backgroundColor: C.cloudWhite,
        foregroundColor: C.obsidianInk,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
        elevation: 2,
        shadowColor: C.peony.withValues(alpha: 0.35),
      ),
    );
    final pickupBtn = OutlinedButton.icon(
      onPressed: () => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (_) => const PickupAssistantSheet(),
      ),
      icon: const Icon(LucideIcons.truck, size: 20),
      label: Text(tr('Pickup Assistant'),
          maxLines: 1, overflow: TextOverflow.ellipsis),
      style: OutlinedButton.styleFrom(
        foregroundColor: C.lavender,
        backgroundColor: C.glassTop,
        side: BorderSide(
          color: C.lavender.withValues(alpha: 0.28),
          width: 1.1,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
      ),
    );

    return ListView(
      padding: context.pagePadding(top: 12, bottom: 32),
      children: [
        AdaptivePageFrame(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(tr('Supplies'),
                          style: display(isWide ? 36 : 40)),
                    ),
                  ),
                  if (isWide) ...[
                    pickupBtn,
                    const SizedBox(width: 10),
                    addSupplyBtn,
                  ],
                ],
              ),
              if (!isWide) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(child: addSupplyBtn),
                    const SizedBox(width: 10),
                    Expanded(child: pickupBtn),
                  ],
                ),
              ],
              gap(18),
              if (items.isEmpty)
                Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: Text(tr(
                        'No supplies yet. Track medication, syringes, needles, and other supplies here.')))
              else
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: AppCard(
                    radius: 20,
                    highlight: criticalCount > 0 || reorderSoonCount > 0 || lowCount > 0,
                    accentColor: bannerColor,
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        iconBadge(bannerIcon, bannerColor, size: 38, iconSize: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                bannerTitle,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 13),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                bannerSubtitle,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.78),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: () => showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            useSafeArea: true,
                            backgroundColor: Colors.transparent,
                            builder: (_) => const PickupAssistantSheet(),
                          ),
                          child: Text(tr('Open')),
                        ),
                      ],
                    ),
                  ),
                ),
              if (meds.isNotEmpty) ...[
                head(tr('Medication')),
                AdaptiveGrid(
                  compactColumns: 1,
                  mediumColumns: 2,
                  expandedColumns: 2,
                  minColumnWidth: 320,
                  children: [for (final s in meds) _MedCard(s)],
                ),
              ],
              if (gens.isNotEmpty) ...[
                gap(14),
                head(tr('Equipment')),
                AdaptiveGrid(
                  compactColumns: 1,
                  mediumColumns: 2,
                  expandedColumns: 2,
                  minColumnWidth: 320,
                  children: [for (final s in gens) _GenericCard(s)],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

Widget _forecastChip(BuildContext context, SupplyForecast f) {
  final (color, icon, text) = switch (f.urgency) {
    RefillUrgency.depleted => (
      C.peony,
      LucideIcons.circleAlert,
      tr('Depleted • Reorder immediately'),
    ),
    RefillUrgency.critical => (
      C.coral,
      LucideIcons.alertTriangle,
      tr('Order now • Depletes on {0}',
          [DateFormat('d MMM', L10n.code).format(f.runOutDate)]),
    ),
    RefillUrgency.reorderSoon => (
      C.amber,
      LucideIcons.truck,
      tr('Reorder by {0} ({1}-day buffer)', [
        DateFormat('d MMM', L10n.code).format(f.reorderDate),
        f.bufferDays,
      ]),
    ),
    RefillUrgency.healthy => (
      C.lagoon,
      LucideIcons.calendarCheck,
      f.daysLeft >= 14
          ? tr('Est. ~{0} {0?week|weeks} left (until {1})', [
              (f.daysLeft / 7).round(),
              DateFormat('d MMM y', L10n.code).format(f.runOutDate),
            ])
          : tr('Est. ~{0} {0?day|days} left (until {1})', [
              f.daysLeft,
              DateFormat('d MMM y', L10n.code).format(f.runOutDate),
            ]),
    ),
  };

  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: color.withValues(alpha: 0.32), width: 1),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12.5, color: color),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    ),
  );
}

class _MedCard extends ConsumerWidget {
  const _MedCard(this.s);
  final Supply s;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final today = DateUtils.dateOnly(now);
    final expired = s.expired;
    final low = s.low;
    final color = expired ? C.peony : (low ? C.amber : C.lagoon);
    final repo = ref.read(repoProvider);
    final ths = ref.watch(therapiesProvider).value ?? const <Therapy>[];
    final forecast = estimateSupplyForecast(s, ths);
    final openExp = s.openExpiry;
    final openDaysLeft =
        openExp == null ? null : daysBetween(today, DateUtils.dateOnly(openExp));
    final looksLikeVial = !s.generic &&
        s.openedAt == null &&
        (s.unitLabel.toLowerCase().contains('ml') ||
            s.unitLabel.toLowerCase().contains('vial'));

    return AppCard(
      padding: const EdgeInsets.all(20),
      highlight: expired || low,
      accentColor: color,
      onTap: () => showSheet(context, SupplySheet(initial: s)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                    child: Text(s.name,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700))),
                IconButton.filledTonal(
                    tooltip: tr('Decrease quantity'),
                    onPressed: () => repo?.adjustSupply(s.id, -1),
                    icon: const Icon(LucideIcons.minus)),
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text('${fmt(s.qty)} ${s.unitLabel}',
                        style: tabular(display(20)))),
                IconButton.filledTonal(
                    tooltip: tr('Increase quantity'),
                    onPressed: () => repo?.adjustSupply(s.id, 1),
                    icon: const Icon(LucideIcons.plus)),
              ]),
              gap(14),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value:
                      s.initial <= 0 ? 0 : (s.qty / s.initial).clamp(0.0, 1.0),
                  minHeight: 10,
                  color: color,
                  backgroundColor: color.withValues(alpha: .18),
                ),
              ),
              gap(10),
              Text(
                low
                    ? tr('{0} {0?dose|doses} left, restock soon', [s.doses])
                    : tr('{0} {0?dose|doses} left', [s.doses]),
                style: tabular(const TextStyle()),
              ),
              if (s.deadSpace != null && s.deadSpace! > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    tr('Includes +{0} {1} hub loss/dose', [
                      fmt(s.deadSpace!),
                      s.unitLabel,
                    ]),
                    style: tabular(Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: C.iconDefault) ??
                        const TextStyle()),
                  ),
                ),
              if (forecast != null) ...[
                gap(6),
                _forecastChip(context, forecast),
              ],
              if (openDaysLeft != null) ...[
                gap(6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                  decoration: BoxDecoration(
                    color: (openDaysLeft < 0
                            ? C.coral
                            : (openDaysLeft <= 5 ? C.amber : Pastel.mint))
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: (openDaysLeft < 0
                              ? C.coral
                              : (openDaysLeft <= 5 ? C.amber : Pastel.mint))
                          .withValues(alpha: 0.34),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        openDaysLeft < 0
                            ? LucideIcons.alertTriangle
                            : LucideIcons.flaskConical,
                        size: 12.5,
                        color: openDaysLeft < 0
                            ? C.coral
                            : (openDaysLeft <= 5 ? C.amber : Pastel.mint),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          openDaysLeft < 0
                              ? tr('Open vial past {0}d limit',
                                  [s.beyondUseDays])
                              : tr('Opened • {0}d left ({1}d limit)',
                                  [openDaysLeft, s.beyondUseDays]),
                          style: tabular(TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: openDaysLeft < 0
                                ? C.coral
                                : (openDaysLeft <= 5 ? C.amber : Pastel.mint),
                          )),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ] else if (looksLikeVial) ...[
                const SizedBox(height: 2),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () {
                      repo?.updateSupply(s.copy(openedAt: today));
                    },
                    icon: const Icon(LucideIcons.flaskConical, size: 15),
                    label: Text(tr('Mark vial opened today')),
                    style: TextButton.styleFrom(
                      foregroundColor: C.lavender,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ),
              ],
              if (s.expiry != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                      tr(
                          s.expiry!.isBefore(now)
                              ? 'Expired since {0}'
                              : 'Expires {0}',
                          [DateFormat('d MMM y', L10n.code).format(s.expiry!)]),
                      style: tabular(Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(
                                  color: s.expiry!.isBefore(now)
                                      ? C.peony
                                      : null) ??
                          const TextStyle())),
                ),
            ]),
    );
  }
}

class _GenericCard extends ConsumerWidget {
  const _GenericCard(this.s);
  final Supply s;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final low = s.low;
    final repo = ref.read(repoProvider);
    final ths = ref.watch(therapiesProvider).value ?? const <Therapy>[];
    final forecast = estimateSupplyForecast(s, ths);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(18, 12, 12, 12),
      highlight: low,
      accentColor: low ? C.amber : C.lagoon,
      onTap: () => showSheet(context, SupplySheet(initial: s)),
      child: Row(children: [
        Icon(genericTypes[s.gtype]?.$2 ?? LucideIcons.package,
            color: low ? C.amber : C.lagoon),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              if (s.equipmentTypeLabel != null) ...[
                const SizedBox(height: 2),
                Text(
                  s.syringeType == 'fixed_needle'
                      ? '${tr(s.equipmentTypeLabel!)} · 3 µL'
                      : tr(s.equipmentTypeLabel!),
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: C.lavender.withValues(alpha: 0.9)),
                ),
              ],
              if (forecast != null) ...[
                const SizedBox(height: 4),
                _forecastChip(context, forecast),
              ],
            ],
          ),
        ),
        IconButton.filledTonal(
            tooltip: tr('Decrease quantity'),
            onPressed: () => repo?.adjustSupply(s.id, -1),
            icon: const Icon(LucideIcons.minus)),
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(fmt(s.qty),
                style: tabular(display(20, color: low ? C.amber : null)))),
        IconButton.filledTonal(
            tooltip: tr('Increase quantity'),
            onPressed: () => repo?.adjustSupply(s.id, 1),
            icon: const Icon(LucideIcons.plus)),
      ]),
    );
  }
}

/// Stok baru, atau ubah [initial].
class SupplySheet extends ConsumerStatefulWidget {
  const SupplySheet({super.key, this.initial});
  final Supply? initial;
  @override
  ConsumerState<SupplySheet> createState() => _SupplySheetState();
}

class _SupplySheetState extends ConsumerState<SupplySheet> {
  late bool generic = widget.initial?.generic ?? false;
  late String gtype = widget.initial?.gtype ?? 'syringe';
  late String? syringeType = widget.initial?.syringeType;
  late String? needleType = widget.initial?.needleType;
  late final name = TextEditingController(text: widget.initial?.name ?? '');
  late final qty = TextEditingController(
      text: widget.initial == null ? '' : fmt(widget.initial!.qty));
  late final per =
      TextEditingController(text: fmt(widget.initial?.perDose ?? 1));
  late final label =
      TextEditingController(text: widget.initial?.unitLabel ?? 'vial');
  late final dpu = TextEditingController(
      text: widget.initial?.dosePerUnit == null
          ? ''
          : fmt(widget.initial!.dosePerUnit!));
  late final deadSpaceCtrl = TextEditingController(
      text: widget.initial?.deadSpace == null
          ? ''
          : fmt(widget.initial!.deadSpace!));
  late final budCtrl =
      TextEditingController(text: '${widget.initial?.beyondUseDays ?? 28}');
  late DateTime? expiry = widget.initial?.expiry;
  late DateTime? openedAt = widget.initial?.openedAt;

  @override
  void dispose() {
    name.dispose();
    qty.dispose();
    per.dispose();
    label.dispose();
    dpu.dispose();
    deadSpaceCtrl.dispose();
    budCtrl.dispose();
    super.dispose();
  }

  void _save() {
    final q = parseNum(qty.text);
    if (q == null || q < 0) return;
    final repo = ref.read(repoProvider);
    final old = widget.initial;
    Supply s;
    if (generic) {
      final typed = name.text.trim();
      s = Supply(
        id: old?.id ?? '',
        name: typed.isEmpty ? tr(genericTypes[gtype]!.$1) : typed,
        qty: q,
        initial: old == null ? q : (q > old.initial ? q : old.initial),
        kind: 'generic',
        gtype: gtype,
        syringeType: gtype == 'syringe' ? syringeType : null,
        needleType: gtype == 'needle' ? needleType : null,
      );
    } else {
      final p = parseNum(per.text);
      if (name.text.trim().isEmpty || p == null || p <= 0) return;
      final dead = parseNum(deadSpaceCtrl.text);
      final parsedBud = int.tryParse(budCtrl.text.trim()) ?? 28;
      s = Supply(
        id: old?.id ?? '',
        name: name.text.trim(),
        qty: q,
        initial: old == null ? q : (q > old.initial ? q : old.initial),
        perDose: p,
        unitLabel: label.text.trim().isEmpty ? 'buah' : label.text.trim(),
        expiry: expiry,
        dosePerUnit: parseNum(dpu.text),
        openedAt: openedAt,
        beyondUseDays: parsedBud.clamp(1, 365),
        deadSpace: (dead != null && dead > 0) ? dead : null,
      );
    }
    if (old == null) {
      repo?.addSupply(s);
    } else {
      repo?.updateSupply(s);
    }
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    if (!await confirm(context, tr('Delete this supply?')) || !mounted) return;
    ref.read(repoProvider)?.deleteSupply(widget.initial!.id);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(editing ? tr('Edit supply') : tr('New supply'), style: display(28)),
      gap(16),
      if (!editing)
        Wrap(spacing: 8, children: [
          ChoiceChip(
              label: Text(tr('Medication')),
              selected: !generic,
              onSelected: (_) => setState(() => generic = false)),
          ChoiceChip(
              label: Text(tr('Equipment')),
              selected: generic,
              onSelected: (_) => setState(() => generic = true)),
        ]),
      gap(12),
      if (generic) ...[
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final e in genericTypes.entries)
            ChoiceChip(
                avatar: Icon(e.value.$2, size: 16),
                label: Text(tr(e.value.$1)),
                selected: gtype == e.key,
                onSelected: (_) => setState(() => gtype = e.key)),
        ]),
        gap(10),
        TextField(
            controller: name,
            decoration: InputDecoration(labelText: tr('Name (optional)'))),
        gap(10),
        TextField(
            controller: qty,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: tr('Quantity'))),
        if (gtype == 'syringe') ...[
          gap(12),
          Text(
            tr('Syringe dead-space type (optional)'),
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          gap(6),
          Wrap(spacing: 8, runSpacing: 4, children: [
            ChoiceChip(
              label: Text(tr('Unspecified')),
              selected: syringeType == null,
              onSelected: (_) => setState(() => syringeType = null),
            ),
            ChoiceChip(
              label: Text(tr('Standard')),
              selected: syringeType == 'standard',
              onSelected: (_) => setState(() => syringeType = 'standard'),
            ),
            ChoiceChip(
              label: Text(tr('Low dead space')),
              selected: syringeType == 'low_dead_space',
              onSelected: (_) => setState(() => syringeType = 'low_dead_space'),
            ),
            ChoiceChip(
              label: Text(tr('Fixed needle (3 µL)')),
              selected: syringeType == 'fixed_needle',
              onSelected: (_) => setState(() => syringeType = 'fixed_needle'),
            ),
          ]),
          gap(4),
          Text(
            tr('Automatically picks the matching dead space when logging an injection.'),
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: C.iconDefault),
          ),
        ] else if (gtype == 'needle') ...[
          gap(12),
          Text(
            tr('Needle dead-space type (optional)'),
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          gap(6),
          Wrap(spacing: 8, runSpacing: 4, children: [
            ChoiceChip(
              label: Text(tr('Unspecified')),
              selected: needleType == null,
              onSelected: (_) => setState(() => needleType = null),
            ),
            ChoiceChip(
              label: Text(tr('Standard')),
              selected: needleType == 'standard',
              onSelected: (_) => setState(() => needleType = 'standard'),
            ),
            ChoiceChip(
              label: Text(tr('Low dead space (17 µL)')),
              selected: needleType == 'low_dead_space',
              onSelected: (_) => setState(() => needleType = 'low_dead_space'),
            ),
          ]),
          gap(4),
          Text(
            tr('Automatically picks the matching dead space when paired with a syringe.'),
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: C.iconDefault),
          ),
        ],
      ] else ...[
        TextField(
            controller: name,
            decoration: InputDecoration(
                labelText: tr('Name (e.g. Estradiol valerate 40 mg/mL)'))),
        gap(10),
        Row(children: [
          Expanded(
              child: TextField(
                  controller: qty,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: tr('Quantity')))),
          const SizedBox(width: 10),
          Expanded(
              child: TextField(
                  controller: label,
                  decoration:
                      InputDecoration(labelText: tr('Unit (vial, mL, pill)')))),
        ]),
        gap(10),
        TextField(
            controller: per,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration:
                InputDecoration(labelText: tr('Used per dose (unit above)'))),
        gap(10),
        TextField(
          controller: dpu,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
              labelText: tr('Strength: mg per unit (optional)'),
              helperText: tr(
                  'E.g. 40 for 40 mg/mL. If filled in, usage is calculated from the dose (mg).')),
        ),
        gap(10),
        TextField(
          controller: deadSpaceCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
              labelText: tr('Hub / dead-space loss per dose (optional)'),
              helperText: tr(
                  'E.g. 0.05 mL left in syringe hub so remaining doses stay accurate.')),
        ),
        gap(10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: () async {
                final d = await showDatePicker(
                    context: context,
                    initialDate: expiry ?? DateTime.now(),
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100));
                if (d != null && mounted) setState(() => expiry = d);
              },
              icon: const Icon(LucideIcons.calendarDays, size: 18),
              label: Text(expiry == null
                  ? tr('Expiry date (optional)')
                  : DateFormat('d MMM y', L10n.code).format(expiry!)),
            ),
            if (expiry != null)
              IconButton(
                onPressed: () => setState(() => expiry = null),
                icon: const Icon(LucideIcons.x, size: 18),
                tooltip: tr('Clear expiry date'),
              ),
          ],
        ),
        gap(10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: () async {
                final d = await showDatePicker(
                    context: context,
                    initialDate: openedAt ?? DateTime.now(),
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 30)));
                if (d != null && mounted) setState(() => openedAt = d);
              },
              icon: const Icon(LucideIcons.flaskConical, size: 18),
              label: Text(openedAt == null
                  ? tr('Vial opened date (optional)')
                  : tr('Opened {0}',
                      [DateFormat('d MMM y', L10n.code).format(openedAt!)])),
            ),
            if (openedAt != null)
              IconButton(
                onPressed: () => setState(() => openedAt = null),
                icon: const Icon(LucideIcons.x, size: 18),
                tooltip: tr('Clear opened date'),
              ),
          ],
        ),
        if (openedAt != null) ...[
          gap(10),
          TextField(
            controller: budCtrl,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: tr('Beyond-use days after opening'),
              helperText: tr('Standard multi-dose vial guideline is 28 days.'),
            ),
          ),
        ],
      ],
      gap(20),
      Row(children: [
        if (editing)
          TextButton.icon(
              onPressed: _delete,
              icon: const Icon(LucideIcons.trash2),
              label: Text(tr('Delete'))),
        Expanded(
            child: pillButton(
                editing ? tr('Save changes') : tr('Save supply'), _save)),
      ]),
    ]);
  }
}
