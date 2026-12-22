import 'dart:math' as math;

import 'package:flutter/material.dart';

const List<String> mgpMoisNoms = [
  'Janvier',
  'Février',
  'Mars',
  'Avril',
  'Mai',
  'Juin',
  'Juillet',
  'Août',
  'Septembre',
  'Octobre',
  'Novembre',
  'Décembre',
];

bool mgpEstVbg(Map<String, dynamic> plainte) {
  final tiquet = '${plainte['id_tiquet'] ?? ''}'.trim();
  if (tiquet == '1') return true;
  final label = '${plainte['thematique'] ?? ''}'.toLowerCase();
  return label.contains('violence') || label.contains('vbg');
}

String mgpActionLabel(String code) {
  switch (code) {
    case 'creation':
      return 'Réception plainte';
    case 'envoyer_admin':
      return "Transmise au superviseur MGP";
    case 'traitement':
      return 'Plainte traitée';
    case 'classement':
      return 'Plainte classée';
    case 'transmission_vbg':
      return 'VBG – transmission directe';
    case 'mise_a_jour':
      return 'Mise à jour';
    default:
      return code.isEmpty ? 'Action' : code;
  }
}

Color mgpActionColor(String code) {
  switch (code) {
    case 'creation':
      return const Color(0xFF3B82F6);
    case 'envoyer_admin':
      return const Color(0xFFF59E0B);
    case 'traitement':
      return const Color(0xFF10B981);
    case 'classement':
      return const Color(0xFF8B5CF6);
    case 'transmission_vbg':
      return const Color(0xFFEF4444);
    default:
      return const Color(0xFF64748B);
  }
}

DateTime? mgpParseDate(dynamic raw) {
  final text = raw?.toString().trim() ?? '';
  if (text.isEmpty) return null;
  final direct = DateTime.tryParse(text);
  if (direct != null) return direct;
  // Format jj/mm/aaaa [hh:mm[:ss]]
  final fr = RegExp(
    r'^(\d{1,2})/(\d{1,2})/(\d{4})(?:[ T](\d{1,2}):(\d{2})(?::(\d{2}))?)?',
  ).firstMatch(text);
  if (fr != null) {
    return DateTime(
      int.parse(fr.group(3)!),
      int.parse(fr.group(2)!),
      int.parse(fr.group(1)!),
      int.parse(fr.group(4) ?? '0'),
      int.parse(fr.group(5) ?? '0'),
      int.parse(fr.group(6) ?? '0'),
    );
  }
  // Format aaaa-mm-jj hh:mm:ss avec espaces
  final iso = RegExp(
    r'^(\d{4})-(\d{1,2})-(\d{1,2})[ T](\d{1,2}):(\d{2})(?::(\d{2}))?',
  ).firstMatch(text);
  if (iso != null) {
    return DateTime(
      int.parse(iso.group(1)!),
      int.parse(iso.group(2)!),
      int.parse(iso.group(3)!),
      int.parse(iso.group(4) ?? '0'),
      int.parse(iso.group(5) ?? '0'),
      int.parse(iso.group(6) ?? '0'),
    );
  }
  return null;
}

String mgpFormatDateTime(dynamic raw) {
  final date = mgpParseDate(raw);
  if (date == null) return raw?.toString() ?? '';
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(date.day)}/${two(date.month)}/${date.year} '
      '${two(date.hour)}:${two(date.minute)}';
}

class MgpChartSlice {
  const MgpChartSlice(this.label, this.value, this.color);

  final String label;
  final int value;
  final Color color;
}

class MgpStatsSnapshot {
  MgpStatsSnapshot({
    required this.totalActions,
    required this.parAction,
    required this.parJour,
    required this.jours,
    required this.parAgent,
  });

  final int totalActions;
  final Map<String, int> parAction;
  final Map<String, int> parJour;
  final List<DateTime> jours;
  final Map<String, int> parAgent;

  int countAction(String code) => parAction[code] ?? 0;

  int get traitees => countAction('traitement');
  int get envoyees => countAction('envoyer_admin');
  int get classees => countAction('classement');
  int get vbg => countAction('transmission_vbg');

