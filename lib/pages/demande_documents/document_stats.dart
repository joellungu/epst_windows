import 'dart:math' as math;

import 'package:flutter/material.dart';

class DocumentChartSlice {
  const DocumentChartSlice(this.label, this.value, this.color);

  final String label;
  final int value;
  final Color color;
}

class DocumentStatsSnapshot {
  DocumentStatsSnapshot({
    required this.total,
    required this.enAttente,
    required this.validees,
    required this.refusees,
    required this.expirees,
    required this.revenus,
    required this.parType,
    required this.parTypeValide,
    required this.parProvince,
    required this.jours,
    required this.valeursParJour,
  });

  final int total;
  final int enAttente;
  final int validees;
  final int refusees;
  final int expirees;
  final double revenus;
  final Map<String, int> parType;
  final Map<String, int> parTypeValide;
  final Map<String, int> parProvince;
  final List<DateTime> jours;
  final List<int> valeursParJour;

  factory DocumentStatsSnapshot.from(
    List<Map<String, dynamic>> demandes,
    double Function(String type) prixPourType,
  ) {
    int enAttente = 0;
    int validees = 0;
    int refusees = 0;
    int expirees = 0;
    double revenus = 0;
    final parType = <String, int>{};
    final parTypeValide = <String, int>{};
    final parProvince = <String, int>{};
    final parJourBrut = <DateTime, int>{};

    for (final demande in demandes) {
      final statut = _mapInt(demande['valider']);
      final type = _mapText(
        demande,
        ['documenrDemande'],
        fallback: 'Document',
      );
      parType[type] = (parType[type] ?? 0) + 1;
      if (statut == 0) enAttente++;
      if (statut == 1) {
        validees++;
        parTypeValide[type] = (parTypeValide[type] ?? 0) + 1;
        revenus += prixPourType(type);
      }
      if (statut == 2) refusees++;
      if (statut == 3) expirees++;

      final province = _mapText(
        demande,
        ['provinceEducationnel', 'provinceEcole'],
        fallback: 'Non renseignée',
      );
      parProvince[province] = (parProvince[province] ?? 0) + 1;

      final date = _parseDocumentDate(_mapText(demande, ['datedemande']));
      if (date != null) {
        final jour = DateTime(date.year, date.month, date.day);
        parJourBrut[jour] = (parJourBrut[jour] ?? 0) + 1;
      }
    }

    final jours = <DateTime>[];
    final valeurs = <int>[];
    if (parJourBrut.isNotEmpty) {
      final dates = parJourBrut.keys.toList()..sort();
      var debut = dates.first;
      final fin = dates.last;
      if (fin.difference(debut).inDays > 30) {
        debut = DateTime(fin.year, fin.month, fin.day - 30);
      }
      for (var d = debut;
          !d.isAfter(fin);
          d = DateTime(d.year, d.month, d.day + 1)) {
        jours.add(d);
        valeurs.add(parJourBrut[DateTime(d.year, d.month, d.day)] ?? 0);
      }
    }

    return DocumentStatsSnapshot(
      total: demandes.length,
      enAttente: enAttente,
      validees: validees,
      refusees: refusees,
      expirees: expirees,
      revenus: revenus,
      parType: parType,
      parTypeValide: parTypeValide,
      parProvince: parProvince,
      jours: jours,
      valeursParJour: valeurs,
    );
  }
}

String _mapText(Map map, List<String> keys, {String fallback = ''}) {
  for (final key in keys) {
    final value = map[key];
    if (value != null && value.toString().trim().isNotEmpty) {
      return value.toString().trim();
    }
  }
  return fallback;
}

int _mapInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('${value ?? 0}') ?? 0;
}

DateTime? _parseDocumentDate(dynamic raw) {
  final texte = raw?.toString().trim() ?? '';
  if (texte.isEmpty) return null;
  final direct = DateTime.tryParse(texte);
  if (direct != null) return direct;
  final fr = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})').firstMatch(texte);
  if (fr != null) {
    return DateTime(
      int.parse(fr.group(3)!),
      int.parse(fr.group(2)!),
      int.parse(fr.group(1)!),
    );
  }
  final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(texte);
  if (iso != null) {
    return DateTime(
      int.parse(iso.group(1)!),
      int.parse(iso.group(2)!),
      int.parse(iso.group(3)!),
    );
  }
  return null;
}

