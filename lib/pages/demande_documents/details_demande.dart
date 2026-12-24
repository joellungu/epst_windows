import 'dart:math' as math;

import 'package:educ_app_admin/utils/connexion.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

String demandeText(Map data, List<String> keys, {String fallback = ''}) {
  for (final key in keys) {
    final value = data[key];
    if (value != null && value.toString().trim().isNotEmpty) {
      return value.toString().trim();
    }
  }
  return fallback;
}

int demandeInt(dynamic value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value != null) {
    return int.tryParse(value.toString()) ?? fallback;
  }
  return fallback;
}

String demandeFullName(Map data) {
  final parts = [
    demandeText(data, ['nom']),
    demandeText(data, ['postnom']),
    demandeText(data, ['prenom']),
  ].where((element) => element.isNotEmpty).toList();
  return parts.join(' ');
}

const Map<String, String> _optionsDemande = {
  '101': 'LATIN-PHILOSOPHIE',
  '102': 'MATHEMATIQUE-PHYSIQUE',
  '103': 'CHIMIE-BIOLOGIE',
  '104': 'LATIN-GREC',
  '105': 'LATIN-MATHEMATIQUE',
  '106': 'SCIENCES',
  '201': 'PEDAGOGIE GENERALE',
  '202': 'EDUCATION PHYSIQUE',
  '203': 'NORMALE',
  '204': 'PEDAGOGIE MATERNELLE',
  '301': 'COMMERCIALE ET GESTION',
  '302': 'SECRETARIAT-ADMINISTRATION',
  '401': 'SOCIALE',
  '501': 'ARTS PLASTIQUES',
  '502': 'ARTS DRAMATIQUES',
  '503': 'MUSIQUE',
  '504': 'ESTHETIQUE & COIFFURE',
  '505': 'COIFFURE',
  '601': 'COUPE-COUTURE',
  '701': "HOTESSE D'ACCUEIL",
  '702': 'HOTELLERIE & RESTAURATION',
  '704': 'TOURISME',
  '801': 'AGRICULTURE GENERALE',
  '802': 'PECHE ET NAVIGATION',
  '803': 'VETERINAIRE',
  '804': 'INDUSTRIES AGRICOLES',
  '805': 'NUTRITION',
  '806': 'FORESTERIE',
  '901': 'MECANIQUE GENERALE',
  '902': 'MECANIQUE MACHINES-OUTILS',
  '903': 'ELECTRICITE',
  '904': 'CONSTRUCTION',
  '905': 'CHIMIE INDUSTRIELLE',
  '906': 'ELECTRONIQUE',
  '907': 'IMPRIMERIE',
  '908': 'COMMUTATION',
  '909': 'RADIO-TRANSMISSION',
  '910': 'METEOROLOGIE',
  '911': 'AVIATION CIVILE',
  '914': 'PETRO-CHIMIE',
  '915': 'MECANIQUE AUTOMOBILE',
  '916': 'CONSTRUCTION METALLIQUE',
  '917': 'MENUISERIE EBENISTERIE',
  '918': 'MINE ET GEOLOGIE',
  '919': 'METALLURGIE',
  '920': 'DESSIN DE BATIMENT',
  '921': 'INSTALLATION SANITAIRE',
  '922': 'TOLERIE',
  '923': 'AJUSTAGE ET SOUDURE',
};

String demandeOptionLabel(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return '';
  if (value.contains(',')) return value.split(',').first.trim();
  return _optionsDemande[value] ?? value;
}

String demandeSectionDepuisOption(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return 'Non renseignée';
  final code = value.contains(',') ? value.split(',').last.trim() : value;
  if (code.isEmpty) return 'Non renseignée';
  switch (code[0]) {
    case '1':
      return 'Scientifique';
    case '2':
      return 'Pédagogique';
    case '3':
      return 'Technique';
    case '4':
      return 'Sociale';
    case '5':
      return 'Artistique';
    case '6':
      return 'Technique';
    case '7':
      return 'Hôtelière';
    case '8':
      return 'Agricole';
    case '9':
      return 'Technique';
    default:
      return 'Non renseignée';
  }
}

String demandeCivilite(Map data) {
  final sexe = demandeText(data, ['sexe']).toLowerCase();
  return sexe.contains('femme') ? 'Mademoiselle' : 'Monsieur';
}

String demandeDateCourte(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return '';
  DateTime? parsed = DateTime.tryParse(value);
  if (parsed == null && value.contains('/')) {
    final parts = value.split('/');
    if (parts.length >= 3) {
      final day = parts[0].padLeft(2, '0');
      final month = parts[1].padLeft(2, '0');
      final year = parts[2].substring(0, parts[2].length >= 4 ? 4 : parts[2].length);
      parsed = DateTime.tryParse('$year-$month-$day');
    }
  }
  if (parsed == null) return value;
  final day = parsed.day.toString().padLeft(2, '0');
  final month = parsed.month.toString().padLeft(2, '0');
  return '$day/$month/${parsed.year}';
}

String demandeDateLongue(String raw) {
  final courte = demandeDateCourte(raw);
  final parts = courte.split('/');
  if (parts.length != 3) return courte;
  final day = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  final year = parts[2];
  const mois = [
    'janvier',
    'février',
    'mars',
    'avril',
    'mai',
    'juin',
    'juillet',
    'août',
    'septembre',
    'octobre',
    'novembre',
    'décembre',
  ];
  if (day == null || month == null || month < 1 || month > 12) return courte;
  return '$day ${mois[month - 1]} $year';
}

String demandeStatusLabel(int status) {
  switch (status) {
    case 1:
      return "Validée";
    case 2:
      return "Refusée";
    case 3:
      return "Expirée";
    default:
      return "En attente";
  }
}

Color demandeStatusColor(int status) {
  switch (status) {
    case 1:
      return Colors.green.shade700;
    case 2:
      return Colors.red.shade700;
    case 3:
      return Colors.orange.shade800;
    default:
      return Colors.blueGrey.shade600;
  }
}

IconData demandeStatusIcon(int status) {
  switch (status) {
    case 1:
      return Icons.verified_outlined;
    case 2:
      return Icons.cancel_outlined;
    case 3:
      return Icons.timer_off_outlined;
    default:
      return Icons.hourglass_top_outlined;
  }
}

class _ChampFond {
  const _ChampFond({
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    required this.text,
    required this.fontSize,
    this.bold = true,
    this.align = 0,
  });

  final double x;
  final double y;
  final double w;
  final double h;
  final String text;
  final double fontSize;
  final bool bold;
  final int align; // 0 gauche, 1 centre, 2 droite
}

String _sessionDepuisAnneeDoc(String annee) {
  final valeur = annee.trim();
  if (valeur.contains('-')) {
    final parties = valeur.split('-');
    if (parties.length > 1 && parties.last.trim().isNotEmpty) {
      return parties.last.trim();
    }
  }
  if (RegExp(r'^\d{4}$').hasMatch(valeur)) return valeur;
  return '${DateTime.now().year}';
}

bool _estCertificatEtudePrimaire(String typeLower) {
  final type = typeLower.replaceAll('’', "'");
  return type.contains("certificat d'étude primaire") ||
      type.contains("certificat d'etude primaire") ||
      type.contains("certificat de fin d'études primaires") ||
      type.contains("certificat de fin d'etudes primaires") ||
      type.contains('cepe') ||
      type.contains('enafep');
}

List<String>? _partsDateDocument(String raw) {
  final courte = demandeDateCourte(raw);
  final parts = courte.split('/');
  if (parts.length == 3 &&
      parts[0].length == 2 &&
      parts[1].length == 2 &&
      parts[2].length == 4) {
    return parts;
  }
  return null;
}

List<String> _partsDateAujourdHui() {
  final now = DateTime.now();
  return [
    now.day.toString().padLeft(2, '0'),
    now.month.toString().padLeft(2, '0'),
    '${now.year}',
  ];
}

String _codeSexeDocument(Map<String, dynamic> document) {
  final sexe = demandeText(document, ['sexe']).toLowerCase();
  if (sexe.isEmpty) return '';
  if (sexe.contains('femme') ||
      sexe.contains('féminin') ||
      sexe.contains('feminin') ||
      sexe == 'f') {
    return 'F';
  }
  if (sexe.contains('homme') || sexe.contains('masculin') || sexe == 'm') {
    return 'M';
  }
  return '';
}