  factory MgpStatsSnapshot.from(List<Map<String, dynamic>> actions) {
    final parAction = <String, int>{};
    final parJourBrut = <DateTime, int>{};
    final parAgent = <String, int>{};
    for (final action in actions) {
      final code = '${action['action'] ?? ''}'.trim();
      if (code.isEmpty) continue;
      parAction[code] = (parAction[code] ?? 0) + 1;
      final date = mgpParseDate(action['date']);
      if (date != null) {
        final jour = DateTime(date.year, date.month, date.day);
        parJourBrut[jour] = (parJourBrut[jour] ?? 0) + 1;
      }
      final agent = '${action['auteur'] ?? ''}'.trim();
      if (agent.isNotEmpty && '${action['roleAuteur'] ?? ''}' != '99') {
        parAgent[agent] = (parAgent[agent] ?? 0) + 1;
      }
    }

    final List<DateTime> jours = [];
    final Map<String, int> parJour = {};
    if (parJourBrut.isNotEmpty) {
      final dates = parJourBrut.keys.toList()..sort();
      var debut = dates.first;
      final fin = dates.last;
      if (fin.difference(debut).inDays > 31) {
        debut = fin.subtract(const Duration(days: 30));
      }
      for (var d = debut;
          !d.isAfter(fin);
          d = DateTime(d.year, d.month, d.day + 1)) {
        jours.add(d);
        parJour['${d.year}-${d.month}-${d.day}'] = parJourBrut[d] ?? 0;
      }
    }

    return MgpStatsSnapshot(
      totalActions: actions.length,
      parAction: parAction,
      parJour: parJour,
      jours: jours,
      parAgent: parAgent,
    );
  }
}

class MgpStatsPanel extends StatelessWidget {
  const MgpStatsPanel({
    Key? key,
    required this.title,
    required this.actions,
    this.subtitle,
    this.actionWidget,
    this.showAgents = false,
  }) : super(key: key);

  final String title;
  final String? subtitle;
  final List<Map<String, dynamic>> actions;
  final Widget? actionWidget;
  final bool showAgents;

  @override
  Widget build(BuildContext context) {
    final stats = MgpStatsSnapshot.from(actions);
    final slices = stats.parAction.entries.map((entry) {
      return MgpChartSlice(
        mgpActionLabel(entry.key),
        entry.value,
        mgpActionColor(entry.key),
      );
    }).toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final agents = stats.parAgent.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final pieCard = _ChartCard(
      title: "Répartition des actions",
      accent: const Color(0xFF3B82F6),
      child: stats.totalActions == 0
          ? const _EmptyChart(
              icon: Icons.pie_chart_outline_rounded,
              text: "Aucune action sur ce mois",
            )
          : Row(
              children: [
                _DonutChart(
                  slices: slices,
                  total: stats.totalActions,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.zero,
                    physics: const NeverScrollableScrollPhysics(),
                    children: slices.take(6).map((slice) {
                      final pourcentage = stats.totalActions == 0
                          ? 0
                          : (slice.value * 100 / stats.totalActions).round();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Row(
                          children: [
                            Container(
                              width: 9,
                              height: 9,
                              decoration: BoxDecoration(
                                color: slice.color,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                slice.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF334155),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${slice.value}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '$pourcentage%',
                              style: const TextStyle(
                                fontSize: 10,
                                color: Color(0xFF94A3B8),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
    );

    final lineCard = _ChartCard(
      title: "Activité par jour",
      accent: const Color(0xFF10B981),
      trailing: stats.jours.isEmpty
          ? null
          : Text(
              "${stats.jours.length} jour(s)",
              style: const TextStyle(
                fontSize: 10,
                color: Color(0xFF94A3B8),
                fontWeight: FontWeight.w600,
              ),
            ),
      child: stats.jours.isEmpty
          ? const _EmptyChart(
              icon: Icons.show_chart_rounded,
              text: "Aucune activité sur ce mois",
            )
          : CustomPaint(
              painter: _AreaLineChartPainter(
                stats.jours,
                stats.parJour,
              ),
              child: const SizedBox.expand(),
            ),
    );

    final agentsCard = _ChartCard(
      title: "Actions par agent",
      accent: const Color(0xFF8B5CF6),
      child: agents.isEmpty
          ? const _EmptyChart(
              icon: Icons.people_outline_rounded,
              text: "Aucune action agent",
            )
          : _AgentList(agents: agents),
    );

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFFFFFF), Color(0xFFF4F8FF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2EAF6)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0D47A1).withAlpha(18),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final bool narrow = constraints.maxWidth < 580;
          final double kpiWidth = narrow
              ? (constraints.maxWidth - 8) / 2
              : math.max(96.0, (constraints.maxWidth - 32) / 5);

          final kpiCards = <Widget>[
            _KpiCard(
              width: kpiWidth,
              label: "Actions",
              value: stats.totalActions,
              icon: Icons.bolt_rounded,
              color: const Color(0xFF2563EB),
            ),
            _KpiCard(
              width: kpiWidth,
              label: "Transmises",
              value: stats.envoyees,
              icon: Icons.send_rounded,
              color: const Color(0xFFF59E0B),
            ),
            _KpiCard(
              width: kpiWidth,
              label: "Traitées",
              value: stats.traitees,
              icon: Icons.task_alt_rounded,
              color: const Color(0xFF10B981),
            ),
            _KpiCard(
              width: kpiWidth,
              label: "Classées",
              value: stats.classees,
              icon: Icons.inventory_2_rounded,
              color: const Color(0xFF8B5CF6),
            ),
            _KpiCard(
              width: kpiWidth,
              label: "VBG directs",
              value: stats.vbg,
              icon: Icons.mark_email_unread_rounded,
              color: const Color(0xFFEF4444),
            ),
          ];

          final Widget charts = narrow
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(height: 160, child: pieCard),
                    const SizedBox(height: 10),
                    SizedBox(height: 166, child: lineCard),
                    if (showAgents) ...[
                      const SizedBox(height: 10),
                      SizedBox(height: 195, child: agentsCard),
                    ],
                  ],
                )
              : SizedBox(
                  height: 152,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: showAgents ? 11 : 1, child: pieCard),
                      const SizedBox(width: 10),
                      Expanded(flex: showAgents ? 13 : 1, child: lineCard),
                      if (showAgents) ...[
                        const SizedBox(width: 10),
                        Expanded(flex: 10, child: agentsCard),
                      ],
                    ],
                  ),
                );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF1D4ED8), Color(0xFF38BDF8)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF2563EB).withAlpha(60),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.insights_rounded,
                      color: Colors.white,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F2A4A),
                          ),
                        ),
                        if (subtitle != null && subtitle!.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: Text(
                              subtitle!,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              if (actionWidget != null) ...[
                const SizedBox(height: 10),
                actionWidget!,
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: kpiCards,
              ),
              const SizedBox(height: 12),
              charts,
            ],
          );
        },
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.width,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final double width;
  final String label;
  final int value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: color.withAlpha(14),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withAlpha(42)),
        ),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: color.withAlpha(32),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, size: 16, color: color),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$value',
                    style: const TextStyle(
                      fontSize: 16,
                      height: 1.05,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10,
                      color: Color(0xFF64748B),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.title,
    required this.accent,
    required this.child,
    this.trailing,
  });

  final String title;
  final Color accent;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(235),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withAlpha(10),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 3,
                height: 12,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF334155),
                  ),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 6),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _EmptyChart extends StatelessWidget {
  const _EmptyChart({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 30, color: const Color(0xFFCBD5E1)),
          const SizedBox(height: 4),
          Text(
            text,
            style: const TextStyle(
              fontSize: 10.5,
              color: Color(0xFF94A3B8),
            ),
          ),
        ],
      ),
    );
  }
}