String _formatMontant(double value) {
  return value.toStringAsFixed(value == value.roundToDouble() ? 0 : 2);
}

class DocumentStatsPanel extends StatelessWidget {
  const DocumentStatsPanel({
    Key? key,
    required this.title,
    required this.demandes,
    required this.prixPourType,
    this.subtitle,
    this.compact = false,
    this.showDetails = false,
  }) : super(key: key);

  final String title;
  final String? subtitle;
  final List<Map<String, dynamic>> demandes;
  final double Function(String type) prixPourType;
  final bool compact;
  final bool showDetails;

  @override
  Widget build(BuildContext context) {
    final stats = DocumentStatsSnapshot.from(demandes, prixPourType);
    final statusSlices = [
      DocumentChartSlice('En attente', stats.enAttente, const Color(0xFF3B82F6)),
      DocumentChartSlice('Validées', stats.validees, const Color(0xFF10B981)),
      DocumentChartSlice('Refusées', stats.refusees, const Color(0xFFEF4444)),
      DocumentChartSlice('Expirées', stats.expirees, const Color(0xFFF59E0B)),
    ].where((slice) => slice.value > 0).toList();

    final types = stats.parType.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final provinces = stats.parProvince.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final statusCard = _DocumentChartCard(
      title: "Répartition par statut",
      accent: const Color(0xFF3B82F6),
      child: stats.total == 0
          ? const _DocumentEmptyChart(
              icon: Icons.pie_chart_outline_rounded,
              text: "Aucune demande",
            )
          : _StatusDonutContent(slices: statusSlices, total: stats.total),
    );

    final lineCard = _DocumentChartCard(
      title: "Demandes par jour",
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
          ? const _DocumentEmptyChart(
              icon: Icons.show_chart_rounded,
              text: "Aucune demande enregistrée",
            )
          : CustomPaint(
              painter: _DocumentAreaLinePainter(
                stats.jours,
                stats.valeursParJour,
              ),
              child: const SizedBox.expand(),
            ),
    );

    final typesCard = _DocumentChartCard(
      title: "Top types de documents",
      accent: const Color(0xFF8B5CF6),
      child: types.isEmpty
          ? const _DocumentEmptyChart(
              icon: Icons.description_outlined,
              text: "Aucun type de document",
            )
          : _DocumentBarList(
              entries: types,
              maxItems: 5,
              scrollable: true,
            ),
    );

    final details = !compact && showDetails
        ? _buildDetails(stats, types, provinces)
        : null;

    return Container(
      margin: compact
          ? const EdgeInsets.fromLTRB(12, 12, 12, 8)
          : EdgeInsets.zero,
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
              : math.max(88.0, (constraints.maxWidth - 40) / 6);

          final kpiCards = <Widget>[
            _DocumentKpiCard(
              width: kpiWidth,
              label: "Demandes",
              value: '${stats.total}',
              icon: Icons.folder_copy_rounded,
              color: const Color(0xFF2563EB),
            ),
            _DocumentKpiCard(
              width: kpiWidth,
              label: "En attente",
              value: '${stats.enAttente}',
              icon: Icons.hourglass_top_rounded,
              color: const Color(0xFF3B82F6),
            ),
            _DocumentKpiCard(
              width: kpiWidth,
              label: "Validées",
              value: '${stats.validees}',
              icon: Icons.verified_rounded,
              color: const Color(0xFF10B981),
            ),
            _DocumentKpiCard(
              width: kpiWidth,
              label: "Refusées",
              value: '${stats.refusees}',
              icon: Icons.cancel_rounded,
              color: const Color(0xFFEF4444),
            ),
            _DocumentKpiCard(
              width: kpiWidth,
              label: "Expirées",
              value: '${stats.expirees}',
              icon: Icons.timer_off_rounded,
              color: const Color(0xFFF59E0B),
            ),
            _DocumentKpiCard(
              width: kpiWidth,
              label: "Revenus",
              value: '${_formatMontant(stats.revenus)} \$',
              icon: Icons.payments_rounded,
              color: const Color(0xFF7C3AED),
            ),
          ];

          final Widget charts;
          if (compact || narrow) {
            charts = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: compact ? 170 : 190, child: statusCard),
                const SizedBox(height: 10),
                SizedBox(height: compact ? 160 : 180, child: lineCard),
                const SizedBox(height: 10),
                SizedBox(height: compact ? 185 : 200, child: typesCard),
              ],
            );
          } else {
            charts = SizedBox(
              height: 205,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: 11, child: statusCard),
                  const SizedBox(width: 10),
                  Expanded(flex: 13, child: lineCard),
                  const SizedBox(width: 10),
                  Expanded(flex: 10, child: typesCard),
                ],
              ),
            );
          }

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
                      Icons.insert_chart_rounded,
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
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: kpiCards,
              ),
              const SizedBox(height: 12),
              charts,
              if (details != null) ...[
                const SizedBox(height: 12),
                details,
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildDetails(
    DocumentStatsSnapshot stats,
    List<MapEntry<String, int>> types,
    List<MapEntry<String, int>> provinces,
  ) {
    final typeCard = _DocumentDetailsCard(
      title: "Répartition par type de document",
      accent: const Color(0xFF2563EB),
      child: types.isEmpty
          ? const _DocumentEmptyLine(text: "Aucune demande.")
          : _DocumentTypeDetails(types: types, valides: stats.parTypeValide),
    );
    final provinceCard = _DocumentDetailsCard(
      title: "Demandes par province éducationnelle",
      accent: const Color(0xFF10B981),
      child: provinces.isEmpty
          ? const _DocumentEmptyLine(text: "Aucune demande.")
          : _DocumentBarList(
              entries: provinces,
              maxItems: 10,
              scrollable: false,
            ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 900) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              typeCard,
              const SizedBox(height: 12),
              provinceCard,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: typeCard),
            const SizedBox(width: 12),
            Expanded(child: provinceCard),
          ],
        );
      },
    );
  }
}

