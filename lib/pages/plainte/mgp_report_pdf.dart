import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'details.dart'
    show mgpStatusLabel, mgpThematiqueLabel, plainteFullName;
import 'mgp_stats.dart';

String _two(int value) => value.toString().padLeft(2, '0');

String _dateFr(DateTime? date) {
  if (date == null) return '';
  return '${_two(date.day)}/${_two(date.month)}/${date.year} '
      '${_two(date.hour)}:${_two(date.minute)}';
}

String _roleLabel(int role) {
  switch (role) {
    case 0:
      return 'Administrateur';
    case 2:
      return 'Agent MGP';
    case 3:
      return 'Superviseur MGP';
    case 99:
      return 'Système';
    default:
      return 'Agent';
  }
}

Future<Uint8List> buildMgpMonthlyReportPdf({
  required int year,
  required int month,
  required List<Map<String, dynamic>> actions,
  required List<Map<String, dynamic>> plaintes,
  required String generePar,
  String filtres = 'Aucun filtre (toutes les plaintes)',
}) async {
  final debut = DateTime(year, month, 1);
  final fin = DateTime(year, month + 1, 1);
  final periode = '${mgpMoisNoms[month - 1]} $year';

  final actionsMois = actions.where((action) {
    final date = mgpParseDate(action['date']);
    return date != null && !date.isBefore(debut) && date.isBefore(fin);
  }).toList()
    ..sort((a, b) {
      final da = mgpParseDate(a['date']);
      final db = mgpParseDate(b['date']);
      return (da ?? debut).compareTo(db ?? debut);
    });

  final plaintesMois = plaintes.where((plainte) {
    final date = mgpParseDate(plainte['date']);
    return date != null && !date.isBefore(debut) && date.isBefore(fin);
  }).toList()
    ..sort((a, b) {
      final da = mgpParseDate(a['date']);
      final db = mgpParseDate(b['date']);
      return (db ?? debut).compareTo(da ?? debut);
    });

  final stats = MgpStatsSnapshot.from(actionsMois);
  final slices = stats.parAction.entries
      .map((entry) => MgpChartSlice(
            mgpActionLabel(entry.key),
            entry.value,
            mgpActionColor(entry.key),
          ))
      .toList()
    ..sort((a, b) => b.value.compareTo(a.value));

  final travail = actionsMois
      .where((action) => '${action['action'] ?? ''}' != 'creation')
      .toList();

  final plaintesParReference = <String, Map<String, dynamic>>{};
  for (final plainte in plaintes) {
    final ref = '${plainte['reference'] ?? ''}'.trim();
    if (ref.isNotEmpty) plaintesParReference[ref] = plainte;
  }

  // Synthese par statut
  final Map<int, int> parStatut = {0: 0, 1: 0, 2: 0, 3: 0};
  final Map<String, int> parThematique = {};
  for (final plainte in plaintesMois) {
    final statut = plainte['id_statut'] is int
        ? plainte['id_statut'] as int
        : int.tryParse('${plainte['id_statut'] ?? 0}') ?? 0;
    parStatut[statut] = (parStatut[statut] ?? 0) + 1;
    final theme = mgpThematiqueLabel(plainte['id_tiquet']);
    parThematique[theme] = (parThematique[theme] ?? 0) + 1;
  }
  final themesTries = parThematique.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));

  // Synthese par agent
  final Map<String, Map<String, dynamic>> agents = {};
  for (final action in travail) {
    final isSystem = '${action['roleAuteur'] ?? ''}' == '99';
    final auteur = '${action['auteur'] ?? ''}'.trim().isEmpty
        ? (isSystem ? 'Système' : 'Inconnu')
        : '${action['auteur'] ?? ''}'.trim();
    final matricule = '${action['auteurMatricule'] ?? ''}'.trim();
    final cle = '$auteur|$matricule';
    final entry = agents.putIfAbsent(
      cle,
      () => {
        'auteur': auteur,
        'matricule': matricule,
        'profil': _roleLabel(
          int.tryParse('${action['roleAuteur'] ?? ''}') ?? 1,
        ),
        'total': 0,
        'envoyer_admin': 0,
        'traitement': 0,
        'classement': 0,
        'transmission_vbg': 0,
        'derniere': '',
      },
    );
    entry['total'] = (entry['total'] as int) + 1;
    final code = '${action['action'] ?? ''}';
    if (entry.containsKey(code)) {
      entry[code] = (entry[code] as int) + 1;
    }
    entry['derniere'] = mgpFormatDateTime(action['date']);
  }
  final agentsTries = agents.values.toList()
    ..sort((a, b) => (b['total'] as int).compareTo(a['total'] as int));

  // Logo du ministere
  pw.ImageProvider? logoImage;
  try {
    final data = await rootBundle.load('assets/logo_min_edu_nc.png');
    logoImage = pw.MemoryImage(data.buffer.asUint8List());
  } catch (_) {
    logoImage = null;
  }

  final doc = pw.Document(
    title: "Rapport mensuel MGP - $periode",
    author: generePar,
  );
  final maintenant = DateTime.now();

  final bleu = PdfColor.fromHex('0D47A1');
  final bleuClair = PdfColor.fromHex('E3F2FD');
  final gris = PdfColor.fromHex('607D8B');
  final clair = PdfColor.fromHex('F4F7FB');
  final bordure = PdfColor.fromHex('D7E0EC');

  pw.Widget sectionTitle(String titre, {String? sousTitre}) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 14, bottom: 6),
      padding: const pw.EdgeInsets.only(left: 8),
      decoration: pw.BoxDecoration(
        border: pw.Border(
          left: pw.BorderSide(color: bleu, width: 3),
        ),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            titre,
            style: pw.TextStyle(
              fontSize: 12.5,
              fontWeight: pw.FontWeight.bold,
              color: bleu,
            ),
          ),
          if (sousTitre != null)
            pw.Text(
              sousTitre,
              style: pw.TextStyle(fontSize: 8, color: gris),
            ),
        ],
      ),
    );
  }

  pw.Widget kpiCard(String label, int valeur, PdfColor couleur, String icone) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      decoration: pw.BoxDecoration(
        color: clair,
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border.all(color: bordure, width: 0.6),
      ),
      child: pw.Row(
        children: [
          pw.Container(
            width: 24,
            height: 24,
            alignment: pw.Alignment.center,
            decoration: pw.BoxDecoration(
              color: couleur,
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Text(
              icone,
              style: pw.TextStyle(
                color: PdfColors.white,
                fontSize: 8,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
          pw.SizedBox(width: 7),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                '$valeur',
                style: pw.TextStyle(
                  fontSize: 15,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColor.fromHex('0F172A'),
                ),
              ),
              pw.Text(
                label,
                style: pw.TextStyle(fontSize: 7.5, color: gris),
              ),
            ],
          ),
        ],
      ),
    );
  }

  pw.Widget kpiRow(List<pw.Widget> cards) {
    return pw.Row(
      children: [
        for (var i = 0; i < cards.length; i++) ...[
          if (i > 0) pw.SizedBox(width: 6),
          pw.Expanded(child: cards[i]),
        ],
      ],
    );
  }

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(24, 24, 24, 24),
      header: (context) {
        if (context.pageNumber == 1) return pw.SizedBox();
        return pw.Container(
          margin: const pw.EdgeInsets.only(bottom: 8),
          padding: const pw.EdgeInsets.only(bottom: 5),
          decoration: pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: bordure, width: 0.8),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                "MGP – Rapport mensuel d'activité – $periode",
                style: pw.TextStyle(
                  fontSize: 9,
                  fontWeight: pw.FontWeight.bold,
                  color: bleu,
                ),
              ),
              pw.Text(
                "République Démocratique du Congo",
                style: pw.TextStyle(fontSize: 8, color: gris),
              ),
            ],
          ),
        );
      },
      footer: (context) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 8),
        padding: const pw.EdgeInsets.only(top: 5),
        decoration: pw.BoxDecoration(
          border: pw.Border(
            top: pw.BorderSide(color: bordure, width: 0.8),
          ),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              "Généré par $generePar le ${_dateFr(maintenant)}",
              style: pw.TextStyle(fontSize: 7.5, color: gris),
            ),
            pw.Text(
              "Page ${context.pageNumber}/${context.pagesCount}",
              style: pw.TextStyle(fontSize: 7.5, color: gris),
            ),
          ],
        ),
      ),
      build: (context) => [
        // En-tete officiel
        if (logoImage != null)
          pw.Center(
            child: pw.Image(logoImage, height: 44),
          ),
        pw.SizedBox(height: 4),
        pw.Center(
          child: pw.Column(
            children: [
              pw.Text(
                "RÉPUBLIQUE DÉMOCRATIQUE DU CONGO",
                style: pw.TextStyle(
                  fontSize: 9,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColor.fromHex('1F2937'),
                ),
              ),
              pw.SizedBox(height: 1),
              pw.Text(
                "MINISTÈRE DE L'ÉDUCATION NATIONALE ET NOUVELLE CITOYENNETÉ",
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  fontSize: 8.5,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColor.fromHex('1F2937'),
                ),
              ),
              pw.SizedBox(height: 1),
              pw.Text(
                "MÉCANISME DE GESTION DES PLAINTES (MGP)",
                style: pw.TextStyle(
                  fontSize: 10,
                  fontWeight: pw.FontWeight.bold,
                  color: bleu,
                ),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 10),
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.symmetric(vertical: 9, horizontal: 12),
          decoration: pw.BoxDecoration(
            color: bleu,
            borderRadius: pw.BorderRadius.circular(8),
          ),
          child: pw.Column(
            children: [
              pw.Text(
                "RAPPORT MENSUEL D'ACTIVITÉ MGP",
                style: pw.TextStyle(
                  fontSize: 15,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.white,
                ),
              ),
              pw.SizedBox(height: 3),
              pw.Text(
                "Période : $periode",
                style: const pw.TextStyle(
                  fontSize: 10,
                  color: PdfColors.white,
                ),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 8),
        pw.Container(
          padding: const pw.EdgeInsets.all(8),
          decoration: pw.BoxDecoration(
            color: clair,
            borderRadius: pw.BorderRadius.circular(6),
            border: pw.Border.all(color: bordure, width: 0.6),
          ),
          child: pw.Row(
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      "Établi par",
                      style: pw.TextStyle(fontSize: 7.5, color: gris),
                    ),
                    pw.Text(
                      generePar,
                      style: pw.TextStyle(
                        fontSize: 9.5,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      "Date et heure de génération",
                      style: pw.TextStyle(fontSize: 7.5, color: gris),
                    ),
                    pw.Text(
                      _dateFr(maintenant),
                      style: pw.TextStyle(
                        fontSize: 9.5,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      "Plaintes reçues / actions",
                      style: pw.TextStyle(fontSize: 7.5, color: gris),
                    ),
                    pw.Text(
                      "${plaintesMois.length} plainte(s) • ${stats.totalActions} action(s)",
                      style: pw.TextStyle(
                        fontSize: 9.5,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 6),
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 8),
          decoration: pw.BoxDecoration(
            color: PdfColor.fromHex('FFF8E1'),
            borderRadius: pw.BorderRadius.circular(6),
            border: pw.Border.all(color: PdfColor.fromHex('FDE68A'), width: 0.6),
          ),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                "Filtres appliqués : ",
                style: pw.TextStyle(
                  fontSize: 8.2,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColor.fromHex('92400E'),
                ),
              ),
              pw.Expanded(
                child: pw.Text(
                  filtres,
                  style: pw.TextStyle(
                    fontSize: 8.2,
                    color: PdfColor.fromHex('78350F'),
                  ),
                ),
              ),
            ],
          ),
        ),

        sectionTitle(
          "Synthèse générale",
          sousTitre:
              "Indicateurs clés du mois de $periode (${plaintesMois.length} plainte(s) reçue(s))",
        ),
        kpiRow([
          kpiCard('Plaintes reçues', plaintesMois.length, PdfColor.fromHex('1565C0'), 'P'),
          kpiCard('Actions', stats.totalActions, PdfColor.fromHex('37474F'), 'A'),
          kpiCard('Transmises', stats.envoyees, PdfColor.fromHex('EF6C00'), 'T'),
        ]),
        pw.SizedBox(height: 5),
        kpiRow([
          kpiCard('Traitées', stats.traitees, PdfColor.fromHex('2E7D32'), '✓'),
          kpiCard('Classées', stats.classees, PdfColor.fromHex('6A1B9A'), 'C'),
          kpiCard('VBG directs', stats.vbg, PdfColor.fromHex('C62828'), 'V'),
        ]),

        sectionTitle(
          "Graphiques d'activité",
          sousTitre: "Répartition des actions et évolution journalière",
        ),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Container(
                padding: const pw.EdgeInsets.all(8),
                decoration: pw.BoxDecoration(
                  color: clair,
                  borderRadius: pw.BorderRadius.circular(6),
                  border: pw.Border.all(color: bordure, width: 0.6),
                ),
                child: pw.Row(
                  children: [
                    pw.SizedBox(
                      width: 110,
                      height: 110,
                      child: pw.Stack(
                        alignment: pw.Alignment.center,
                        children: [
                          pw.CustomPaint(
                            size: const PdfPoint(110, 110),
                            painter: (canvas, size) {
                              const cx = 55.0;
                              const cy = 55.0;
                              const r = 49.0;
                              const inner = 30.0;
                              final total = slices.fold<int>(
                                  0, (sum, slice) => sum + slice.value);
                              if (total <= 0) {
                                canvas
                                  ..drawEllipse(cx, cy, r, r)
                                  ..setFillColor(PdfColor.fromHex('E2E8F0'))
                                  ..fillPath();
                              } else {
                                var angle = math.pi / 2;
                                for (final slice in slices) {
                                  final sweep =
                                      (slice.value / total) * math.pi * 2;
                                  final steps = math.max(
                                      2, (sweep.abs() / (math.pi / 30)).ceil());
                                  canvas.moveTo(cx, cy);
                                  for (var i = 0; i <= steps; i++) {
                                    final a = angle - sweep * i / steps;
                                    canvas.lineTo(
                                      cx + r * math.cos(a),
                                      cy + r * math.sin(a),
                                    );
                                  }
                                  canvas
                                    ..closePath()
                                    ..setFillColor(
                                        PdfColor.fromInt(slice.color.value))
                                    ..fillPath()
                                    ..setStrokeColor(PdfColors.white)
                                    ..setLineWidth(1)
                                    ..strokePath();
                                  angle -= sweep;
                                }
                                canvas
                                  ..drawEllipse(cx, cy, inner, inner)
                                  ..setFillColor(PdfColors.white)
                                  ..fillPath();
                              }
                            },
                          ),
                          pw.Column(
                            mainAxisSize: pw.MainAxisSize.min,
                            children: [
                              pw.Text(
                                '${stats.totalActions}',
                                style: pw.TextStyle(
                                  fontSize: 16,
                                  fontWeight: pw.FontWeight.bold,
                                  color: PdfColor.fromHex('0F172A'),
                                ),
                              ),
                              pw.Text(
                                'Actions',
                                style: pw.TextStyle(fontSize: 7, color: gris),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    pw.SizedBox(width: 10),
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: slices.isEmpty
                            ? [
                                pw.Text(
                                  "Aucune action sur la période.",
                                  style: pw.TextStyle(
                                      fontSize: 8.5, color: gris),
                                )
                              ]
                            : slices.map((slice) {
                                final pct = stats.totalActions == 0
                                    ? 0
                                    : (slice.value * 100 / stats.totalActions)
                                        .round();
                                return pw.Padding(
                                  padding:
                                      const pw.EdgeInsets.only(bottom: 3.5),
                                  child: pw.Row(
                                    children: [
                                      pw.Container(
                                        width: 8,
                                        height: 8,
                                        decoration: pw.BoxDecoration(
                                          color: PdfColor.fromInt(
                                              slice.color.value),
                                          borderRadius:
                                              pw.BorderRadius.circular(2),
                                        ),
                                      ),
                                      pw.SizedBox(width: 5),
                                      pw.Expanded(
                                        child: pw.Text(
                                          slice.label,
                                          style: const pw.TextStyle(
                                              fontSize: 7.8),
                                        ),
                                      ),
                                      pw.Text(
                                        '${slice.value} ($pct%)',
                                        style: pw.TextStyle(
                                          fontSize: 7.8,
                                          fontWeight: pw.FontWeight.bold,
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
              ),
            ),
            pw.SizedBox(width: 8),
            pw.Expanded(
              child: pw.Container(
                padding: const pw.EdgeInsets.all(8),
                decoration: pw.BoxDecoration(
                  color: clair,
                  borderRadius: pw.BorderRadius.circular(6),
                  border: pw.Border.all(color: bordure, width: 0.6),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text(
                          "Activité par jour",
                          style: pw.TextStyle(
                            fontSize: 8.5,
                            fontWeight: pw.FontWeight.bold,
                            color: gris,
                          ),
                        ),
                        if (stats.jours.isNotEmpty)
                          pw.Text(
                            "${stats.jours.length} jour(s)",
                            style: pw.TextStyle(fontSize: 7.5, color: gris),
                          ),
                      ],
                    ),
                    pw.SizedBox(height: 4),
                    pw.SizedBox(
                      width: 250,
                      height: 86,
                      child: pw.CustomPaint(
                        size: const PdfPoint(250, 86),
                        painter: (canvas, size) {
                          const left = 6.0;
                          const right = 6.0;
                          const bottom = 6.0;
                          const top = 6.0;
                          final chartW = size.x - left - right;
                          final chartH = size.y - top - bottom;
                          final grid = PdfColor.fromHex('E2E8F0');
                          for (var i = 0; i <= 3; i++) {
                            final y = bottom + chartH * i / 3;
                            canvas
                              ..setStrokeColor(grid)
                              ..setLineWidth(0.5)
                              ..drawLine(left, y, left + chartW, y)
                              ..strokePath();
                          }
                          final jours = stats.jours;
                          if (jours.isEmpty) return;
                          final values = jours
                              .map((d) =>
                                  stats.parJour[
                                      '${d.year}-${d.month}-${d.day}'] ??
                                  0)
                              .toList();
                          final maxValue =
                              math.max(1, values.fold<int>(0, math.max));
                          final points = <List<double>>[];
                          for (var i = 0; i < jours.length; i++) {
                            final x = jours.length == 1
                                ? left + chartW / 2
                                : left + chartW * i / (jours.length - 1);
                            final y = bottom + chartH * values[i] / maxValue;
                            points.add([x, y]);
                          }
                          // Aire sous la courbe
                          canvas
                            ..moveTo(points.first[0], bottom)
                            ..lineTo(points.first[0], points.first[1]);
                          for (final p in points.skip(1)) {
                            canvas.lineTo(p[0], p[1]);
                          }
                          canvas
                            ..lineTo(points.last[0], bottom)
                            ..closePath()
                            ..setFillColor(PdfColor.fromHex('DBEAFE'))
                            ..fillPath();
                          // Courbe
                          canvas
                            ..setStrokeColor(PdfColor.fromHex('2563EB'))
                            ..setLineWidth(1.6)
                            ..moveTo(points.first[0], points.first[1]);
                          for (final p in points.skip(1)) {
                            canvas.lineTo(p[0], p[1]);
                          }
                          canvas.strokePath();
                          canvas.setFillColor(PdfColor.fromHex('2563EB'));
                          for (final p in points) {
                            canvas
                              ..drawEllipse(p[0], p[1], 1.8, 1.8)
                              ..fillPath();
                          }
                        },
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    if (stats.jours.isNotEmpty)
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text(
                            '${_two(stats.jours.first.day)}/${_two(stats.jours.first.month)}',
                            style: const pw.TextStyle(fontSize: 7),
                          ),
                          pw.Text(
                            '${_two(stats.jours[stats.jours.length ~/ 2].day)}/${_two(stats.jours[stats.jours.length ~/ 2].month)}',
                            style: const pw.TextStyle(fontSize: 7),
                          ),
                          pw.Text(
                            '${_two(stats.jours.last.day)}/${_two(stats.jours.last.month)}',
                            style: const pw.TextStyle(fontSize: 7),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),

        sectionTitle(
          "Synthèse des plaintes",
          sousTitre: "Répartition par statut et par thématique",
        ),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Table(
                border: pw.TableBorder.all(color: bordure, width: 0.5),
                columnWidths: {
                  0: const pw.FlexColumnWidth(3),
                  1: const pw.FlexColumnWidth(1),
                  2: const pw.FlexColumnWidth(1),
                },
                children: [
                  pw.TableRow(
                    decoration: pw.BoxDecoration(color: bleuClair),
                    children: [
                      _cell("Statut", bold: true),
                      _cell("Nombre", bold: true),
                      _cell("Part", bold: true),
                    ],
                  ),
                  for (final statut in [0, 1, 2, 3])
                    pw.TableRow(
                      children: [
                        _cell(mgpStatusLabel(statut)),
                        _cell('${parStatut[statut] ?? 0}'),
                        _cell(plaintesMois.isEmpty
                            ? '0%'
                            : '${(((parStatut[statut] ?? 0) * 100) / plaintesMois.length).round()}%'),
                      ],
                    ),
                ],
              ),
            ),
            pw.SizedBox(width: 10),
            pw.Expanded(
              child: themesTries.isEmpty
                  ? pw.Container(
                      padding: const pw.EdgeInsets.all(8),
                      decoration: pw.BoxDecoration(
                        color: clair,
                        borderRadius: pw.BorderRadius.circular(6),
                        border: pw.Border.all(color: bordure, width: 0.6),
                      ),
                      child: pw.Text(
                        "Aucune plainte reçue sur la période.",
                        style: pw.TextStyle(fontSize: 8.5, color: gris),
                      ),
                    )
                  : pw.Table(
                      border: pw.TableBorder.all(color: bordure, width: 0.5),
                      columnWidths: {
                        0: const pw.FlexColumnWidth(4),
                        1: const pw.FlexColumnWidth(1),
                        2: const pw.FlexColumnWidth(1),
                      },
                      children: [
                        pw.TableRow(
                          decoration: pw.BoxDecoration(color: bleuClair),
                          children: [
                            _cell("Thématique", bold: true),
                            _cell("Nombre", bold: true),
                            _cell("Part", bold: true),
                          ],
                        ),
                        ...themesTries.map((entry) => pw.TableRow(
                              children: [
                                _cell(entry.key),
                                _cell('${entry.value}'),
                                _cell(plaintesMois.isEmpty
                                    ? '0%'
                                    : '${((entry.value * 100) / plaintesMois.length).round()}%'),
                              ],
                            )),
                      ],
                    ),
            ),
          ],
        ),

        sectionTitle(
          "Travail effectué par agent / superviseur",
          sousTitre:
              "${agentsTries.length} intervenant(s) — ${travail.length} action(s) enregistrée(s)",
        ),
        if (agentsTries.isEmpty)
          pw.Text(
            "Aucune action effectuée sur la période.",
            style: pw.TextStyle(fontSize: 9, color: gris),
          )
        else
          pw.Table(
            border: pw.TableBorder.all(color: bordure, width: 0.5),
            columnWidths: {
              0: const pw.FlexColumnWidth(2.5),
              1: const pw.FlexColumnWidth(1.4),
              2: const pw.FlexColumnWidth(1.5),
              3: const pw.FlexColumnWidth(0.8),
              4: const pw.FlexColumnWidth(0.9),
              5: const pw.FlexColumnWidth(0.9),
              6: const pw.FlexColumnWidth(0.9),
              7: const pw.FlexColumnWidth(0.8),
              8: const pw.FlexColumnWidth(1.7),
            },
            children: [
              pw.TableRow(
                decoration: pw.BoxDecoration(color: bleuClair),
                children: [
                  _cell("Agent", bold: true),
                  _cell("Matricule", bold: true),
                  _cell("Profil", bold: true),
                  _cell("Total", bold: true),
                  _cell("Transmises", bold: true),
                  _cell("Traitées", bold: true),
                  _cell("Classées", bold: true),
                  _cell("VBG", bold: true),
                  _cell("Dernière action", bold: true),
                ],
              ),
              ...agentsTries.map((agent) => pw.TableRow(
                    children: [
                      _cell('${agent['auteur']}'),
                      _cell('${agent['matricule']}'),
                      _cell('${agent['profil']}'),
                      _cell('${agent['total']}'),
                      _cell('${agent['envoyer_admin']}'),
                      _cell('${agent['traitement']}'),
                      _cell('${agent['classement']}'),
                      _cell('${agent['transmission_vbg']}'),
                      _cell('${agent['derniere']}'),
                    ],
                  )),
            ],
          ),

        sectionTitle(
          "Plaintes reçues sur la période",
          sousTitre: "${plaintesMois.length} plainte(s) enregistrée(s)",
        ),
        if (plaintesMois.isEmpty)
          pw.Text(
            "Aucune plainte reçue sur la période.",
            style: pw.TextStyle(fontSize: 9, color: gris),
          )
        else
          pw.Table(
            border: pw.TableBorder.all(color: bordure, width: 0.5),
            columnWidths: {
              0: const pw.FlexColumnWidth(1.4),
              1: const pw.FlexColumnWidth(1.4),
              2: const pw.FlexColumnWidth(2.2),
              3: const pw.FlexColumnWidth(1.9),
              4: const pw.FlexColumnWidth(2.2),
              5: const pw.FlexColumnWidth(1.1),
            },
            children: [
              pw.TableRow(
                decoration: pw.BoxDecoration(color: bleuClair),
                children: [
                  _cell("Référence", bold: true),
                  _cell("Date", bold: true),
                  _cell("Plaignant", bold: true),
                  _cell("Thématique", bold: true),
                  _cell("École / Province", bold: true),
                  _cell("Statut", bold: true),
                ],
              ),
              ...plaintesMois.asMap().entries.map((entry) {
                final plainte = entry.value;
                final date = mgpParseDate(plainte['date']);
                final statut = plainte['id_statut'] is int
                    ? plainte['id_statut'] as int
                    : int.tryParse('${plainte['id_statut'] ?? 0}') ?? 0;
                final ecole = '${plainte['etablissement'] ?? ''}'.trim();
                final province = '${plainte['province'] ?? ''}'.trim();
                final lieu = [ecole, province]
                    .where((element) => element.isNotEmpty)
                    .join(' / ');
                return pw.TableRow(
                  decoration: pw.BoxDecoration(
                    color: entry.key % 2 == 0
                        ? PdfColors.white
                        : PdfColor.fromHex('F8FAFC'),
                  ),
                  children: [
                    _cell('${plainte['reference'] ?? ''}'),
                    _cell(_dateFr(date)),
                    _cell(plainteFullName(plainte)),
                    _cell(mgpThematiqueLabel(plainte['id_tiquet'])),
                    _cell(lieu),
                    _cell(mgpStatusLabel(statut)),
                  ],
                );
              }),
            ],
          ),

        sectionTitle(
          "Journal détaillé des actions",
          sousTitre:
              "Date, heure, agent, référence, statut et observation pour chaque travail effectué",
        ),
        if (travail.isEmpty)
          pw.Text(
            "Aucune action détaillée sur la période.",
            style: pw.TextStyle(fontSize: 9, color: gris),
          )
        else
          pw.Table(
            border: pw.TableBorder.all(color: bordure, width: 0.5),
            columnWidths: {
              0: const pw.FlexColumnWidth(1.35),
              1: const pw.FlexColumnWidth(1.25),
              2: const pw.FlexColumnWidth(1.55),
              3: const pw.FlexColumnWidth(1.5),
              4: const pw.FlexColumnWidth(1.65),
              5: const pw.FlexColumnWidth(1.25),
              6: const pw.FlexColumnWidth(1.85),
              7: const pw.FlexColumnWidth(2.1),
            },
            children: [
              pw.TableRow(
                decoration: pw.BoxDecoration(color: bleu),
                children: [
                  _cell("Date / heure", header: true),
                  _cell("Référence", header: true),
                  _cell("Plaignant", header: true),
                  _cell("Thématique", header: true),
                  _cell("Action", header: true),
                  _cell("Statut", header: true),
                  _cell("Agent", header: true),
                  _cell("Observation", header: true),
                ],
              ),
              ...travail.asMap().entries.map((entry) {
                final action = entry.value;
                final index = entry.key;
                final bg = index % 2 == 0
                    ? PdfColors.white
                    : PdfColor.fromHex('F8FAFC');
                final code = '${action['action'] ?? ''}';
                final date = mgpParseDate(action['date']);
                final reference = '${action['reference'] ?? ''}'.trim();
                final plainte = plaintesParReference[reference];
                final agent = '${action['auteur'] ?? ''}'.trim();
                final matricule = '${action['auteurMatricule'] ?? ''}'.trim();
                final avant = int.tryParse('${action['statutAvant'] ?? ''}');
                final apres = int.tryParse('${action['statutApres'] ?? ''}');
                final statutLabel = (avant != null && apres != null)
                    ? '${mgpStatusLabel(avant)} → ${mgpStatusLabel(apres)}'
                    : (apres == null ? '-' : mgpStatusLabel(apres));
                return pw.TableRow(
                  decoration: pw.BoxDecoration(color: bg),
                  children: [
                    _cell(_dateFr(date)),
                    _cell(reference),
                    _cell(plainte == null ? '-' : plainteFullName(plainte)),
                    _cell(mgpThematiqueLabel(action['thematique'])),
                    _cell(mgpActionLabel(code)),
                    _cell(statutLabel),
                    _cell(matricule.isEmpty ? agent : '$agent ($matricule)'),
                    _cell('${action['note'] ?? ''}'),
                  ],
                );
              }),
            ],
          ),
        pw.SizedBox(height: 18),
        pw.Container(
          padding: const pw.EdgeInsets.all(8),
          decoration: pw.BoxDecoration(
            color: clair,
            borderRadius: pw.BorderRadius.circular(6),
            border: pw.Border.all(color: bordure, width: 0.6),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    "Établi par : $generePar",
                    style: pw.TextStyle(
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    "Le ${_dateFr(maintenant)}",
                    style: pw.TextStyle(fontSize: 8.5, color: gris),
                  ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    "Signature et cachet",
                    style: pw.TextStyle(fontSize: 8.5, color: gris),
                  ),
                  pw.SizedBox(height: 18),
                  pw.Container(width: 120, height: 0.7, color: gris),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );

  return doc.save();
}

pw.Widget _cell(
  String text, {
  bool bold = false,
  bool header = false,
}) {
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
    child: pw.Text(
      text.isEmpty ? '-' : text,
      style: pw.TextStyle(
        fontSize: header ? 7.3 : 6.9,
        fontWeight: bold || header ? pw.FontWeight.bold : pw.FontWeight.normal,
        color: header ? PdfColors.white : PdfColors.black,
      ),
    ),
  );
}