class _DonutChart extends StatelessWidget {
  const _DonutChart({required this.slices, required this.total});

  final List<MgpChartSlice> slices;
  final int total;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 106,
      height: 106,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 550),
        curve: Curves.easeOutCubic,
        builder: (context, progress, _) {
          return Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: const Size(106, 106),
                painter: _DonutPainter(slices, total, progress),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$total',
                    style: const TextStyle(
                      fontSize: 20,
                      height: 1,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    "Actions",
                    style: TextStyle(
                      fontSize: 9.5,
                      color: Color(0xFF64748B),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.slices, this.total, this.progress);

  final List<MgpChartSlice> slices;
  final int total;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    const strokeWidth = 16.0;
    final radius = math.min(size.width, size.height) / 2 - strokeWidth / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final background = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..color = const Color(0xFFE8EEF7);
    canvas.drawCircle(center, radius, background);
    if (total <= 0) return;

    var start = -math.pi / 2;
    for (final slice in slices) {
      final sweep = (slice.value / total) * math.pi * 2 * progress;
      if (sweep > 0) {
        final paint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.round
          ..color = slice.color;
        canvas.drawArc(rect, start, sweep, false, paint);
      }
      start += (slice.value / total) * math.pi * 2 * progress;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.total != total ||
        oldDelegate.slices != slices;
  }
}

class _AreaLineChartPainter extends CustomPainter {
  _AreaLineChartPainter(this.jours, this.parJour);

  final List<DateTime> jours;
  final Map<String, int> parJour;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 24.0;
    const bottom = 20.0;
    const top = 8.0;
    const right = 8.0;
    final chart = Rect.fromLTRB(
      left,
      top,
      size.width - right,
      size.height - bottom,
    );

    final values = jours
        .map((d) => parJour['${d.year}-${d.month}-${d.day}'] ?? 0)
        .toList();
    final maxValue = math.max(1, values.fold<int>(0, math.max));

    // Grille horizontale en pointillés
    final gridPaint = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = chart.top + chart.height * i / 3;
      final value = (maxValue * (3 - i) / 3).round();
      _drawDashedLine(
        canvas,
        Offset(chart.left, y),
        Offset(chart.right, y),
        gridPaint,
      );
      _drawText(
        canvas,
        '$value',
        Offset(2, y - 5),
        const Color(0xFF94A3B8),
        9,
      );
    }

    if (jours.isEmpty) return;

    final points = <Offset>[];
    for (var i = 0; i < jours.length; i++) {
      final x = jours.length == 1
          ? chart.center.dx
          : chart.left + chart.width * i / (jours.length - 1);
      final y = chart.bottom - chart.height * values[i] / maxValue;
      points.add(Offset(x, y));
    }

    // Aire dégradée sous la courbe
    final linePath = _smoothPath(points);
    final areaPath = Path.from(linePath)
      ..lineTo(points.last.dx, chart.bottom)
      ..lineTo(points.first.dx, chart.bottom)
      ..close();
    final areaPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0x552563EB), Color(0x052563EB)],
      ).createShader(chart);
    canvas.drawPath(areaPath, areaPaint);

    // Courbe
    final linePaint = Paint()
      ..color = const Color(0xFF2563EB)
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(linePath, linePaint);

    // Points
    for (var i = 0; i < points.length; i++) {
      final isLast = i == points.length - 1;
      if (isLast) {
        canvas.drawCircle(
          points[i],
          7,
          Paint()..color = const Color(0xFF2563EB).withAlpha(35),
        );
      }
      canvas.drawCircle(
        points[i],
        isLast ? 4 : 3,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        points[i],
        isLast ? 4 : 3,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xFF2563EB),
      );
    }

    // Libellés des dates (jusqu'à 4)
    String label(DateTime d) =>
        '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
    final indexes = <int>{0, jours.length - 1};
    if (jours.length >= 3) {
      indexes.add((jours.length - 1) ~/ 3);
      indexes.add(((jours.length - 1) * 2) ~/ 3);
    }
    final sorted = indexes.toList()..sort();
    for (final index in sorted) {
      final text = label(jours[index]);
      final width = text.length * 5.0;
      var x = points[index].dx - width / 2;
      x = x.clamp(chart.left, chart.right - width);
      _drawText(
        canvas,
        text,
        Offset(x, chart.bottom + 5),
        const Color(0xFF94A3B8),
        9,
      );
    }
  }

  Path _smoothPath(List<Offset> points) {
    final path = Path();
    if (points.isEmpty) return path;
    path.moveTo(points.first.dx, points.first.dy);
    if (points.length == 1) return path;
    for (var i = 0; i < points.length - 1; i++) {
      final p0 = i == 0 ? points[i] : points[i - 1];
      final p1 = points[i];
      final p2 = points[i + 1];
      final p3 = i + 2 < points.length ? points[i + 2] : p2;
      final cp1 = Offset(
        p1.dx + (p2.dx - p0.dx) / 6,
        p1.dy + (p2.dy - p0.dy) / 6,
      );
      final cp2 = Offset(
        p2.dx - (p3.dx - p1.dx) / 6,
        p2.dy - (p3.dy - p1.dy) / 6,
      );
      path.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, p2.dx, p2.dy);
    }
    return path;
  }

  void _drawDashedLine(
    Canvas canvas,
    Offset start,
    Offset end,
    Paint paint,
  ) {
    const dash = 5.0;
    const gap = 4.0;
    var x = start.dx;
    while (x < end.dx) {
      final x2 = math.min(x + dash, end.dx);
      canvas.drawLine(Offset(x, start.dy), Offset(x2, end.dy), paint);
      x += dash + gap;
    }
  }

  void _drawText(
    Canvas canvas,
    String text,
    Offset offset,
    Color color,
    double fontSize,
  ) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _AreaLineChartPainter oldDelegate) => true;
}