class _StatusDonutContent extends StatelessWidget {
  const _StatusDonutContent({required this.slices, required this.total});

  final List<DocumentChartSlice> slices;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _DocumentDonutChart(slices: slices, total: total),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: slices.map((slice) {
              final pct = total == 0 ? 0 : (slice.value * 100 / total).round();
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
                      '$pct%',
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
    );
  }
}

class _DocumentKpiCard extends StatelessWidget {
  const _DocumentKpiCard({
    required this.width,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final double width;
  final String label;
  final String value;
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
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      style: const TextStyle(
                        fontSize: 16,
                        height: 1.05,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF0F172A),
                      ),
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

class _DocumentChartCard extends StatelessWidget {
  const _DocumentChartCard({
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
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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

class _DocumentDetailsCard extends StatelessWidget {
  const _DocumentDetailsCard({
    required this.title,
    required this.accent,
    required this.child,
  });

  final String title;
  final Color accent;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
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
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 3,
                height: 14,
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
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF334155),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _DocumentEmptyChart extends StatelessWidget {
  const _DocumentEmptyChart({required this.icon, required this.text});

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

class _DocumentEmptyLine extends StatelessWidget {
  const _DocumentEmptyLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
    );
  }
}

class _DocumentDonutChart extends StatelessWidget {
  const _DocumentDonutChart({required this.slices, required this.total});

  final List<DocumentChartSlice> slices;
  final int total;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 102,
      height: 102,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 550),
        curve: Curves.easeOutCubic,
        builder: (context, progress, _) {
          return Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: const Size(102, 102),
                painter: _DocumentDonutPainter(slices, total, progress),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$total',
                    style: const TextStyle(
                      fontSize: 19,
                      height: 1,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    "Demandes",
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

class _DocumentDonutPainter extends CustomPainter {
  _DocumentDonutPainter(this.slices, this.total, this.progress);

  final List<DocumentChartSlice> slices;
  final int total;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    const strokeWidth = 15.0;
    final radius = math.min(size.width, size.height) / 2 - strokeWidth / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..color = const Color(0xFFE8EEF7),
    );
    if (total <= 0) return;

    var start = -math.pi / 2;
    for (final slice in slices) {
      final sweep = (slice.value / total) * math.pi * 2 * progress;
      if (sweep > 0) {
        canvas.drawArc(
          rect,
          start,
          sweep,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = strokeWidth
            ..strokeCap = StrokeCap.round
            ..color = slice.color,
        );
      }
      start += (slice.value / total) * math.pi * 2 * progress;
    }
  }

  @override
  bool shouldRepaint(covariant _DocumentDonutPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.total != total ||
        oldDelegate.slices != slices;
  }
}

class _DocumentAreaLinePainter extends CustomPainter {
  _DocumentAreaLinePainter(this.jours, this.valeurs);

  final List<DateTime> jours;
  final List<int> valeurs;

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

    final maxValue = math.max(
      1,
      valeurs.fold<int>(0, math.max),
    );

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
      final y = chart.bottom - chart.height * valeurs[i] / maxValue;
      points.add(Offset(x, y));
    }

    final linePath = _smoothPath(points);
    final areaPath = Path.from(linePath)
      ..lineTo(points.last.dx, chart.bottom)
      ..lineTo(points.first.dx, chart.bottom)
      ..close();
    canvas.drawPath(
      areaPath,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x552563EB), Color(0x052563EB)],
        ).createShader(chart),
    );
    canvas.drawPath(
      linePath,
      Paint()
        ..color = const Color(0xFF2563EB)
        ..strokeWidth = 2.4
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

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
  bool shouldRepaint(covariant _DocumentAreaLinePainter oldDelegate) => true;
}

class _DocumentBarList extends StatelessWidget {
  const _DocumentBarList({
    required this.entries,
    required this.scrollable,
    this.maxItems,
  });

