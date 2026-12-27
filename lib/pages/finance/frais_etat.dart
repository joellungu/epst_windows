// Modèle, formatage et validation des « frais de l'État » (SmartKelasi).
//
// Fichier en Dart pur (aucun import Flutter) pour rester testable sans UI.

/// Mode de calcul d'un frais : pourcentage ou montant fixe.
enum ModeFrais { pourcentage, fixe }

extension ModeFraisX on ModeFrais {
  /// Valeur attendue/renvoyée par le serveur (`POURCENTAGE` ou `FIXE`).
  String get codeServeur =>
      this == ModeFrais.pourcentage ? 'POURCENTAGE' : 'FIXE';

  String get libelle =>
      this == ModeFrais.pourcentage ? 'Pourcentage' : 'Montant fixe';
}

/// Convertit le code du serveur en [ModeFrais] (null si inconnu).
ModeFrais? modeFraisDepuisCode(String? code) {
  switch (code?.trim().toUpperCase()) {
    case 'POURCENTAGE':
      return ModeFrais.pourcentage;
    case 'FIXE':
      return ModeFrais.fixe;
  }
  return null;
}

/// Formate un nombre à la française : « 2,5 », « 1 500 » (espace insécable
/// entre les milliers), au plus 4 décimales, sans zéros inutiles.
String formaterNombre(double valeur, {bool groupes = true}) {
  final negatif = valeur < 0;
  final parties = valeur.abs().toStringAsFixed(4).split('.');
  final entiers = parties[0];
  final decimales = parties[1].replaceFirst(RegExp(r'0+$'), '');
  final tampon = StringBuffer();
  for (var i = 0; i < entiers.length; i++) {
    if (groupes && i > 0 && (entiers.length - i) % 3 == 0) {
      tampon.write(' ');
    }
    tampon.write(entiers[i]);
  }
  return '${negatif ? '-' : ''}$tampon${decimales.isEmpty ? '' : ',$decimales'}';
}

/// Taux lisible : « 2,5 % » ou « 500 CDF ».
String formaterTaux(String mode, double valeur, String? devise) {
  final nombre = formaterNombre(valeur);
  if (modeFraisDepuisCode(mode) == ModeFrais.pourcentage) {
    return '$nombre %';
  }
  final unite = (devise ?? '').trim();
  return unite.isEmpty ? nombre : '$nombre $unite';
}

/// Date locale lisible « 28/11/2026 19:50 » (« — » si inconnue).
String formaterDate(DateTime? date) {
  if (date == null) return '—';
  final d = date.toLocal();
  String deux(int n) => n.toString().padLeft(2, '0');
  return '${deux(d.day)}/${deux(d.month)}/${d.year} ${deux(d.hour)}:${deux(d.minute)}';
}

/// Un frais de l'État tel que renvoyé par le serveur.
class FraisEtat {
  const FraisEtat({
    required this.cle,
    required this.libelle,
    required this.mode,
    required this.valeur,
    this.devise,
    required this.actif,
    required this.version,
    this.updatedAt,
  });

  final String cle;
  final String libelle;

  /// `POURCENTAGE` ou `FIXE` (valeur brute du serveur).
  final String mode;
  final double valeur;
  final String? devise;
  final bool actif;
  final int version;
  final DateTime? updatedAt;

  /// Lève une [FormatException] si la réponse n'a pas la forme attendue.
  factory FraisEtat.fromJson(Map<String, dynamic> json) {
    final cle = json['cle']?.toString().trim() ?? '';
    if (cle.isEmpty) {
      throw const FormatException('Frais sans clé');
    }
    final valeur = _versDouble(json['valeur']);
    if (valeur == null) {
      throw FormatException('Frais « $cle » sans valeur numérique');
    }
    final devise = json['devise']?.toString().trim();
    return FraisEtat(
      cle: cle,
      libelle: json['libelle']?.toString() ?? '',
      mode: json['mode']?.toString().trim().toUpperCase() ?? '',
      valeur: valeur,
      devise: (devise == null || devise.isEmpty) ? null : devise,
      actif: _versBool(json['actif']),
      version: _versEntier(json['version']) ?? 0,
      updatedAt: _versDate(json['updatedAt']),
    );
  }

  bool get estPourcentage =>
      modeFraisDepuisCode(mode) == ModeFrais.pourcentage;

  /// « 2,5 % » ou « 500 CDF ».
  String get tauxLisible => formaterTaux(mode, valeur, devise);

  static double? _versDouble(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v.trim().replaceAll(',', '.'));
    return null;
  }

  static int? _versEntier(dynamic v) {
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v.trim());
    return null;
  }

  static bool _versBool(dynamic v) {
    if (v is bool) return v;
    if (v is String) return v.trim().toLowerCase() == 'true';
    return false;
  }

  static DateTime? _versDate(dynamic v) {
    if (v is String) return DateTime.tryParse(v.trim());
    if (v is num) return DateTime.fromMillisecondsSinceEpoch(v.toInt());
    return null;
  }
}

/// Règles de validation du serveur, reflétées côté formulaire.
///
/// Chaque validateur renvoie un message en français, ou `null` si la valeur est
/// acceptable. Les textes sont « rognés » (trim) avant contrôle.
class ValidationFraisEtat {
  const ValidationFraisEtat._();

  static const int cleMax = 100;
  static const int libelleMax = 255;
  static const int deviseMax = 10;
  static const int decimalesMax = 4;

  /// Garde-fou côté application : au-delà, un nombre JSON (double) ne serait
  /// plus transmis exactement au serveur.
  static const int entiersMax = 11;

  static final RegExp _regexCle = RegExp(r'^[A-Za-z0-9_.-]+$');
  static final RegExp _regexValeur = RegExp(r'^(\d+)(?:[.,](\d+))?$');