String _chiffresSessionDepuisAnnee(String annee) {
  var session = _sessionDepuisAnneeDoc(annee).replaceAll(RegExp(r'[^0-9]'), '');
  if (session.length >= 4) return session.substring(session.length - 4);
  return session.padLeft(4, '0');
}

int? _entierDepuisPourcentage(String raw) {
  final valeur = raw.replaceAll('%', '').replaceAll(',', '.').trim();
  final match = RegExp(r'-?\d+(?:\.\d+)?').firstMatch(valeur);
  if (match == null) return null;
  final nombre = double.tryParse(match.group(0)!);
  if (nombre == null) return null;
  return nombre.round();
}

int? _pourcentageEntierDocument(Map<String, dynamic> document) {
  dynamic raw = document['resultatPourcentage'];
  if (raw == null || raw.toString().trim().isEmpty) {
    final champs = document['resultatChamps'];
    if (champs is Map) {
      for (final entry in champs.entries) {
        final key = entry.key.toString().toLowerCase();
        if (key.contains('pourcentage') || key.trim() == 'total') {
          raw = entry.value;
          break;
        }
      }
    }
  }
  return _entierDepuisPourcentage(raw?.toString() ?? '');
}

String _nombreEnLettres(int nombre) {
  if (nombre < 0 || nombre > 100) return '';
  const unites = [
    'zero',
    'un',
    'deux',
    'trois',
    'quatre',
    'cinq',
    'six',
    'sept',
    'huit',
    'neuf',
    'dix',
    'onze',
    'douze',
    'treize',
    'quatorze',
    'quinze',
    'seize',
    'dix-sept',
    'dix-huit',
    'dix-neuf',
  ];
  const dizaines = [
    '',
    '',
    'vingt',
    'trente',
    'quarante',
    'cinquante',
    'soixante',
    '',
    'quatre-vingt',
    '',
  ];
  if (nombre <= 19) return unites[nombre].toUpperCase();
  if (nombre == 100) return 'CENT';
  if (nombre < 70) {
    final dizaine = nombre ~/ 10;
    final unite = nombre % 10;
    if (unite == 0) return dizaines[dizaine].toUpperCase();
    if (unite == 1) return '${dizaines[dizaine]} et un'.toUpperCase();
    return '${dizaines[dizaine]}-${unites[unite]}'.toUpperCase();
  }
  if (nombre < 80) {
    final reste = nombre - 60;
    if (reste == 11) return 'SOIXANTE ET ONZE';
    return 'soixante-${unites[reste]}'.toUpperCase();
  }
  if (nombre == 80) return 'QUATRE-VINGTS';
  return 'quatre-vingt-${unites[nombre - 80]}'.toUpperCase();
}

void _ajouterCasesFond(
  List<_ChampFond> champs,
  double y,
  double h,
  double fontSize,
  List<double> xs,
  List<double> ws,
  String valeur,
) {
  for (var i = 0; i < valeur.length && i < xs.length; i++) {
    champs.add(
      _ChampFond(
        x: xs[i],
        y: y,
        w: ws[i],
        h: h,
        text: valeur[i],
        fontSize: fontSize,
        align: 1,
      ),
    );
  }
}

List<_ChampFond> _champsCertificatEtudePrimaire(Map<String, dynamic> document) {
  final champs = <_ChampFond>[];
  final nom = demandeFullName(document).toUpperCase();
  final lieu = demandeText(
    document,
    ['lieuNaissance'],
    fallback: 'Non renseigné',
  ).toUpperCase();
  final provinceEdu = demandeText(
    document,
    ['provinceEducationnel'],
    fallback: demandeText(
      document,
      ['provinceEcole'],
      fallback: 'Non renseignée',
    ),
  ).toUpperCase();

  champs.add(
    _ChampFond(
      x: 441.6,
      y: 111.9,
      w: 258.8,
      h: 21.3,
      text: provinceEdu,
      fontSize: 12.8,
    ),
  );
  champs.add(
    _ChampFond(
      x: 213.9,
      y: 395.1,
      w: 525.6,
      h: 21.3,
      text: nom,
      fontSize: 13.5,
    ),
  );

  final sexe = _codeSexeDocument(document);
  if (sexe == 'M') {
    champs.add(
      const _ChampFond(
        x: 810.5,
        y: 387.9,
        w: 21.2,
        h: 17.1,
        text: 'X',
        fontSize: 12.5,
        align: 1,
      ),
    );
  } else if (sexe == 'F') {
    champs.add(
      const _ChampFond(
        x: 810.5,
        y: 407.0,
        w: 21.2,
        h: 17.6,
        text: 'X',
        fontSize: 12.5,
        align: 1,
      ),
    );
  }

  champs.add(
    _ChampFond(
      x: 134.7,
      y: 435.0,
      w: 467.3,
      h: 21.2,
      text: lieu,
      fontSize: 13.5,
    ),
  );

  final dateNaissanceParts = _partsDateDocument(
    demandeText(document, ['dateNaissance']),
  );
  if (dateNaissanceParts != null) {
    _ajouterCasesFond(
      champs,
      436.1,
      20.8,
      14.5,
      [632.3, 655.1],
      [20.4, 20.5],
      dateNaissanceParts[0],
    );
    _ajouterCasesFond(
      champs,
      436.1,
      20.8,
      14.5,
      [686.3, 709.1],
      [20.4, 20.4],
      dateNaissanceParts[1],
    );
    _ajouterCasesFond(
      champs,
      436.1,
      20.8,
      14.5,
      [743.0, 765.8, 789.1, 811.9],
      [20.4, 20.5, 20.4, 20.4],
      dateNaissanceParts[2],
    );
  }

  final session = _chiffresSessionDepuisAnnee(
    demandeText(document, ['annee']),
  );
  if (session.length == 4) {
    _ajouterCasesFond(
      champs,
      474.6,
      20.8,
      15.0,
      [741.6, 764.5, 787.8, 810.6],
      [20.5, 20.4, 20.4, 20.4],
      session,
    );
  }

  final pourcentage = _pourcentageEntierDocument(document);
  if (pourcentage != null && pourcentage >= 0 && pourcentage <= 100) {
    final lettres = _nombreEnLettres(pourcentage);
    if (lettres.isNotEmpty) {
      champs.add(
        _ChampFond(
          x: 232.4,
          y: 507.9,
          w: 346.9,
          h: 21.3,
          text: lettres,
          fontSize: 13.0,
          align: 1,
        ),
      );
    }
    if (pourcentage < 10) {
      champs.add(
        _ChampFond(
          x: 788.4,
          y: 510.5,
          w: 20.4,
          h: 17.8,
          text: '$pourcentage',
          fontSize: 14.0,
          align: 1,
        ),
      );
    } else if (pourcentage < 100) {
      champs.add(
        _ChampFond(
          x: 765.5,
          y: 510.5,
          w: 20.5,
          h: 17.8,
          text: '${pourcentage ~/ 10}',
          fontSize: 14.0,
          align: 1,
        ),
      );
      champs.add(
        _ChampFond(
          x: 788.4,
          y: 510.5,
          w: 20.4,
          h: 17.8,
          text: '${pourcentage % 10}',
          fontSize: 14.0,
          align: 1,
        ),
      );
    } else {
      champs.add(
        const _ChampFond(
          x: 765.5,
          y: 510.5,
          w: 43.3,
          h: 17.8,
          text: '100',
          fontSize: 11.5,
          align: 1,
        ),
      );
    }
  }

  final dateDocParts = _partsDateDocument(
        demandeText(
          document,
          ['dateValidation'],
          fallback: demandeText(document, ['datedemande']),
        ),
      ) ??
      _partsDateAujourdHui();
  champs.add(
    const _ChampFond(
      x: 479.5,
      y: 577.2,
      w: 135.2,
      h: 20.0,
      text: 'KINSHASA',
      fontSize: 12.5,
      align: 1,
    ),
  );
  champs.add(
    _ChampFond(
      x: 632.9,
      y: 578.0,
      w: 38.6,
      h: 18.4,
      text: dateDocParts[0],
      fontSize: 12.5,
      align: 1,
    ),
  );
  champs.add(
    _ChampFond(
      x: 681.9,
      y: 578.0,
      w: 38.4,
      h: 18.4,
      text: dateDocParts[1],
      fontSize: 12.5,
      align: 1,
    ),
  );
  champs.add(
    _ChampFond(
      x: 747.2,
      y: 578.0,
      w: 35.5,
      h: 18.4,
      text: dateDocParts[2].substring(2),
      fontSize: 12.5,
      align: 1,
    ),
  );
  return champs;
}