  final List<MapEntry<String, int>> entries;
  final bool scrollable;
  final int? maxItems;

  static const List<Color> _palette = [
    Color(0xFF2563EB),
    Color(0xFF10B981),
    Color(0xFFF59E0B),
    Color(0xFF8B5CF6),
    Color(0xFFEF4444),
    Color(0xFF0EA5E9),
  ];

  Widget _item(BuildContext context, int index) {
    final entry = entries[index];
    final color = _palette[index % _palette.length];
    final maxValue = entries.isEmpty ? 1 : entries.first.value;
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
  }

  @override
  Widget build(BuildContext context) {
    final count = maxItems == null
        ? entries.length
        : math.min(entries.length, maxItems!);
    if (scrollable) {
      return ListView.separated(
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: count,
        separatorBuilder: (_, __) => const SizedBox(height: 6),
        itemBuilder: (context, index) => _item(context, index),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < count; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _item(context, i),
        ],
      ],
    );
  }
}

class _DocumentTypeDetails extends StatelessWidget {
  const _DocumentTypeDetails({required this.types, required this.valides});

  final List<MapEntry<String, int>> types;
  final Map<String, int> valides;

  static const List<Color> _palette = [
    Color(0xFF2563EB),
    Color(0xFF10B981),
    Color(0xFFF59E0B),
    Color(0xFF8B5CF6),
    Color(0xFFEF4444),
    Color(0xFF0EA5E9),
  ];

  @override
  Widget build(BuildContext context) {
    final total = types.fold<int>(0, (sum, entry) => sum + entry.value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < math.min(types.length, 10); i++) ...[
          Builder(
            builder: (context) {
              final entry = types[i];
              final valide = valides[entry.key] ?? 0;
              final pct = total == 0 ? 0.0 : entry.value / total;
              final color = _palette[i % _palette.length];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          entry.key,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF334155),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${entry.value}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: color,
                        ),
                      ),
                      if (valide > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withAlpha(20),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            "validées : $valide",
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF059669),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: pct.clamp(0, 1),
                      minHeight: 6,
                      backgroundColor: const Color(0xFFE8EEF7),
                      valueColor: AlwaysStoppedAnimation<Color>(color),
                    ),
                  ),
                ],
              );
            },
          ),
          if (i < math.min(types.length, 10) - 1) const SizedBox(height: 10),
        ],
      ],
    );
  }
}
