import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../guides_data.dart';
import '../models.dart';
import '../notifications.dart';
import '../repo.dart';
import '../schedule.dart';
import '../sim.dart';
import '../theme.dart';
import 'article_page.dart';
import 'insights.dart';
import 'journal.dart' show moodColor;
import 'responsive.dart';
import '../l10n.dart';

part 'levels/levels_page.dart';
part 'levels/level_panel.dart';
part 'levels/hormone_page.dart';
part 'levels/lab_sheet.dart';

String _date(DateTime d) => DateFormat('d MMM y', L10n.code).format(d);

Widget _spark(List<double> ys, [Color? color]) {
  final c = color ?? C.peony;
  final spots = [
    for (var i = 0; i < ys.length; i++) FlSpot(i.toDouble(), ys[i]),
  ];
  return LineChart(LineChartData(
    gridData: const FlGridData(show: false),
    titlesData: const FlTitlesData(show: false),
    borderData: FlBorderData(show: false),
    lineTouchData: const LineTouchData(enabled: false),
    lineBarsData: [
      LineChartBarData(
        spots: spots,
        isCurved: true,
        curveSmoothness: 0.36,
        preventCurveOverShooting: true,
        color: c,
        barWidth: 2.6,
        isStrokeCapRound: true,
        shadow: Shadow(
          color: c.withValues(alpha: 0.45),
          blurRadius: 7,
        ),
        dotData: FlDotData(
          show: spots.isNotEmpty,
          checkToShowDot: (spot, barData) => spot.x == spots.last.x,
          getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
            radius: 3.6,
            color: C.mist,
            strokeWidth: 2.2,
            strokeColor: c,
          ),
        ),
        belowBarData: BarAreaData(
          show: true,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              c.withValues(alpha: .30),
              c.withValues(alpha: .08),
              c.withValues(alpha: .0),
            ],
            stops: const [0.0, 0.62, 1.0],
          ),
        ),
      ),
    ],
  ));
}