Widget _construirePageFondDocument(
  Map<String, dynamic> document,
  String typeLower,
  String qrData,
) {
  final estDiplomeAptitude = typeLower.contains("diplôme d'aptitude") ||
      typeLower.contains("diplome d'aptitude");
  final estBrevetSpecialisation =
      typeLower.contains('brevet de spécialisation') ||
          typeLower.contains('brevet de specialisation');
  final estCertificatAptitude =
      (typeLower.contains("certificat d'aptitude") ||
              typeLower.contains("certificat d'aptitude")) &&
          typeLower.contains('enseignement');
  final estCertificatEtudePrimaire =
      _estCertificatEtudePrimaire(typeLower);
  final estNouveauDocument = estDiplomeAptitude ||
      estBrevetSpecialisation ||
      estCertificatAptitude ||
      estCertificatEtudePrimaire;

  final String fond;
  if (estDiplomeAptitude) {
    fond = 'assets/doc_dap_fond.jpg';
  } else if (estBrevetSpecialisation) {
    fond = 'assets/doc_brevet_fond.jpg';
  } else if (estCertificatEtudePrimaire) {
    fond = 'assets/doc_cepe_fond.jpg';
  } else {
    fond = 'assets/doc_certificat_fond.jpg';
  }

  final nom = demandeFullName(document).toUpperCase();
  final lieu = demandeText(
    document,
    ['lieuNaissance'],
    fallback: 'Non renseigné',
  ).toUpperCase();
  final dateNBrute = demandeText(document, ['dateNaissance']);
  final dateN = demandeDateCourte(dateNBrute).isEmpty
      ? 'Non renseignée'
      : demandeDateCourte(dateNBrute);
  final optionBrute = demandeText(document, ['option']);
  final optionLibelle = demandeOptionLabel(optionBrute);
  final option = (optionLibelle.isEmpty ? 'Non renseignée' : optionLibelle)
      .toUpperCase();
  final section = demandeSectionDepuisOption(optionBrute).toUpperCase();
  final provinceEdu = demandeText(
    document,
    ['provinceEducationnel'],
    fallback: demandeText(
      document,
      ['provinceEcole'],
      fallback: 'Non renseignée',
    ),
  ).toUpperCase();
  final annee = demandeText(document, ['annee']);
  final session = _sessionDepuisAnneeDoc(annee);
  final dateValidation = demandeText(
    document,
    ['dateValidation'],
    fallback: demandeText(document, ['datedemande']),
  );
  final dateAffichee = dateValidation.isEmpty
      ? ''
      : (dateValidation.contains(' ')
          ? dateValidation.split(' ').first
          : dateValidation);
  final dateDoc =
      dateAffichee.isEmpty ? '${DateTime.now().year}' : dateAffichee;
  final reference = demandeText(
    document,
    ['reference'],
    fallback: '${document['id'] ?? ''}',
  );
  final anneeCourante = '${DateTime.now().year}';

  final List<_ChampFond> champs;
  if (estDiplomeAptitude) {
    champs = [
      _ChampFond(x: 346, y: 405, w: 535, h: 20, text: nom, fontSize: 12.5),
      _ChampFond(x: 118, y: 443, w: 410, h: 20, text: lieu, fontSize: 12),
      _ChampFond(
          x: 546, y: 443, w: 290, h: 20, text: dateN, fontSize: 12, align: 1),
      _ChampFond(
          x: 413, y: 467, w: 36, h: 18, text: session, fontSize: 13, align: 1),
      _ChampFond(x: 179, y: 552, w: 245, h: 19, text: section, fontSize: 12),
      _ChampFond(x: 492, y: 552, w: 305, h: 19, text: option, fontSize: 12),
      _ChampFond(
          x: 582, y: 572, w: 145, h: 20, text: dateDoc, fontSize: 12, align: 1),
    ];
  } else if (estBrevetSpecialisation) {
    champs = [
      _ChampFond(
          x: 438, y: 132, w: 252, h: 20, text: provinceEdu, fontSize: 13.5),
      _ChampFond(x: 220, y: 366, w: 587, h: 20, text: nom, fontSize: 13.5),
      _ChampFond(x: 144, y: 396, w: 446, h: 20, text: lieu, fontSize: 13.5),
      _ChampFond(
          x: 615, y: 396, w: 192, h: 20, text: dateN, fontSize: 13.5, align: 1),
      _ChampFond(
          x: 234,
          y: 420,
          w: 574,
          h: 19,
          text: "DIPLÔME D'APTITUDE PROFESSIONNELLE     N° $reference",
          fontSize: 10.5),
      _ChampFond(
          x: 503, y: 452, w: 297, h: 19, text: session, fontSize: 13.5),
      _ChampFond(x: 568, y: 516, w: 246, h: 20, text: option, fontSize: 12),
      _ChampFond(
          x: 434,
          y: 583,
          w: 345,
          h: 21,
          text: "Fait à KINSHASA, le $dateDoc",
          fontSize: 12.5),
    ];
  } else if (estCertificatAptitude) {
    champs = [
      _ChampFond(
          x: 644,
          y: 166,
          w: 150,
          h: 22,
          text: "N° $reference / $anneeCourante",
          fontSize: 11.5,
          align: 1),
      _ChampFond(x: 196, y: 304, w: 609, h: 21, text: nom, fontSize: 13.5),
      _ChampFond(x: 120, y: 334, w: 446, h: 21, text: lieu, fontSize: 13.5),
      _ChampFond(
          x: 590, y: 334, w: 212, h: 21, text: dateN, fontSize: 13.5, align: 1),
      _ChampFond(
          x: 304,
          y: 621,
          w: 390,
          h: 22,
          text: "Fait à KINSHASA, le $dateDoc",
          fontSize: 13.5),
    ];
  } else if (estCertificatEtudePrimaire) {
    champs = _champsCertificatEtudePrimaire(document);
  } else {
    champs = [];
  }

  final photoBox = estDiplomeAptitude
      ? const [711.0, 595.0, 79.0, 73.0]
      : estBrevetSpecialisation
          ? const [738.0, 614.0, 66.0, 80.0]
          : estCertificatEtudePrimaire
              ? null
              : const [736.0, 613.0, 65.0, 80.0];
  final qrBox = estDiplomeAptitude
      ? const [76.0, 584.0, 82.0]
      : estCertificatEtudePrimaire
          ? const [772.0, 625.5, 56.0]
          : const [40.0, 736.0, 64.0];
  final hasPhoto = document['hasPhoto'] != false;
  final photoUrl =
      "${Connexion.lien}documentscolaire/piecejointe/${document['id']}";

  return Container(
    width: 885,
    height: 800,
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: Colors.grey.shade300),
    ),
    child: ClipRect(
      child: Stack(
        children: [
          Positioned.fill(
            child: Image.asset(
              fond,
              fit: BoxFit.fill,
            ),
          ),
          if (hasPhoto && photoBox != null)
            Positioned(
              left: photoBox[0],
              top: photoBox[1],
              width: photoBox[2],
              height: photoBox[3],
              child: Container(
                color: Colors.white,
                child: Image.network(
                  photoUrl,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
          ...champs.map((champ) {
            final facteur = champ.bold ? 0.58 : 0.54;
            final maxTaille =
                champ.w / math.max(1, champ.text.length * facteur);
            final taille = math.max(7.5, math.min(champ.fontSize, maxTaille));
            final alignment = champ.align == 1
                ? Alignment.center
                : champ.align == 2
                    ? Alignment.centerRight
                    : Alignment.centerLeft;
            return Positioned(
              left: champ.x,
              top: champ.y,
              width: champ.w,
              height: champ.h,
              child: Container(
                color: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 1.5),
                alignment: alignment,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: alignment,
                  child: Text(
                    champ.text,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontFamily: 'Book Antiqua',
                      fontSize: taille,
                      fontWeight: FontWeight.w700,
                      height: 1.0,
                      color: Colors.black,
                    ),
                  ),
                ),
              ),
            );
          }),
          if (estNouveauDocument)
            Positioned(
              left: qrBox[0],
              top: qrBox[1],
              width: qrBox[2],
              height: qrBox[2],
              child: Container(
                color: Colors.white,
                child: QrImageView(
                  data: qrData,
                  size: qrBox[2],
                  padding: EdgeInsets.zero,
                  backgroundColor: Colors.white,
                  errorCorrectionLevel: QrErrorCorrectLevel.M,
                  eyeStyle: const QrEyeStyle(
                    eyeShape: QrEyeShape.square,
                    color: Colors.black,
                  ),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: Colors.black,
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class DetailsDemande extends StatefulWidget {
  const DetailsDemande({
    required this.document,
    required this.historique,
    required this.user,
    required this.onDecision,
    required this.onRefresh,
    this.loadingDossier = false,
    Key? key,
  }) : super(key: key);

  final Map<String, dynamic> document;
  final List<Map<String, dynamic>> historique;
  final Map user;
  final bool loadingDossier;
  final Future<void> Function() onRefresh;
  final Future<bool> Function(int status, String raison) onDecision;

  @override
  State<DetailsDemande> createState() => _DetailsDemandeState();
}

class _DetailsDemandeState extends State<DetailsDemande> {
  final TextEditingController _raisonController = TextEditingController();
  int _decisionStatus = 1;
  bool _editingDecision = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _syncDecisionForm();
  }

  @override
  void didUpdateWidget(covariant DetailsDemande oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ("${oldWidget.document['id']}" != "${widget.document['id']}") {
      _syncDecisionForm();
    }
  }

  @override
  void dispose() {
    _raisonController.dispose();
    super.dispose();
  }

  void _syncDecisionForm() {
    final status = demandeInt(widget.document['valider']);
    _decisionStatus = status == 2 ? 2 : 1;
    _raisonController.text = demandeText(widget.document, ['raison']);
    _editingDecision = status == 0;
  }

  Future<void> _submitDecision() async {
    final raison = _raisonController.text.trim();
    if (_decisionStatus == 2 && raison.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Veuillez indiquer le motif du refus."),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _saving = true);
    final ok = await widget.onDecision(_decisionStatus, raison);
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (ok) {
        _editingDecision = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final document = widget.document;
    final status = demandeInt(document['valider']);
    final type = demandeText(document, ['documenrDemande'], fallback: 'Document');
    final nom = demandeFullName(document);
    final ecole = demandeText(document, ['ecole'], fallback: 'Ecole non renseignee');
    final annee = demandeText(document, ['annee']);
    final hasPhoto = document['hasPhoto'] != false;
    final typeDemandeur = demandeText(document, ['demandeurType']).toLowerCase();
    final estAssiste = typeDemandeur.contains('assist') ||
        demandeText(document, ['assistantNom']).isNotEmpty;
    final hasProcuration = document['hasProcuration'] == true;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.blue.shade100),
              ),
              child: Icon(
                Icons.description_outlined,
                color: Colors.blue.shade700,
                size: 32,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 6,
                    children: [
                      Text(
                        type,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      DemandeStatusBadge(status: status),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    "Demande #${document['id']}${nom.isEmpty ? '' : ' • $nom'}",
                    style: TextStyle(
                      color: Colors.grey.shade700,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "$ecole${annee.isEmpty ? '' : ' • $annee'}",
                    style: TextStyle(color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: "Actualiser",
              onPressed: widget.loadingDossier ? null : widget.onRefresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (widget.loadingDossier) ...[
          const SizedBox(height: 12),
          const LinearProgressIndicator(minHeight: 3),
        ],
        const SizedBox(height: 16),
        _InfoSection(
          title: "Décision et validation",
          child: _buildDecisionSection(status),
        ),
        const SizedBox(height: 16),
        _InfoSection(
          title: "Identité du demandeur",
          child: _KeyValueGrid(values: _identityFields(document)),
        ),
        const SizedBox(height: 16),
        _InfoSection(
          title: "Déposant de la demande",
          child: _KeyValueGrid(values: _deposantFields(document)),
        ),
        if (estAssiste || hasProcuration) ...[
          const SizedBox(height: 16),
          _InfoSection(
            title: "Procuration",
            child: _ProcurationPreview(
              id: document['id'],
              hasProcuration: hasProcuration,
              ext: demandeText(document, ['procurationExt']),
              nom: demandeText(document, ['procurationNom']),
              url: demandeText(
                document,
                ['procurationUrl'],
                fallback:
                    "${Connexion.lien}documentscolaire/procuration/${document['id']}",
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        _InfoSection(
          title: "Informations scolaires et document",
          child: _KeyValueGrid(values: _schoolFields(document)),
        ),
        const SizedBox(height: 16),
        _InfoSection(
          title: "Pièce jointe",
          child: _PhotoPreview(id: document['id'], hasPhoto: hasPhoto),
        ),
        const SizedBox(height: 16),
        _InfoSection(
          title: "Historique",
          child: _HistoryTimeline(
            items: _effectiveHistory(document, widget.historique),
          ),
        ),
        if (status == 1) ...[
          const SizedBox(height: 16),
          _InfoSection(
            title: "Document officiel",
            child: _buildOfficialDocumentSection(document, status),
          ),
        ],
      ],
    );
  }

  Future<void> _launchDocumentUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Impossible d'ouvrir le lien du document."),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _copyLink(String url) {
    Clipboard.setData(ClipboardData(text: url));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Lien du document copié dans le presse-papiers."),
        backgroundColor: Colors.green,
      ),
    );
  }

  Widget _buildOfficialDocumentSection(Map<String, dynamic> document, int status) {
    final type = demandeText(document, ['documenrDemande'], fallback: 'Document');
    final token = demandeText(document, ['publicToken']);
    final publicUrl = demandeText(
      document,
      ['publicUrl'],
      fallback: token.isEmpty
          ? ''
          : "${Connexion.lien}documentscolaire/public/$token",
    );
    final qrUrl = demandeText(
      document,
      ['qrCodeUrl'],
      fallback: token.isEmpty
          ? ''
          : "${Connexion.lien}documentscolaire/qrcode/$token",
    );
    final referenceQr = demandeText(
      document,
      ['reference'],
      fallback: '${document['id'] ?? ''}',
    );
    final qrData = publicUrl.isNotEmpty
        ? publicUrl
        : (token.isNotEmpty
            ? "${Connexion.lien}documentscolaire/public/$token"
            : "${Connexion.lien}documentscolaire/public/$referenceQr");
    final valide = status == 1;
    final nom = demandeFullName(document).toUpperCase();
    final dateNaissance = demandeText(
      document,
      ['dateNaissance'],
      fallback: 'Non renseignée',
    );
    final lieu = demandeText(
      document,
      ['lieuNaissance'],
      fallback: 'Non renseigné',
    );
    final ecole = demandeText(
      document,
      ['ecole'],
      fallback: 'Non renseignée',
    ).toUpperCase();
    final optionBrute = demandeText(document, ['option']);
    final option = demandeOptionLabel(optionBrute).isEmpty
        ? 'NON RENSEIGNÉE'
        : demandeOptionLabel(optionBrute).toUpperCase();
    final section = demandeSectionDepuisOption(optionBrute).toUpperCase();
    final civilite = demandeCivilite(document);
    final province = demandeText(
      document,
      ['provinceEcole'],
      fallback: demandeText(
        document,
        ['provinceEducationnel'],
        fallback: 'Non renseignée',
      ),
    ).toUpperCase();
    final annee = demandeText(document, ['annee'], fallback: 'Non renseignée');
    final dateValidation = demandeText(
      document,
      ['dateValidation'],
      fallback: demandeText(document, ['datedemande']),
    );
    final dateAffichee = dateValidation.isEmpty
        ? ''
        : (dateValidation.contains(' ')
            ? dateValidation.split(' ').first
            : dateValidation);
    final reference = demandeText(
      document,
      ['reference'],
      fallback: '${document['id'] ?? ''}',
    );
    final typeLower = type.toLowerCase();
    final estNonDelivrance = typeLower.contains('non délivrance') ||
        typeLower.contains('non delivrance');
    final estEquivalence = typeLower.contains('équivalence') ||
        typeLower.contains('equivalence');
    final estCertification = typeLower.contains('réussite à l\'examen') ||
        typeLower.contains('reussite a l\'examen');
    final estAQuiDeDroit = !estCertification &&
        (typeLower.contains('attestation reussite') ||
            typeLower.contains('exetat') ||
            typeLower.contains('à qui de droit') ||
            typeLower.contains('a qui de droit'));
    final estDiplomeAptitude = typeLower.contains("diplôme d'aptitude") ||
        typeLower.contains("diplome d'aptitude");
    final estBrevetSpecialisation =
        typeLower.contains('brevet de spécialisation') ||
            typeLower.contains('brevet de specialisation');
    final estCertificatAptitudeEnseignement =
        typeLower.contains("certificat d'aptitude") &&
            typeLower.contains('enseignement');
    final estCertificatEtudePrimaire =
        _estCertificatEtudePrimaire(typeLower);
    final estNouveauDocument = estDiplomeAptitude ||
        estBrevetSpecialisation ||
        estCertificatAptitudeEnseignement ||
        estCertificatEtudePrimaire;
    final titreDocument = estCertification
        ? "CERTIFICATION DE RÉUSSITE À L'EXAMEN D'ÉTAT"
        : estEquivalence
            ? "ATTESTATION D'ÉQUIVALENCE"
            : estNonDelivrance
                ? "ATTESTATION DE NON DÉLIVRANCE DE DIPLÔME"
                : type.toUpperCase();
    final numeroDocument = demandeText(
      document,
      ['numeroDocument'],
      fallback:
          "MINEDU-NC/IGE/8000/${document['id'] ?? ''}/${DateTime.now().year}",
    );
    final bool paysage = estCertification || estNouveauDocument;
    final double pageAspect = estNouveauDocument
        ? 885 / 800
        : (paysage ? 297 / 210 : 210 / 297);
    final double echelleImages = paysage ? 0.7 : 1.0;
    final double logoLargeur = 189.0 * echelleImages;
    final double logoHauteur = logoLargeur * 926 / 772;
    final double cachetTaille = 136.0 * echelleImages;
    final double signatureLargeur = 170.0 * echelleImages;
    final double signatureHauteur = signatureLargeur * 348 / 966;
    final estFeminin =
        demandeText(document, ['sexe']).toLowerCase().contains('femme');
    final dateNaissanceLongue = demandeDateLongue(dateNaissance);
    final dateNaissanceCourte = demandeDateCourte(dateNaissance);
    final dateDelivrance =
        dateAffichee.isEmpty ? '${DateTime.now().year}' : dateAffichee;
    final String provinceLabel = province.toLowerCase().contains('kinshasa')
        ? 'Ville-Province de '
        : 'Province de ';
    final String nomme = estFeminin ? 'la nommée' : 'le nommé';
    final String naissance = estFeminin ? 'née' : 'né';
    final String susnomme = estFeminin ? 'de la susnommée' : 'du susnommé';
    final String demandePronom =
        estFeminin ? 'de la prénommée' : 'du prénommé';

    Widget paragraphe(List<InlineSpan> spans) {
      return Text.rich(
        TextSpan(children: spans),
        style: const TextStyle(fontSize: 16, height: 1.5),
        textAlign: TextAlign.justify,
      );
    }

    TextSpan gras(String texte) {
      return TextSpan(
        text: texte,
        style: const TextStyle(fontWeight: FontWeight.w800),
      );
    }

    TextSpan italique(String texte) {
      return TextSpan(
        text: texte,
        style: const TextStyle(fontStyle: FontStyle.italic),
      );
    }

    Widget concerneDiplomes() {
      return paragraphe([
        gras("Concerne : "),
        TextSpan(
          text:
              "Diplômes d'Etat de la session $annee de l'Examen d'Etat non encore rédigés\n",
        ),
        gras("(Dossier : $nom)"),
      ]);
    }

    Widget buildDocumentPage() {
      if (estNouveauDocument) {
        return _construirePageFondDocument(document, typeLower, qrData);
      }
      return Container(
        width: paysage ? 1123 : 794,
        height: paysage ? 794 : 1123,
        padding: const EdgeInsets.all(40),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: Colors.grey.shade300),
          borderRadius: BorderRadius.circular(4),
        ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Image.asset(
                  "assets/logo_inspection_generale.png",
                  width: logoLargeur,
                  height: logoHauteur,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(height: 6),
              if (estAQuiDeDroit) ...[
                Text(
                  "A QUI DE DROIT N° $numeroDocument",
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.w800,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ] else if (estNonDelivrance ||
                  estEquivalence ||
                  estCertification) ...[
                Text(
                  titreDocument,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.w800,
                    decoration: TextDecoration.underline,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  "N° $numeroDocument",
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontStyle: FontStyle.italic,
                    fontSize: 16,
                  ),
                ),
              ] else ...[
                Text(
                  "N° $numeroDocument",
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontStyle: FontStyle.italic,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  titreDocument,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.w800,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              if (estNonDelivrance) ...[
                concerneDiplomes(),
                const SizedBox(height: 10),
                paragraphe([
                  const TextSpan(text: "Je soussigné "),
                  gras("Hubert KIMBONZA SEFU"),
                  const TextSpan(
                    text:
                        ", Inspecteur Général de l'Éducation Nationale et Nouvelle "
                        "Citoyenneté, Chef de Corps et Président du Jury de "
                        "l'Examen d'État en République Démocratique du Congo, "
                        "confirme par la présente que les diplômes d'État de la "
                        "session susmentionnée ne sont pas encore rédigés à ce jour, "
                        "ceci pour des raisons à la fois techniques et administratives.",
                  ),
                ]),
                const SizedBox(height: 8),
                paragraphe([
                  const TextSpan(text: "Cette situation concerne "),
                  italique("mutatis mutandis"),
                  TextSpan(text: " $nomme "),
                  gras(nom),
                  TextSpan(text: ", $naissance à "),
                  gras(lieu),
                  const TextSpan(text: " le "),
                  gras(dateNaissanceLongue),
                  const TextSpan(text: ", qui a réussi avec "),
                  gras(".... %"),
                  const TextSpan(text: " des points en Section "),
                  gras(section),
                  const TextSpan(text: ", Option "),
                  gras(option),
                  const TextSpan(text: ", dans l'établissement "),
                  gras(ecole),
                  TextSpan(text: ", implanté dans la $provinceLabel"),
                  gras(province),
                  const TextSpan(text: "."),
                ]),
                const SizedBox(height: 8),
                const Text(
                  "En outre, je confirme que cette situation sera normalisée dans "
                  "le meilleur délai en faveur de tous les impétrants.",
                  style: TextStyle(fontSize: 16, height: 1.5),
                ),
                const SizedBox(height: 8),
                Text(
                  "La présente est établie à la demande $demandePronom pour "
                  "servir et faire valoir ce que de droit.",
                  style: const TextStyle(fontSize: 16, height: 1.5),
                ),
              ] else if (estEquivalence) ...[
                paragraphe([
                  const TextSpan(text: "Je soussigné "),
                  gras("Hubert KIMBONZA SEFU"),
                  const TextSpan(
                    text:
                        ", Inspecteur Général de l'Éducation Nationale et Nouvelle "
                        "Citoyenneté en République Démocratique du Congo ;",
                  ),
                ]),
                const SizedBox(height: 8),
                const Text(
                  "Vu la loi-Cadre n°14/004 du 11 février 2014 de l'Enseignement "
                  "National, spécialement en son article 151 ;",
                  style: TextStyle(fontSize: 16, height: 1.5),
                ),
                const SizedBox(height: 8),
                paragraphe([
                  TextSpan(
                    text: "Vu la demande d'équivalence introduite par $civilite, ",
                  ),
                  gras(nom),
                  const TextSpan(text: " né(e) le "),
                  gras(dateNaissanceCourte),
                  const TextSpan(text: " à "),
                  gras("$lieu (RÉPUBLIQUE DÉMOCRATIQUE DU CONGO)"),
                  const TextSpan(text: " ;"),
                ]),
                const SizedBox(height: 8),
                paragraphe([
                  const TextSpan(text: "Après examen et vérification du "),
                  gras("DIPLÔME D'ÉTUDES SECONDAIRES"),
                  const TextSpan(text: " décerné(e) à "),
                  gras("$province (RÉPUBLIQUE DÉMOCRATIQUE DU CONGO)"),
                  const TextSpan(text: " à la date du "),
                  gras(dateDelivrance),
                  const TextSpan(text: " par l'Établissement "),
                  gras(ecole),
                  const TextSpan(text: " avec la mention "),
                  gras("........"),
                  const TextSpan(text: ", soit "),
                  gras("....%"),
                  const TextSpan(text: ","),
                ]),
                const SizedBox(height: 8),
                paragraphe([
                  const TextSpan(
                    text:
                        "Certifie par la présente que ledit titre scolaire du niveau de ",
                  ),
                  gras("QUATRE"),
                  const TextSpan(
                    text: " ans des humanités est l'équivalent du ",
                  ),
                  gras("DIPLÔME D'ÉTAT"),
                  const TextSpan(text: ", Section "),
                  gras(section),
                  const TextSpan(text: ", Option "),
                  gras(option),
                  const TextSpan(
                    text: " en République Démocratique du Congo.",
                  ),
                ]),
              ] else if (estCertification) ...[
                paragraphe([
                  const TextSpan(text: "Je soussigné "),
                  gras("Hubert KIMBONZA SEFU"),
                  const TextSpan(
                    text:
                        ", Inspecteur Général de l'Éducation Nationale et Nouvelle "
                        "Citoyenneté, Chef de Corps et Président du Jury de "
                        "l'Examen d'État, certifie que ",
                  ),
                  TextSpan(text: "$nomme "),
                  gras(nom),
                  TextSpan(text: ", $naissance à "),
                  gras(lieu),
                  const TextSpan(text: " le "),
                  gras(dateNaissanceCourte),
                  const TextSpan(text: ", finaliste de l'établissement "),
                  gras(ecole),
                  const TextSpan(text: ", implanté dans la Province de "),
                  gras(province),
                  const TextSpan(text: ", a réussi à l'Examen d'État, session "),
                  gras(annee),
                  const TextSpan(text: ", en Section "),
                  gras(section),
                  const TextSpan(text: ", Option "),
                  gras(option),
                  const TextSpan(text: ", avec "),
                  gras(".... %"),
                  const TextSpan(
                    text:
                        " des points et que de ce fait, le diplôme d'État lui a été délivré le ",
                  ),
                  gras(dateDelivrance),
                  const TextSpan(text: "."),
                ]),
                const SizedBox(height: 8),
                Text(
                  "La présente est établie en faveur $susnomme pour servir "
                  "et faire valoir ce que de droit après constat de la perte "
                  "de l'original de son Diplôme.",
                  style: const TextStyle(fontSize: 16, height: 1.5),
                ),
              ] else if (estAQuiDeDroit) ...[
                concerneDiplomes(),
                const SizedBox(height: 10),
                paragraphe([
                  const TextSpan(text: "Je soussigné "),
                  gras("Hubert KIMBONZA SEFU"),
                  const TextSpan(
                    text:
                        ", Inspecteur Général de l'Éducation Nationale et Nouvelle "
                        "Citoyenneté, Chef de Corps et Président du Jury en "
                        "République Démocratique du Congo, confirme par la présente que ",
                  ),
                  gras("certains diplômes d'Etat"),
                  const TextSpan(
                    text:
                        " de la session susmentionnée ne sont pas encore rédigés "
                        "à ce jour, ceci pour des raisons à la fois techniques et "
                        "administratives.",
                  ),
                ]),
                const SizedBox(height: 8),
                paragraphe([
                  const TextSpan(text: "Cette situation concerne "),
                  italique("mutatis mutandis"),
                  TextSpan(text: " $nomme "),
                  gras(nom),
                  TextSpan(text: ", $naissance à "),
                  gras(lieu),
                  const TextSpan(text: ", le "),
                  gras(dateNaissanceLongue),
                  const TextSpan(text: ", qui a réussi avec "),
                  gras(".... %"),
                  const TextSpan(text: " des points en Section "),
                  gras(section),
                  const TextSpan(text: ", Option "),
                  gras(option),
                  const TextSpan(text: ", finaliste de l'établissement "),
                  gras(ecole),
                  TextSpan(text: ", implanté dans la $provinceLabel"),
                  gras(province),
                  const TextSpan(text: "."),
                ]),
                const SizedBox(height: 8),
                const Text(
                  "En outre, je confirme que cette situation sera normalisée dans "
                  "le meilleur délai aussi bien en faveur de tous les autres "
                  "impétrants concernés.",
                  style: TextStyle(fontSize: 16, height: 1.5),
                ),
                const SizedBox(height: 8),
                Text(
                  "La présente est établie à la demande $demandePronom pour "
                  "servir et faire valoir ce que de droit.",
                  style: const TextStyle(fontSize: 16, height: 1.5),
                ),
              ] else ...[
                Text(
                  "Je soussigné(e), autorité compétente du Ministère de "
                  "l'Éducation Nationale et Nouvelle Citoyenneté, certifie que "
                  "la demande de $type enregistrée sous la référence $reference "
                  "a été examinée et validée.",
                  style: const TextStyle(fontSize: 16, height: 1.5),
                ),
                const SizedBox(height: 8),
                Text(
                  "Bénéficiaire : $nom, né(e) à $lieu le $dateNaissance.",
                  style: const TextStyle(fontSize: 16, height: 1.5),
                ),
                const SizedBox(height: 8),
                Text(
                  "Établissement : $ecole — Option : $option — "
                  "Année scolaire : $annee.",
                  style: const TextStyle(fontSize: 16, height: 1.5),
                ),
              ],
              const SizedBox(height: 26),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Image.asset(
                    "assets/cachet_inspection_generale.png",
                    width: cachetTaille,
                    height: cachetTaille,
                    fit: BoxFit.contain,
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        "Fait à Kinshasa, le "
                        "${dateAffichee.isEmpty ? DateTime.now().year : dateAffichee}",
                        style: const TextStyle(fontSize: 15),
                      ),
                      const SizedBox(height: 3),
                      const Text(
                        "Hubert KIMBONZA SEFU",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Text(
                        "Inspecteur Général, Chef de Corps",
                        style: TextStyle(fontSize: 12),
                      ),
                      const SizedBox(height: 3),
                      Image.asset(
                        "assets/signature_inspection_generale.png",
                        width: signatureLargeur,
                        height: signatureHauteur,
                        fit: BoxFit.contain,
                      ),
                    ],
                  ),
                ],
              ),
              const Spacer(),
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey.shade300),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: QrImageView(
                    data: qrData,
                    version: QrVersions.auto,
                    size: 105,
                    padding: EdgeInsets.zero,
                    backgroundColor: Colors.white,
                    errorCorrectionLevel: QrErrorCorrectLevel.M,
                    eyeStyle: const QrEyeStyle(
                      eyeShape: QrEyeShape.square,
                      color: Colors.black,
                    ),
                    dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square,
                      color: Colors.black,
                    ),
                  ),
                ),
              ),
            ],
          ),
      );
    }

    final screenWidth = MediaQuery.of(context).size.width;
    final previewWidth = (screenWidth / 3).clamp(260.0, 700.0).toDouble();
    final pagePreview = buildDocumentPage();

    void openPreview() {
      showDialog<void>(
        context: context,
        builder: (context) {
          final size = MediaQuery.of(context).size;
          return Dialog(
            insetPadding: const EdgeInsets.all(24),
            child: SizedBox(
              width: (size.width * 0.78).clamp(320.0, 920.0).toDouble(),
              height: size.height * 0.92,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 4, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            "Aperçu du document (A4${paysage ? ' paysage' : ''}) — pincez ou utilisez la molette pour zoomer",
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: "Fermer",
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: InteractiveViewer(
                        minScale: 0.5,
                        maxScale: 4,
                        boundaryMargin: const EdgeInsets.all(80),
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.contain,
                            child: buildDocumentPage(),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: Tooltip(
            message: "Cliquer pour agrandir",
            child: InkWell(
              borderRadius: BorderRadius.circular(4),
              onTap: openPreview,
              child: Container(
                width: previewWidth,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withAlpha(35),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: AspectRatio(
                  aspectRatio: pageAspect,
                  child: FittedBox(
                    fit: BoxFit.contain,
                    child: pagePreview,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: openPreview,
              icon: const Icon(Icons.zoom_in),
              label: const Text("Agrandir"),
            ),
            ElevatedButton.icon(
              onPressed: publicUrl.isEmpty || !valide
                  ? null
                  : () => _launchDocumentUrl("$publicUrl?print=1"),
              icon: const Icon(Icons.print_outlined),
              label: const Text("Imprimer / Ouvrir"),
            ),
            OutlinedButton.icon(
              onPressed:
                  publicUrl.isEmpty ? null : () => _copyLink(publicUrl),
              icon: const Icon(Icons.copy_outlined),
              label: const Text("Copier le lien"),
            ),
            OutlinedButton.icon(
              onPressed:
                  qrUrl.isEmpty ? null : () => _launchDocumentUrl(qrUrl),
              icon: const Icon(Icons.qr_code_2),
              label: const Text("Ouvrir le QR code"),
            ),
          ],
        ),
        if (!valide)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              "Validez la demande pour activer l'impression et le lien public.",
              style: TextStyle(fontSize: 12, color: Colors.orange.shade800),
            ),
          ),
      ],
    );
  }

  Widget _buildDecisionSection(int status) {
    final document = widget.document;
    final decided = status != 0;

    if (decided && !_editingDecision) {
      final validerPar = demandeText(
        document,
        ['validerPar'],
        fallback: 'Non renseigné',
      );
      final matricule = demandeText(
        document,
        ['validerParMatricule'],
        fallback: '-',
      );
      final dateValidation = demandeText(
        document,
        ['dateValidation'],
        fallback: 'Non renseignée',
      );
      final raison = demandeText(document, ['raison']);

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DemandeStatusBadge(status: status, large: true),
          const SizedBox(height: 12),
          _KeyValueGrid(
            values: [
              _FieldValue("Statut", demandeStatusLabel(status)),
              _FieldValue("Décidé par", validerPar),
              _FieldValue("Matricule", matricule),
              _FieldValue("Date de validation", dateValidation),
            ],
          ),
          if (raison.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: status == 2
                    ? Colors.red.shade50
                    : Colors.grey.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: status == 2
                      ? Colors.red.shade200
                      : Colors.grey.shade300,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Raison / motif",
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    raison,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ],
          if (status == 1) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.green.shade200),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.green.shade800),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      "Demande validée : passez à l'imprimerie de Kinshasa.",
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              onPressed: _saving
                  ? null
                  : () {
                      setState(() {
                        _editingDecision = true;
                        _decisionStatus = status == 2 ? 2 : 1;
                        _raisonController.text = raison;
                      });
                    },
              icon: const Icon(Icons.edit_outlined),
              label: const Text("Modifier la décision"),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!decided) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.amber.shade200),
            ),
            child: Row(
              children: [
                Icon(Icons.hourglass_top_outlined,
                    color: Colors.amber.shade900),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    "Cette demande est en attente de traitement.",
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text("Validée"),
              selected: _decisionStatus == 1,
              selectedColor: Colors.green.shade100,
              avatar: Icon(
                Icons.check_circle_outline,
                size: 18,
                color: Colors.green.shade700,
              ),
              onSelected: _saving
                  ? null
                  : (_) => setState(() => _decisionStatus = 1),
            ),
            ChoiceChip(
              label: const Text("Refusée"),
              selected: _decisionStatus == 2,
              selectedColor: Colors.red.shade100,
              avatar: Icon(
                Icons.cancel_outlined,
                size: 18,
                color: Colors.red.shade700,
              ),
              onSelected: _saving
                  ? null
                  : (_) => setState(() => _decisionStatus = 2),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _raisonController,
          maxLines: 2,
          decoration: InputDecoration(
            labelText: _decisionStatus == 2
                ? "Motif du refus *"
                : "Observation / raison (facultatif)",
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            isDense: true,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            ElevatedButton.icon(
              onPressed: _saving ? null : _submitDecision,
              style: ElevatedButton.styleFrom(
                backgroundColor: _decisionStatus == 2
                    ? Colors.red.shade600
                    : Colors.green.shade700,
                foregroundColor: Colors.white,
              ),
              icon: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(
                      _decisionStatus == 2 ? Icons.close : Icons.check,
                    ),
              label: Text(
                _decisionStatus == 2
                    ? "Refuser la demande"
                    : "Valider la demande",
              ),
            ),
            if (decided) ...[
              const SizedBox(width: 8),
              TextButton(
                onPressed: _saving
                    ? null
                    : () {
                        setState(() {
                          _editingDecision = false;
                          _raisonController.text =
                              demandeText(document, ['raison']);
                        });
                      },
                child: const Text("Annuler"),
              ),
            ],
          ],
        ),
      ],
    );
  }

  List<_FieldValue> _identityFields(Map<String, dynamic> document) {
    return [
      _FieldValue("Nom", demandeText(document, ['nom'])),
      _FieldValue("Postnom", demandeText(document, ['postnom'])),
      _FieldValue("Prénom", demandeText(document, ['prenom'])),
      _FieldValue("Sexe", demandeText(document, ['sexe'])),
      _FieldValue("Date de naissance", demandeText(document, ['dateNaissance'])),
      _FieldValue("Lieu de naissance", demandeText(document, ['lieuNaissance'])),
      _FieldValue("Téléphone", demandeText(document, ['telephone'])),
      _FieldValue("Adresse", demandeText(document, ['adresse'])),
      _FieldValue("Nom du père", demandeText(document, ['nompere'])),
      _FieldValue("Nom de la mère", demandeText(document, ['nommere'])),
      _FieldValue("Province d'origine", demandeText(document, ['provinceOrigine'])),
      _FieldValue("Matricule", demandeText(document, ['matricule'])),
    ];
  }

  List<_FieldValue> _deposantFields(Map<String, dynamic> document) {
    final type = demandeText(document, ['demandeurType']).toLowerCase();
    final assiste = type == 'assiste' || type == 'assisté';
    return [
      _FieldValue(
        "Mode de dépôt",
        assiste
            ? "Se fait assister"
            : (type == 'lui_meme' ? "Lui-même" : "Lui-même (non précisé)"),
      ),
      if (assiste) ...[
        _FieldValue("Nom de l'assistant", demandeText(document, ['assistantNom'])),
        _FieldValue(
          "Post-nom de l'assistant",
          demandeText(document, ['assistantPostnom']),
        ),
        _FieldValue(
          "Prénom de l'assistant",
          demandeText(document, ['assistantPrenom']),
        ),
        _FieldValue(
          "Téléphone de l'assistant",
          demandeText(document, ['assistantTelephone']),
        ),
        _FieldValue(
          "Affinité",
          demandeText(document, ['assistantAffinite']),
        ),
      ],
    ];
  }

  List<_FieldValue> _schoolFields(Map<String, dynamic> document) {
    return [
      _FieldValue("Type de document", demandeText(document, ['documenrDemande'])),
      _FieldValue("École", demandeText(document, ['ecole'])),
      _FieldValue("Province de l'école", demandeText(document, ['provinceEcole'])),
      _FieldValue(
        "Province éducationnelle",
        demandeText(document, ['provinceEducationnel']),
      ),
      _FieldValue("Option", demandeText(document, ['option'])),
      _FieldValue("Année scolaire", demandeText(document, ['annee'])),
      _FieldValue("Date de la demande", demandeText(document, ['datedemande'])),
      _FieldValue("Référence", demandeText(document, ['reference'], fallback: '-')),
      _FieldValue("Identifiant", "${document['id'] ?? ''}"),
    ];
  }

  List<Map<String, dynamic>> _effectiveHistory(
    Map<String, dynamic> document,
    List<Map<String, dynamic>> historique,
  ) {
    if (historique.isNotEmpty) {
      return historique;
    }

    final items = <Map<String, dynamic>>[
      {
        'action': 'Demande soumise',
        'statut': 0,
        'date': demandeText(document, ['datedemande']),
        'auteur': demandeFullName(document),
        'auteurMatricule': demandeText(document, ['matricule']),
        'raison': '',
      },
    ];

    final status = demandeInt(document['valider']);
    if (status != 0) {
      items.add({
        'action': demandeStatusLabel(status),
        'statut': status,
        'date': demandeText(document, ['dateValidation']),
        'auteur': demandeText(document, ['validerPar']),
        'auteurMatricule': demandeText(document, ['validerParMatricule']),
        'raison': demandeText(document, ['raison']),
      });
    }
    return items;
  }
}

class DemandeStatusBadge extends StatelessWidget {
  const DemandeStatusBadge({required this.status, this.large = false});

  final int status;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final color = demandeStatusColor(status);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: large ? 12 : 10,
        vertical: large ? 7 : 4,
      ),
      decoration: BoxDecoration(
        color: color.withAlpha(28),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: color.withAlpha(90)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(demandeStatusIcon(status), size: large ? 18 : 15, color: color),
          const SizedBox(width: 6),
          Text(
            demandeStatusLabel(status),
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: large ? 14 : 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoSection extends StatelessWidget {
  const _InfoSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.grey.shade300),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _FieldValue {
  _FieldValue(this.label, this.value);

  final String label;
  final String value;
}

class _KeyValueGrid extends StatelessWidget {
  const _KeyValueGrid({required this.values});

  final List<_FieldValue> values;

  @override
  Widget build(BuildContext context) {
    final visibleValues =
        values.where((item) => item.value.isNotEmpty).toList();
    if (visibleValues.isEmpty) {
      return const Text("Aucune information disponible.");
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth > 860 ? 3 : 2;
        return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 4.0,
          crossAxisSpacing: 12,
          mainAxisSpacing: 8,
          children: visibleValues
              .map(
                (item) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      item.value,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class _ProcurationPreview extends StatelessWidget {
  const _ProcurationPreview({
    required this.id,
    required this.hasProcuration,
    required this.ext,
    required this.nom,
    required this.url,
  });

  final dynamic id;
  final bool hasProcuration;
  final String ext;
  final String nom;
  final String url;

  bool get _estPdf {
    final extension = ext.toLowerCase();
    final nomFichier = nom.toLowerCase();
    return extension.contains('pdf') || nomFichier.endsWith('.pdf');
  }

  Future<void> _ouvrirPdf(BuildContext context) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Impossible d'ouvrir la procuration."),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!hasProcuration) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.red.shade50,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.red.shade100),
        ),
        child: Row(
          children: [
            Icon(
              Icons.warning_amber_rounded,
              color: Colors.red.shade700,
              size: 22,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                "Aucune procuration jointe. Une procuration (photo ou PDF) est "
                "obligatoire pour une demande déposée par un tiers.",
                style: TextStyle(
                  fontSize: 12.5,
                  color: Colors.red.shade900,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (_estPdf) {
      final nomAffiche = nom.isEmpty ? "Procuration.pdf" : nom;
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.grey.shade50,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.picture_as_pdf_outlined,
                color: Colors.red.shade700,
                size: 28,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    nomAffiche,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    "Document PDF",
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: () => _ouvrirPdf(context),
              icon: const Icon(Icons.open_in_new, size: 17),
              label: const Text("Ouvrir"),
            ),
          ],
        ),
      );
    }

    final nomAffiche = nom.isEmpty ? "Photo de procuration" : nom;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 260,
          width: double.infinity,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Colors.grey.shade100,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: InkWell(
            onTap: () => _showFullImage(context),
            child: Image.network(
              url,
              fit: BoxFit.contain,
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return const Center(child: CircularProgressIndicator());
              },
              errorBuilder: (context, error, stackTrace) => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.broken_image_outlined,
                      size: 40,
                      color: Colors.grey.shade500,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      "Impossible de charger la procuration.",
                      style: TextStyle(color: Colors.grey.shade700),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          "$nomAffiche — cliquez sur l'image pour l'agrandir.",
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
      ],
    );
  }

  void _showFullImage(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) {
        return Dialog(
          backgroundColor: Colors.black,
          insetPadding: const EdgeInsets.all(24),
          child: Stack(
            children: [
              InteractiveViewer(
                minScale: 0.5,
                maxScale: 4,
                child: Center(
                  child: Image.network(
                    url,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) => const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        "Impossible de charger l'image.",
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 4,
                right: 4,
                child: IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, color: Colors.white),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PhotoPreview extends StatelessWidget {
  const _PhotoPreview({required this.id, required this.hasPhoto});

  final dynamic id;
  final bool hasPhoto;

  @override
  Widget build(BuildContext context) {
    if (!hasPhoto) {
      return _placeholder();
    }

    final url = "${Connexion.lien}documentscolaire/piecejointe/$id";
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 260,
          width: double.infinity,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Colors.grey.shade100,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: InkWell(
            onTap: () => _showFullImage(context, url),
            child: Image.network(
              url,
              fit: BoxFit.contain,
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return const Center(child: CircularProgressIndicator());
              },
              errorBuilder: (context, error, stackTrace) => _placeholder(),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          "Cliquez sur l'image pour l'agrandir.",
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
      ],
    );
  }

  Widget _placeholder() {
    return Container(
      height: 160,
      width: double.infinity,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.image_not_supported_outlined,
              size: 42, color: Colors.grey.shade500),
          const SizedBox(height: 8),
          Text(
            "Aucune pièce jointe disponible.",
            style: TextStyle(color: Colors.grey.shade700),
          ),
        ],
      ),
    );
  }

  void _showFullImage(BuildContext context, String url) {
    showDialog<void>(
      context: context,
      builder: (context) {
        return Dialog(
          backgroundColor: Colors.black,
          insetPadding: const EdgeInsets.all(24),
          child: Stack(
            children: [
              InteractiveViewer(
                minScale: 0.5,
                maxScale: 4,
                child: Center(
                  child: Image.network(
                    url,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) => const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        "Impossible de charger l'image.",
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 4,
                right: 4,
                child: IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, color: Colors.white),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _HistoryTimeline extends StatelessWidget {
  const _HistoryTimeline({required this.items});

  final List<Map<String, dynamic>> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const Text("Aucun historique disponible.");
    }

    return Column(
      children: List.generate(items.length, (index) {
        final item = items[index];
        final status = demandeInt(item['statut']);
        final color = demandeStatusColor(status);
        final action = demandeText(item, ['action'], fallback: 'Mise à jour');
        final date = demandeText(item, ['date']);
        final auteur = demandeText(item, ['auteur']);
        final matricule = demandeText(item, ['auteurMatricule']);
        final raison = demandeText(item, ['raison']);
        final isLast = index == items.length - 1;

        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 24,
                child: Column(
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      margin: const EdgeInsets.only(top: 4),
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    if (!isLast)
                      Expanded(
                        child: Container(
                          width: 2,
                          color: Colors.grey.shade300,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                action,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (date.isNotEmpty)
                              Text(
                                date,
                                style: TextStyle(
                                  color: Colors.grey.shade600,
                                  fontSize: 12,
                                ),
                              ),
                          ],
                        ),
                        if (auteur.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Icon(Icons.person_outline,
                                  size: 15, color: Colors.grey.shade600),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  "$auteur${matricule.isEmpty ? '' : ' ($matricule)'}",
                                  style: TextStyle(
                                    color: Colors.grey.shade700,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (raison.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.notes_outlined,
                                  size: 15, color: Colors.grey.shade600),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  raison,
                                  style: TextStyle(color: Colors.grey.shade800),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}