  static String? cle(String? brut) {
    final v = (brut ?? '').trim();
    if (v.isEmpty) return 'La clé est obligatoire.';
    if (v.length > cleMax) {
      return 'La clé est trop longue ($cleMax caractères au maximum).';
    }
    if (!_regexCle.hasMatch(v)) {
      return 'La clé ne peut contenir que des lettres sans accent, des '
          'chiffres et les signes _ . - (pas d\'espace).';
    }
    return null;
  }

  static String? libelle(String? brut) {
    final v = (brut ?? '').trim();
    if (v.isEmpty) return 'Le libellé est obligatoire.';
    if (v.length > libelleMax) {
      return 'Le libellé est trop long ($libelleMax caractères au maximum).';
    }
    return null;
  }

  static String? devise(String? brut, ModeFrais mode) {
    if (mode != ModeFrais.fixe) return null;
    final v = (brut ?? '').trim();
    if (v.isEmpty) {
      return 'La devise est obligatoire pour un montant fixe (ex. CDF).';
    }
    if (v.length > deviseMax) {
      return 'La devise est trop longue ($deviseMax caractères au maximum).';
    }
    return null;
  }

  static String? valeur(String? brut, ModeFrais mode) {
    final texte = _nettoyerValeur(brut);
    if (texte.isEmpty) return 'La valeur est obligatoire.';
    final m = _regexValeur.firstMatch(texte);
    if (m == null) {
      return 'La valeur doit être un nombre positif ou nul (ex. 2,5).';
    }
    if ((m.group(2) ?? '').length > decimalesMax) {
      return 'La valeur ne peut pas avoir plus de $decimalesMax décimales.';
    }
    if (m.group(1)!.length > entiersMax) {
      return 'La valeur est trop grande ($entiersMax chiffres avant la '
          'virgule au maximum).';
    }
    final v = parserValeur(brut)!;
    if (mode == ModeFrais.pourcentage && v > 100) {
      return 'Un pourcentage ne peut pas dépasser 100.';
    }
    return null;
  }

  /// Convertit la saisie (virgule ou point accepté) en nombre ; `null` si le
  /// texte n'est pas un nombre positif ou nul.
  static double? parserValeur(String? brut) {
    final m = _regexValeur.firstMatch(_nettoyerValeur(brut));
    if (m == null) return null;
    return double.tryParse('${m.group(1)}.${m.group(2) ?? '0'}');
  }

  static String _nettoyerValeur(String? brut) =>
      (brut ?? '').replaceAll(RegExp(r'[\s  ]'), '');
}

/// Données saisies et validées d'un frais, prêtes à être envoyées.
class FraisEtatSaisie {
  const FraisEtatSaisie({
    required this.cle,
    required this.libelle,
    required this.mode,
    required this.valeur,
    this.devise,
    this.actif = true,
  });

  final String cle;
  final String libelle;
  final ModeFrais mode;
  final double valeur;

  /// Renseignée seulement pour un montant fixe.
  final String? devise;
  final bool actif;

  /// Construit la saisie à partir des textes du formulaire ; `null` si l'un des
  /// champs est invalide (voir [ValidationFraisEtat]).
  static FraisEtatSaisie? depuisTexte({
    required String cle,
    required String libelle,
    required ModeFrais mode,
    required String valeur,
    String devise = '',
    bool actif = true,
  }) {
    if (ValidationFraisEtat.cle(cle) != null ||
        ValidationFraisEtat.libelle(libelle) != null ||
        ValidationFraisEtat.valeur(valeur, mode) != null ||
        ValidationFraisEtat.devise(devise, mode) != null) {
      return null;
    }
    return FraisEtatSaisie(
      cle: cle.trim(),
      libelle: libelle.trim(),
      mode: mode,
      valeur: ValidationFraisEtat.parserValeur(valeur)!,
      devise: mode == ModeFrais.fixe ? devise.trim().toUpperCase() : null,
      actif: actif,
    );
  }

  /// Corps du `POST /fraisetat`.
  Map<String, dynamic> versJsonCreation() => {
        'cle': cle,
        'libelle': libelle,
        'mode': mode.codeServeur,
        'valeur': valeur,
        if (devise != null) 'devise': devise,
        'actif': actif,
      };

  /// Corps du `PUT /fraisetat/{cle}` : uniquement les champs qui diffèrent de
  /// [original] (vide si rien ne change). `actif` n'est jamais envoyé ici :
  /// la désactivation et la réactivation ont leurs propres actions.
  Map<String, dynamic> changementsPar(FraisEtat original) {
    final modeChange = mode.codeServeur != original.mode;
    final c = <String, dynamic>{};
    if (libelle != original.libelle.trim()) c['libelle'] = libelle;
    if (modeChange) c['mode'] = mode.codeServeur;
    if (modeChange || (valeur - original.valeur).abs() > 0.00001) {
      c['valeur'] = valeur;
    }
    if (mode == ModeFrais.fixe &&
        (modeChange || (devise ?? '') != (original.devise ?? ''))) {
      c['devise'] = devise;
    }
    return c;
  }

  /// Lignes lisibles décrivant ce qui change (pour la confirmation).
  List<String> resumeChangements(FraisEtat original) {
    final c = changementsPar(original);
    final lignes = <String>[];
    if (c.containsKey('libelle')) {
      lignes.add('Libellé : « ${original.libelle} » → « $libelle »');
    }
    if (c.containsKey('mode') ||
        c.containsKey('valeur') ||
        c.containsKey('devise')) {
      lignes.add('Taux : ${original.tauxLisible} → '
          '${formaterTaux(mode.codeServeur, valeur, devise)}');
    }
    return lignes;
  }
}