class _AgentList extends StatelessWidget {
  const _AgentList({required this.agents});

  final List<MapEntry<String, int>> agents;

  @override
  Widget build(BuildContext context) {
    final maxValue = agents.isEmpty ? 1 : agents.first.value;
    const palette = [
      Color(0xFF2563EB),
      Color(0xFF10B981),
      Color(0xFFF59E0B),
      Color(0xFF8B5CF6),
      Color(0xFFEF4444),
      Color(0xFF0EA5E9),
    ];
    return ListView.separated(
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: math.min(agents.length, 5),
      separatorBuilder: (_, __) => const SizedBox(height: 6),
      itemBuilder: (_, index) {
        final entry = agents[index];
        final color = palette[index % palette.length];
        final initial = entry.key.trim().isEmpty
            ? '?'
            : entry.key.trim().substring(0, 1).toUpperCase();
        return Row(
          children: [
            CircleAvatar(
              radius: 12,
              backgroundColor: color.withAlpha(28),
              child: Text(
                initial,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.key,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF334155),
                    ),
                  ),
                  const SizedBox(height: 3),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: entry.value / maxValue,
                      minHeight: 4,
                      backgroundColor: const Color(0xFFE8EEF7),
                      valueColor: AlwaysStoppedAnimation<Color>(color),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 7),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: color.withAlpha(20),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '${entry.value}',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
