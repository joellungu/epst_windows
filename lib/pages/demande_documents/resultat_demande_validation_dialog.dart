import 'dart:async';

import 'package:educ_app_admin/pages/demande_documents/demande_documents_controller.dart';
import 'package:educ_app_admin/utils/connexion.dart';
import 'package:flutter/material.dart';

bool documentRequiertResultat(String typeDocument) {
  final type = _normaliser(typeDocument);
  return type.contains('reussite') ||
      type.contains('equivalence') ||
      type.contains('non delivrance') ||
      type.contains('a qui de droit') ||
      type.contains('performance') ||
      (type.contains('releve') &&
          (type.contains('cote') || type.contains('note'))) ||
      type.contains('note d acquis') ||
      type.contains('bulletin scolaire') ||
      type.contains('certificat d etude primaire') ||
      type.contains('diplome d etat') ||
      type.contains('brevet professionnel');
}

String _normaliser(String value) => value
    .toLowerCase()
    .replaceAll(RegExp(r'[àáâä]'), 'a')
    .replaceAll(RegExp(r'[èéêë]'), 'e')
    .replaceAll(RegExp(r'[ìíîï]'), 'i')
    .replaceAll(RegExp(r'[òóôö]'), 'o')
    .replaceAll(RegExp(r'[ùúûü]'), 'u')
    .replaceAll('ç', 'c')
    .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
    .trim();

/// Palette et style repris du poste de comparaison de validation.
abstract class _CompareTheme {
  static const Color canvas = Color(0xFFF0F2F5);
  static const Color subtle = Color(0xFFF6F8FA);
  static const Color petrole = Color(0xFF3A78C2);
  static const Color primarySoft = Color(0xFFEFF6FF);
  static const Color border = Color(0xFFE0E5EA);
  static const Color borderStrong = Color(0xFFCCD4DB);
  static const Color encre = Color(0xFF1E293B);
  static const Color ink = Color(0xFF1B2830);
  static const Color secondary = Color(0xFF63717D);
  static const Color faint = Color(0xFF95A1AB);
  static const Color green = Color(0xFF2E9A6A);
  static const Color orange = Color(0xFFD9772B);
  static const Color red = Color(0xFFCF4750);
  static const Color safran = Color(0xFFE3A83B);
  static const Color safranSoft = Color(0xFFFBF1DD);
}

class ResultatDemandeValidationDialog extends StatefulWidget {
  const ResultatDemandeValidationDialog({
    Key? key,
    required this.controller,
    required this.document,
    required this.user,
  }) : super(key: key);

  final DemandeDocumentsController controller;
  final Map<String, dynamic> document;
  final Map user;

  @override
  State<ResultatDemandeValidationDialog> createState() =>
      _ResultatDemandeValidationDialogState();
}

class _ResultatDemandeValidationDialogState
    extends State<ResultatDemandeValidationDialog> {
  final TextEditingController _raison = TextEditingController();
  List<Map<String, dynamic>> _archives = [];
  List<Map<String, dynamic>> _candidats = [];
  final Set<String> _refuses = {};
  String? _archiveId;
  String? _selectionId;
  String? _erreur;
  bool _chargementArchives = true;
  bool _chargementCandidats = false;
  bool _sauvegarde = false;

  @override
  void initState() {
    super.initState();
    unawaited(_chargerArchives());
  }

  @override
  void dispose() {
    _raison.dispose();
    super.dispose();
  }

  String get _documentId => '${widget.document['id'] ?? ''}';
  String get _type => '${widget.document['documenrDemande'] ?? ''}';
  String get _annee => '${widget.document['annee'] ?? ''}';
  String get _nomDemandeur {
    final parts = [
      widget.document['nom'],
      widget.document['postnom'],
      widget.document['prenom'],
    ]
        .map((value) => '${value ?? ''}'.trim())
        .where((value) => value.isNotEmpty)
        .toList();
    return parts.join(' ');
  }

  String get _acteur {
    for (final key in const ['nomComplet', 'nom', 'username', 'matricule']) {
      final value = widget.user[key]?.toString().trim() ?? '';
      if (value.isNotEmpty) return value;
    }
    return 'Administration';
  }

  String? get _photoDemandeur {
    if (widget.document['hasPhoto'] == false) return null;
    final id = '${widget.document['id'] ?? ''}'.trim();
    if (id.isEmpty) return null;
    return '${Connexion.lien}documentscolaire/piecejointe/$id';
  }

  Map<String, dynamic>? get _archiveSelectionnee {
    for (final archive in _archives) {
      if ('${archive['id']}' == _archiveId) return archive;
    }
    return _archives.isEmpty ? null : _archives.first;
  }

  List<Map<String, dynamic>> get _candidatsVisibles =>
      _candidats.where((item) => !_refuses.contains('${item['id']}')).toList();

  Map<String, dynamic>? get _candidatSelectionne {
    final visibles = _candidatsVisibles;
    if (visibles.isEmpty) return null;
    for (final candidat in visibles) {
      if ('${candidat['id']}' == _selectionId) return candidat;
    }
    return visibles.first;
  }

  Future<void> _chargerArchives() async {
    if (mounted) {
      setState(() {
        _chargementArchives = true;
        _erreur = null;
      });
    }
    try {
      final rows = await widget.controller.fetchImportsResultats(
        typeDocument: _type,
        annee: _annee,
      );
      final ready = rows.where((item) => item['statut'] == 'PRET').toList();
      if (!mounted) return;
      setState(() {
        _archives = ready;
        _archiveId = ready.isEmpty ? null : '${ready.first['id']}';
        _candidats = [];
        _selectionId = null;
        _chargementArchives = false;
      });
      if (ready.isNotEmpty) await _chargerCandidats();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _chargementArchives = false;
        _erreur = '$error';
      });
    }
  }

  Future<void> _chargerCandidats() async {
    final importId = _archiveId;
    if (importId == null) return;
    setState(() {
      _chargementCandidats = true;
      _erreur = null;
      _refuses.clear();
      _candidats = [];
      _selectionId = null;
    });
    try {
      final rows = await widget.controller.fetchCandidatsResultats(
        documentId: _documentId,
        importId: importId,
      );
      if (!mounted) return;
      setState(() {
        _candidats = rows;
        _selectionId = rows.isEmpty ? null : '${rows.first['id']}';
      });
    } catch (error) {
      if (mounted) setState(() => _erreur = '$error');
    } finally {
      if (mounted) setState(() => _chargementCandidats = false);
    }
  }

  Future<void> _decider(Map<String, dynamic> candidat, String action) async {
    if (action == 'APPROUVER') {
      final nom = _nomCandidat(candidat);
      final score = _valeur(candidat['score']);
      final resultat = _resultatPourcentage(candidat);
      final confirmer = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Confirmer la correspondance'),
          content: Text(
            'Le candidat « $nom » présente ${_formatNombre(score)} % de '
            'correspondance avec la demande.'
            '${resultat == null ? '' : ' Résultat trouvé dans le fichier : $resultat.'}\n\n'
            'Cette décision permettra de poursuivre la validation du document.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Revoir'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Confirmer'),
            ),
          ],
        ),
      );
      if (confirmer != true) return;
    }

    setState(() => _sauvegarde = true);
    try {
      await widget.controller.enregistrerValidationResultat(
        documentId: _documentId,
        importId: _archiveId,
        ligneId: candidat['id'],
        action: action,
        acteur: _acteur,
        raison: _raison.text.trim(),
      );
      if (!mounted) return;
      if (action == 'APPROUVER') {
        Navigator.of(context).pop(true);
        return;
      }
      final id = '${candidat['id']}';
      setState(() {
        _refuses.add(id);
        final visibles = _candidatsVisibles;
        _selectionId = visibles.isEmpty ? null : '${visibles.first['id']}';
        _sauvegarde = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Correspondance refusée. Examinez les autres candidats.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$error'),
          backgroundColor: _CompareTheme.red,
          duration: const Duration(seconds: 6),
        ),
      );
    } finally {
      if (mounted) setState(() => _sauvegarde = false);
    }
  }

  double _valeur(dynamic value) {
    if (value is num) return value.toDouble();
    if (value == null) return 0;
    return double.tryParse(
          '$value'.trim().replaceAll(',', '.').replaceAll('%', ''),
        ) ??
        0;
  }

  double? _valeurOuNull(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    final texte = '$value'.trim();
    if (texte.isEmpty) return null;
    return double.tryParse(texte.replaceAll(',', '.').replaceAll('%', ''));
  }

  String _formatNombre(dynamic value) {
    final nombre = _valeur(value);
    return nombre == nombre.roundToDouble()
        ? nombre.toStringAsFixed(0)
        : nombre.toStringAsFixed(1).replaceAll('.', ',');
  }

  _NiveauRessemblance _niveau(double score) {
    if (score >= 90) return _NiveauRessemblance.tresForte;
    if (score >= 70) return _NiveauRessemblance.forte;
    if (score >= 50) return _NiveauRessemblance.moyenne;
    return _NiveauRessemblance.faible;
  }

  String _normaliserCle(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[àáâä]'), 'a')
      .replaceAll(RegExp(r'[èéêë]'), 'e')
      .replaceAll(RegExp(r'[ìíîï]'), 'i')
      .replaceAll(RegExp(r'[òóôö]'), 'o')
      .replaceAll(RegExp(r'[ùúûü]'), 'u')
      .replaceAll('ç', 'c')
      .replaceAll(RegExp(r'[^a-z0-9%]+'), ' ')
      .trim();

  Map<String, dynamic> _valeursBrutes(Map<String, dynamic> candidat) {
    final valeurs = candidat['valeurs'];
    return valeurs is Map ? Map<String, dynamic>.from(valeurs) : {};
  }

  Map<String, dynamic> _champsDocument(Map<String, dynamic> candidat) {
    final champs = candidat['champsDocument'];
    return champs is Map ? Map<String, dynamic>.from(champs) : {};
  }

  String _valeurDepuisBrut(
    Map<String, dynamic> candidat,
    List<String> cles,
  ) {
    final valeurs = _valeursBrutes(candidat);
    for (final cle in cles) {
      final cible = _normaliserCle(cle);
      for (final entry in valeurs.entries) {
        if (_normaliserCle('${entry.key}') == cible) {
          final valeur = '${entry.value ?? ''}'.trim();
          if (valeur.isNotEmpty) return valeur;
        }
      }
    }
    return '';
  }

  String _nomCandidat(Map<String, dynamic> candidat) {
    final identite = candidat['identite'];
    if (identite is Map) {
      final map = Map<String, dynamic>.from(identite);
      final complet = '${map['nomComplet'] ?? ''}'.trim();
      if (complet.isNotEmpty) return complet;
      final parts = [map['nom'], map['postnom'], map['prenom']]
          .map((value) => '${value ?? ''}'.trim())
          .where((value) => value.isNotEmpty)
          .toList();
      if (parts.isNotEmpty) return parts.join(' ');
    }
    final nom = _valeurDepuisBrut(candidat, const [
      'Nms_Cdt',
      'nomComplet',
      'nom complet',
      'Nom complet',
      'Nom',
      'Noms_Cdt',
    ]);
    if (nom.isNotEmpty) return nom;
    final champs = _champsDocument(candidat);
    for (final entry in champs.entries) {
      final cle = _normaliserCle('${entry.key}');
      if (cle == 'nom complet' || cle == 'nomcomplet' || cle == 'nom') {
        final valeur = '${entry.value ?? ''}'.trim();
        if (valeur.isNotEmpty) return valeur;
      }
    }
    return 'Candidat ligne ${candidat['numeroLigne'] ?? ''}'.trim();
  }

  String _ecoleCandidat(Map<String, dynamic> candidat) {
    final nom = '${candidat['nomEcole'] ?? ''}'.trim();
    if (nom.isNotEmpty) return nom;
    final ecole = _valeurDepuisBrut(candidat, const [
      'Nm_Ets',
      'ecole',
      'Ecole',
      'Etablissement',
      'Établissement',
    ]);
    return ecole.isEmpty ? 'École non renseignée' : ecole;
  }

  String? _resultatPourcentage(Map<String, dynamic> candidat) {
    final champs = _champsDocument(candidat);
    for (final entry in champs.entries) {
      final cle = _normaliserCle('${entry.key}');
      if (cle.contains('pourcent') ||
          cle == '%' ||
          cle.contains('total') ||
          cle == 'moyenne') {
        final texte = '${entry.value ?? ''}'.trim();
        if (texte.isNotEmpty) {
          return texte.endsWith('%') ? texte : '$texte %';
        }
      }
    }
    final brut = _valeurDepuisBrut(candidat, const ['%', 'Pourcentage']);
    if (brut.isNotEmpty) {
      return brut.endsWith('%') ? brut : '$brut %';
    }
    return null;
  }

  List<String> _pointsAttention() {
    final points = <String>[];
    if (_erreur != null) {
      points.add(_erreur!);
    }
    if (_archives.isEmpty && !_chargementArchives) {
      points.add(
        'Aucune archive de résultats prête pour ce type de document et cette année.',
      );
    }
    final candidat = _candidatSelectionne;
    if (candidat != null) {
      final score = _valeur(candidat['score']);
      final niveau = _niveau(score);
      if (score < 90) {
        points.add(
          'Ressemblance ${niveau.libelle.toLowerCase()} : vérifiez les champs différents avant de valider.',
        );
      }
      if (candidat['memeEcole'] == false) {
        points.add(
          'Établissement différent de celui déclaré dans la demande.',
        );
      }
      final resultat = _resultatPourcentage(candidat);
      if (resultat != null) {
        points.add(
          'Pourcentage inscrit dans le fichier : $resultat. Vérifiez qu’il correspond au résultat attendu.',
        );
      }
      final comparaison = _construireComparaison(candidat);
      final differents = comparaison.compter(_Concordance.different);
      if (differents > 0) {
        points.add(
          '$differents champ${differents > 1 ? 's' : ''} différent${differents > 1 ? 's' : ''} entre la demande et le candidat.',
        );
      }
    } else if (!_chargementCandidats && _archives.isNotEmpty) {
      points.add(
        _candidats.isEmpty
            ? 'Aucun candidat ressemblant n’a été trouvé dans cette archive.'
            : 'Tous les candidats proposés ont été refusés.',
      );
    }
    return points;
  }

  _Comparaison _construireComparaison(Map<String, dynamic> candidat) {
    final rows = (candidat['comparaison'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    final champs = <_ChampCompare>[];
    for (final row in rows) {
      final libelle = '${row['champ'] ?? ''}'.trim();
      final demande = '${row['demande'] ?? ''}'.trim();
      final fichier = '${row['fichier'] ?? ''}'.trim();
      final egalite = _valeurOuNull(row['egalite']);
      final poids = _valeurOuNull(row['poids']);
      champs.add(
        _ChampCompare(
          libelle: libelle.isEmpty ? 'Critère' : libelle,
          demande: demande,
          candidat: fichier,
          concordance: _concordance(demande, fichier, egalite),
          egalite: egalite,
          poids: poids,
        ),
      );
    }
    if (champs.isEmpty) {
      final nomDemande = _nomDemandeur;
      final nomCandidat = _nomCandidat(candidat);
      if (nomDemande.isNotEmpty || nomCandidat.isNotEmpty) {
        champs.add(
          _ChampCompare(
            libelle: 'Identité',
            demande: nomDemande,
            candidat: nomCandidat,
            concordance: _concordance(nomDemande, nomCandidat, null),
            egalite: null,
            poids: 65,
          ),
        );
      }
      final ecoleDemande = '${widget.document['ecole'] ?? ''}'.trim();
      final ecoleCandidat = _ecoleCandidat(candidat);
      champs.add(
        _ChampCompare(
          libelle: 'Établissement',
          demande: ecoleDemande,
          candidat: ecoleCandidat,
          concordance: _concordance(ecoleDemande, ecoleCandidat, null),
          egalite: null,
          poids: 10,
        ),
      );
    }
    return _Comparaison(
      champs: champs,
      nomsPermutes: _nomsPermutes(candidat),
    );
  }

  _Concordance _concordance(
    String gauche,
    String droite,
    double? egalite,
  ) {
    if (gauche.trim().isEmpty || droite.trim().isEmpty) {
      return _Concordance.manquant;
    }
    if (egalite != null) {
      if (egalite >= 95) return _Concordance.identique;
      if (egalite >= 60) return _Concordance.proche;
      return _Concordance.different;
    }
    final a = _normaliser(gauche);
    final b = _normaliser(droite);
    if (a == b) return _Concordance.identique;
    if (a.replaceAll(' ', '') == b.replaceAll(' ', '')) {
      return _Concordance.proche;
    }
    return _Concordance.different;
  }

  bool _nomsPermutes(Map<String, dynamic> candidat) {
    List<String> jetons(String value) {
      final liste = _normaliser(value)
          .split(' ')
          .where((element) => element.isNotEmpty)
          .toList();
      return liste;
    }

    final gauche = jetons(_nomDemandeur);
    final droite = jetons(_nomCandidat(candidat));
    if (gauche.isEmpty || droite.isEmpty) return false;
    if (gauche.join(' ') == droite.join(' ')) return false;
    final a = [...gauche]..sort();
    final b = [...droite]..sort();
    return a.join(' ') == b.join(' ');
  }

  String _statutDocument() {
    final status = int.tryParse('${widget.document['valider'] ?? 0}') ?? 0;
    switch (status) {
      case 1:
        return 'Validée';
      case 2:
        return 'Refusée';
      case 3:
        return 'Expirée';
      default:
        return 'En attente de validation';
    }
  }

  // -----------------------------------------------------------------------
  // Construction de l'interface
  // -----------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.of(context).size;
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 1400,
          maxHeight: screen.height * .94,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: _CompareTheme.canvas,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _CompareTheme.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              _barreTitre(),
              Expanded(child: _corps()),
              if (_archives.isNotEmpty && !_chargementArchives)
                _barreDecision(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _barreTitre() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: _CompareTheme.border)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: _CompareTheme.primarySoft,
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(
              Icons.manage_search_rounded,
              color: _CompareTheme.petrole,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text(
                  'Vérification du résultat avant validation',
                  style: TextStyle(
                    color: _CompareTheme.ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 17,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'Comparez la demande au fichier de résultats, puis choisissez le candidat à retenir.',
                  style: TextStyle(
                    color: _CompareTheme.secondary,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Annuler',
            onPressed:
                _sauvegarde ? null : () => Navigator.of(context).pop(false),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }

  Widget _corps() {
    if (_chargementArchives) {
      return const Center(child: CircularProgressIndicator());
    }
    return Column(
      children: [
        _enteteDossier(),
        Expanded(child: _contenuPrincipal()),
      ],
    );
  }

  Widget _enteteDossier() {
    final details = [
      if (_type.isNotEmpty) _type,
      if ('${widget.document['ecole'] ?? ''}'.trim().isNotEmpty)
        '${widget.document['ecole']}'.trim(),
      if (_annee.trim().isNotEmpty) _annee.trim(),
    ].join('  •  ');
    final candidat = _candidatSelectionne;
    final score = candidat == null ? null : _valeur(candidat['score']);
    final niveau = score == null ? null : _niveau(score);
    final chipLabel = niveau == null ? 'Avant validation' : niveau.libelle;
    final chipColor = niveau == null ? _CompareTheme.secondary : niveau.couleur;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: _CompareTheme.border)),
      ),
      child: Row(
        children: [
          _PhotoIdentite(
            url: _photoDemandeur,
            nom: _nomDemandeur,
            largeur: 44,
            hauteur: 52,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _nomDemandeur.isEmpty
                      ? 'Demandeur non renseigné'
                      : _nomDemandeur,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _CompareTheme.ink,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  details,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _CompareTheme.secondary,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          _CategorieChip(label: chipLabel, couleur: chipColor),
        ],
      ),
    );
  }

  Widget _contenuPrincipal() {
    if (_archives.isEmpty) {
      return _aucuneArchive();
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final largeur = constraints.maxWidth;
        if (largeur >= 1180) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: 320, child: _panneauCandidats()),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [_panneauComparaison()],
                ),
              ),
              Container(
                width: 330,
                decoration: const BoxDecoration(
                  border: Border(
                    left: BorderSide(color: _CompareTheme.border),
                  ),
                ),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: _contexte(),
                ),
              ),
            ],
          );
        }
        if (largeur >= 780) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: 300, child: _panneauCandidats()),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _panneauComparaison(),
                    const SizedBox(height: 14),
                    ..._contexte(),
                  ],
                ),
              ),
            ],
          );
        }
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            _panneauCandidats(defilant: false),
            const SizedBox(height: 12),
            _panneauComparaison(),
            const SizedBox(height: 12),
            ..._contexte(),
          ],
        );
      },
    );
  }

  Widget _panneauCandidats({bool defilant = true}) {
    final visibles = _candidatsVisibles;
    final entete = Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Flexible(
                child: Text(
                  'Candidats proposés',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _CompareTheme.encre,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                decoration: BoxDecoration(
                  color: _CompareTheme.border,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${visibles.length}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _CompareTheme.secondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            visibles.isEmpty
                ? 'Aucun élève ressemblant trouvé.'
                : 'Du plus ressemblant au moins ressemblant',
            style: const TextStyle(
              color: _CompareTheme.secondary,
              fontSize: 12.5,
            ),
          ),
        ],
      ),
    );

    Widget contenu;
    if (_chargementCandidats) {
      contenu = const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (visibles.isEmpty) {
      contenu = const Padding(
        padding: EdgeInsets.all(18),
        child: Text(
          'Aucun candidat à afficher pour cette archive.',
          style: TextStyle(color: _CompareTheme.secondary, fontSize: 12.5),
        ),
      );
    } else {
      contenu = Column(
        children: [
          for (var index = 0; index < visibles.length; index++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _CandidatTuile(
                rang: index + 1,
                candidat: visibles[index],
                nom: _nomCandidat(visibles[index]),
                ecole: _ecoleCandidat(visibles[index]),
                resultat: _resultatPourcentage(visibles[index]),
                score: _valeur(visibles[index]['score']),
                selectionne: '${visibles[index]['id']}' == _selectionId,
                onTap: () => setState(
                  () => _selectionId = '${visibles[index]['id']}',
                ),
              ),
            ),
        ],
      );
    }

    if (!defilant) {
      return Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _CompareTheme.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            entete,
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
              child: contenu,
            ),
          ],
        ),
      );
    }
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          right: BorderSide(color: _CompareTheme.border),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          entete,
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: contenu,
            ),
          ),
        ],
      ),
    );
  }

  Widget _panneauComparaison() {
    if (_chargementCandidats) {
      return const _ComparaisonVide(chargement: true);
    }
    final candidat = _candidatSelectionne;
    if (candidat == null) {
      return _ComparaisonVide(aucunCandidat: _candidats.isEmpty);
    }
    final index = _candidatsVisibles
            .indexWhere((item) => '${item['id']}' == '${candidat['id']}') +
        1;
    final comparaison = _construireComparaison(candidat);
    final score = _valeur(candidat['score']);
    final facteurs = (candidat['comparaison'] as List? ?? const [])
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .where((row) => (_valeurOuNull(row['poids']) ?? 0) > 0)
        .toList();
    final champsDocument = _champsDocument(candidat);
    final archive = _archiveSelectionnee;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Carte(child: _faceAFace(candidat, comparaison, score, index)),
        const SizedBox(height: 14),
        _Carte(
          titre: 'Comparaison champ par champ',
          child: _TableComparaison(comparaison: comparaison),
        ),
        if (facteurs.isNotEmpty) ...[
          const SizedBox(height: 14),
          _Carte(
            titre: 'Composition du score',
            sousTitre: 'Points attribués par le moteur de rapprochement',
            child: _Facteurs(facteurs: facteurs),
          ),
        ],
        if (champsDocument.isNotEmpty) ...[
          const SizedBox(height: 14),
          _Carte(
            titre: 'Valeurs qui seront inscrites sur le document',
            child: _ValeursDocument(valeurs: champsDocument),
          ),
        ],
        if (archive != null) ...[
          const SizedBox(height: 14),
          _MetaLigne(
            libelle: 'Archive utilisée',
            valeur:
                '${archive['nomFichier'] ?? ''} — ${archive['nombreLignes'] ?? 0} lignes',
          ),
        ],
      ],
    );
  }

  Widget _faceAFace(
    Map<String, dynamic> candidat,
    _Comparaison comparaison,
    double score,
    int rang,
  ) {
    return LayoutBuilder(
      builder: (context, contraintes) {
        final compact = contraintes.maxWidth < 560;
        final largeurPhoto = compact ? 88.0 : 128.0;
        final hauteurPhoto = compact ? 110.0 : 160.0;
        Widget profil(
          String etiquette,
          String nom,
          Widget photo,
        ) {
          return Expanded(
            child: Column(
              children: [
                Text(
                  etiquette.toUpperCase(),
                  style: const TextStyle(
                    color: _CompareTheme.secondary,
                    fontSize: 11,
                    letterSpacing: .6,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                photo,
                const SizedBox(height: 8),
                Text(
                  nom.isEmpty ? '—' : nom,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _CompareTheme.ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          );
        }

        final identiques = comparaison.compter(_Concordance.identique);
        final compares = comparaison.champs
            .where((champ) => champ.concordance != _Concordance.manquant)
            .length;
        final identifiant = _valeurDepuisBrut(candidat, const [
          'Cd_Cdt',
          'NID',
          'reference',
          'matricule',
        ]);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                profil(
                  'Demande',
                  _nomDemandeur,
                  _PhotoIdentite(
                    url: _photoDemandeur,
                    nom: _nomDemandeur,
                    largeur: largeurPhoto,
                    hauteur: hauteurPhoto,
                  ),
                ),
                Padding(
                  padding: EdgeInsets.only(top: compact ? 30 : 46),
                  child: _ScoreAnneau(score: score, compact: compact),
                ),
                profil(
                  'Candidat n° $rang',
                  _nomCandidat(candidat),
                  _PhotoIdentite(
                    nom: _nomCandidat(candidat),
                    largeur: largeurPhoto,
                    hauteur: hauteurPhoto,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Divider(height: 1, color: _CompareTheme.border),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '$identiques champ${identiques > 1 ? 's' : ''} identique'
                  '${identiques > 1 ? 's' : ''} sur $compares comparé'
                  '${compares > 1 ? 's' : ''}',
                  style: const TextStyle(
                    color: _CompareTheme.ink,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(width: 4),
                for (final concordance in _Concordance.values)
                  if (comparaison.compter(concordance) > 0)
                    _Pastille(
                      texte: concordance.compte(comparaison.compter(concordance)),
                      couleur: concordance.couleur,
                      icone: concordance.icone,
                    ),
              ],
            ),
            if (comparaison.nomsPermutes) ...[
              const SizedBox(height: 10),
              const _Bandeau(
                icone: Icons.swap_horiz,
                texte:
                    'Les mêmes noms apparaissent dans un ordre différent (nom, post-nom et prénom permutés).',
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                _Meta(
                  libelle: 'Ligne',
                  valeur: '${candidat['numeroLigne'] ?? '—'}',
                ),
                _Meta(libelle: 'Score', valeur: '${_formatNombre(score)} %'),
                if (_resultatPourcentage(candidat) != null)
                  _Meta(
                    libelle: 'Résultat au fichier',
                    valeur: _resultatPourcentage(candidat)!,
                  ),
                if (_archiveSelectionnee != null)
                  _Meta(
                    libelle: 'Archive',
                    valeur: '${_archiveSelectionnee!['nomFichier'] ?? ''}',
                  ),
                if (identifiant.isNotEmpty)
                  _Meta(libelle: 'Identifiant candidat', valeur: identifiant),
              ],
            ),
          ],
        );
      },
    );
  }

  List<Widget> _contexte() {
    return [
      _carteArchive(),
      const SizedBox(height: 12),
      _carteDossier(),
      const SizedBox(height: 12),
      _CartePointsAttention(points: _pointsAttention()),
      const SizedBox(height: 12),
      _Carte(
        titre: 'Observation de validation',
        child: TextField(
          controller: _raison,
          enabled: !_sauvegarde,
          maxLines: 3,
          decoration: InputDecoration(
            hintText: 'Motif ou précision pour le dossier (facultatif)',
            isDense: true,
            filled: true,
            fillColor: _CompareTheme.subtle,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: _CompareTheme.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: _CompareTheme.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: _CompareTheme.petrole),
            ),
          ),
        ),
      ),
    ];
  }

  Widget _carteArchive() {
    final archive = _archiveSelectionnee;
    return _SectionCard(
      titre: 'Archive de résultats',
      enfant: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            key: ValueKey('archive-$_archiveId-${_archives.length}'),
            initialValue:
                _archives.any((item) => '${item['id']}' == _archiveId)
                    ? _archiveId
                    : null,
            isExpanded: true,
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: _CompareTheme.subtle,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: _CompareTheme.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: _CompareTheme.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: _CompareTheme.petrole),
              ),
            ),
            items: _archives
                .map(
                  (item) => DropdownMenuItem<String>(
                    value: '${item['id']}',
                    child: Text(
                      '${item['nomFichier']} • ${item['nombreLignes'] ?? 0} lignes',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                )
                .toList(),
            onChanged: _sauvegarde || _chargementCandidats
                ? null
                : (value) {
                    if (value == null || value == _archiveId) return;
                    setState(() => _archiveId = value);
                    unawaited(_chargerCandidats());
                  },
          ),
          if (archive != null) ...[
            const SizedBox(height: 10),
            _InfoLigne(
              label: 'Type importé',
              valeur: '${archive['typeDocument'] ?? ''}',
            ),
            _InfoLigne(
              label: 'Année',
              valeur: '${archive['anneeScolaire'] ?? ''}',
            ),
            _InfoLigne(
              label: 'Lignes',
              valeur: '${archive['nombreLignes'] ?? 0}',
            ),
          ],
        ],
      ),
    );
  }

  Widget _carteDossier() {
    return _SectionCard(
      titre: 'Dossier',
      enfant: Column(
        children: [
          _InfoLigne(label: 'Type', valeur: _type),
          _InfoLigne(
            label: 'Demandeur',
            valeur: _nomDemandeur,
          ),
          _InfoLigne(
            label: 'Date de naissance',
            valeur: '${widget.document['dateNaissance'] ?? '—'}',
          ),
          _InfoLigne(
            label: 'École',
            valeur: '${widget.document['ecole'] ?? '—'}',
          ),
          _InfoLigne(
            label: 'Option',
            valeur: '${widget.document['option'] ?? '—'}',
          ),
          _InfoLigne(label: 'Année', valeur: _annee),
          _InfoLigne(
            label: 'Référence',
            valeur: '${widget.document['reference'] ?? '—'}',
          ),
          _InfoLigne(label: 'Statut', valeur: _statutDocument()),
        ],
      ),
    );
  }

  Widget _barreDecision() {
    final candidat = _candidatSelectionne;
    final boutons = Wrap(
      alignment: WrapAlignment.end,
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: _sauvegarde || candidat == null
              ? null
              : () => _decider(candidat, 'REFUSER'),
          style: OutlinedButton.styleFrom(
            foregroundColor: _CompareTheme.red,
            backgroundColor: Colors.white,
            side: BorderSide(color: _CompareTheme.red.withAlpha(115)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          icon: const Icon(Icons.block, size: 18),
          label: const Text('Refuser le candidat'),
        ),
        FilledButton.icon(
          onPressed: _sauvegarde || candidat == null
              ? null
              : () => _decider(candidat, 'APPROUVER'),
          style: FilledButton.styleFrom(
            backgroundColor: _CompareTheme.petrole,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          icon: _sauvegarde
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.verified_outlined, size: 18),
          label: const Text('Valider le candidat'),
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 10, 16, 10),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _CompareTheme.border)),
      ),
      child: LayoutBuilder(
        builder: (context, contraintes) {
          if (contraintes.maxWidth < 900) {
            return Align(
              alignment: Alignment.centerRight,
              heightFactor: 1,
              child: boutons,
            );
          }
          return Row(
            children: [
              Expanded(child: _resumeSelection(candidat)),
              const SizedBox(width: 16),
              boutons,
            ],
          );
        },
      ),
    );
  }

  Widget _resumeSelection(Map<String, dynamic>? candidat) {
    if (candidat == null) {
      return const Text(
        'Aucun candidat sélectionné',
        style: TextStyle(color: _CompareTheme.secondary, fontSize: 13),
      );
    }
    final score = _valeur(candidat['score']);
    final resultat = _resultatPourcentage(candidat);
    return Text.rich(
      TextSpan(
        children: [
          const TextSpan(
            text: 'Candidat retenu  ',
            style: TextStyle(color: _CompareTheme.secondary),
          ),
          TextSpan(
            text: _nomCandidat(candidat),
            style: const TextStyle(
              color: _CompareTheme.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
          TextSpan(
            text: '  •  ${_formatNombre(score)} %',
            style: TextStyle(
              color: _niveau(score).couleur,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (resultat != null)
            TextSpan(
              text: '  •  Résultat $resultat',
              style: const TextStyle(
                color: _CompareTheme.petrole,
                fontWeight: FontWeight.w700,
              ),
            ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 13),
    );
  }

  Widget _aucuneArchive() {
    if (_erreur != null) {
      return _etat(
        Icons.cloud_off_outlined,
        'Archives indisponibles',
        _erreur!,
      );
    }
    return _etat(
      Icons.archive_outlined,
      'Aucune archive prête',
      'Importez et associez les colonnes de résultats pour '
      '${_type.isEmpty ? 'ce type de document' : '« $_type »'} en $_annee '
      'dans l’onglet Résultats, puis revenez valider cette demande.',
    );
  }

  Widget _etat(IconData icon, String titre, String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 520),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _CompareTheme.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 36, color: _CompareTheme.faint),
              const SizedBox(height: 10),
              Text(
                titre,
                style: const TextStyle(
                  color: _CompareTheme.ink,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: _CompareTheme.secondary,
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
              if (_erreur != null) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _chargerArchives,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Réessayer'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------------------
// Composants visuels repris du poste de comparaison
// -------------------------------------------------------------------------

enum _Concordance { identique, proche, different, manquant }

extension _ConcordanceAffichage on _Concordance {
  String get libelle {
    switch (this) {
      case _Concordance.identique:
        return 'Identique';
      case _Concordance.proche:
        return 'Proche';
      case _Concordance.different:
        return 'Différent';
      case _Concordance.manquant:
        return 'Non renseigné';
    }
  }

  String compte(int nombre) {
    final pluriel = nombre > 1 ? 's' : '';
    switch (this) {
      case _Concordance.identique:
        return '$nombre identique$pluriel';
      case _Concordance.proche:
        return '$nombre proche$pluriel';
      case _Concordance.different:
        return '$nombre différent$pluriel';
      case _Concordance.manquant:
        return '$nombre non renseigné$pluriel';
    }
  }

  Color get couleur {
    switch (this) {
      case _Concordance.identique:
        return _CompareTheme.green;
      case _Concordance.proche:
        return const Color(0xFFB7791F);
      case _Concordance.different:
        return _CompareTheme.red;
      case _Concordance.manquant:
        return _CompareTheme.faint;
    }
  }

  IconData get icone {
    switch (this) {
      case _Concordance.identique:
        return Icons.check_circle;
      case _Concordance.proche:
        return Icons.change_circle;
      case _Concordance.different:
        return Icons.cancel;
      case _Concordance.manquant:
        return Icons.remove_circle_outline;
    }
  }
}

enum _NiveauRessemblance { tresForte, forte, moyenne, faible }

extension _NiveauRessemblanceAffichage on _NiveauRessemblance {
  String get libelle {
    switch (this) {
      case _NiveauRessemblance.tresForte:
        return 'Très forte ressemblance';
      case _NiveauRessemblance.forte:
        return 'Forte ressemblance';
      case _NiveauRessemblance.moyenne:
        return 'Ressemblance moyenne';
      case _NiveauRessemblance.faible:
        return 'Faible ressemblance';
    }
  }

  Color get couleur {
    switch (this) {
      case _NiveauRessemblance.tresForte:
        return _CompareTheme.green;
      case _NiveauRessemblance.forte:
        return _CompareTheme.petrole;
      case _NiveauRessemblance.moyenne:
        return const Color(0xFFB7791F);
      case _NiveauRessemblance.faible:
        return _CompareTheme.red;
    }
  }
}

class _ChampCompare {
  const _ChampCompare({
    required this.libelle,
    required this.demande,
    required this.candidat,
    required this.concordance,
    required this.egalite,
    required this.poids,
  });

  final String libelle;
  final String demande;
  final String candidat;
  final _Concordance concordance;
  final double? egalite;
  final double? poids;
}

class _Comparaison {
  const _Comparaison({required this.champs, required this.nomsPermutes});

  final List<_ChampCompare> champs;
  final bool nomsPermutes;

  int compter(_Concordance concordance) =>
      champs.where((champ) => champ.concordance == concordance).length;
}

class _CandidatTuile extends StatelessWidget {
  const _CandidatTuile({
    required this.rang,
    required this.candidat,
    required this.nom,
    required this.ecole,
    required this.resultat,
    required this.score,
    required this.selectionne,
    required this.onTap,
  });

  final int rang;
  final Map<String, dynamic> candidat;
  final String nom;
  final String ecole;
  final String? resultat;
  final double score;
  final bool selectionne;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final niveau = _niveauPour(score);
    final couleurScore = niveau.couleur;
    final memeEcole = candidat['memeEcole'] == true
        ? true
        : candidat['memeEcole'] == false
            ? false
            : null;
    final libelleEcole = memeEcole == true
        ? 'Même école'
        : memeEcole == false
            ? 'Autre école'
            : 'École non comparée';
    return Material(
      color: selectionne ? _CompareTheme.primarySoft : Colors.white,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        hoverColor: _CompareTheme.subtle,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selectionne
                  ? _CompareTheme.petrole
                  : _CompareTheme.border,
              width: selectionne ? 1.6 : 1,
            ),
          ),
          padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      _PhotoIdentite(
                        nom: nom,
                        largeur: 40,
                        hauteur: 48,
                        rayon: 6,
                      ),
                      Positioned(
                        left: -6,
                        top: -6,
                        child: _RangBadge(rang: rang, actif: selectionne),
                      ),
                    ],
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nom.isEmpty ? 'Identité inconnue' : nom,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _CompareTheme.ink,
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          ecole,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _CompareTheme.secondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${_formatPourcentage(score)} %',
                    style: TextStyle(
                      color: couleurScore,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  minHeight: 4,
                  value: (score / 100).clamp(0, 1),
                  backgroundColor: _CompareTheme.border,
                  color: couleurScore,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 5,
                runSpacing: 5,
                children: [
                  _Etiquette(
                    texte: libelleEcole,
                    couleur: memeEcole == true
                        ? _CompareTheme.green
                        : _CompareTheme.secondary,
                    icone: Icons.account_balance_outlined,
                  ),
                  if (resultat != null)
                    _Etiquette(
                      texte: 'Résultat $resultat',
                      couleur: _CompareTheme.petrole,
                      icone: Icons.percent_rounded,
                    ),
                  _Etiquette(
                    texte: 'Ligne ${candidat['numeroLigne'] ?? ''}',
                    couleur: _CompareTheme.secondary,
                    icone: Icons.table_rows_outlined,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatPourcentage(double value) =>
      value == value.roundToDouble()
          ? value.toStringAsFixed(0)
          : value.toStringAsFixed(1).replaceAll('.', ',');
}

_NiveauRessemblance _niveauPour(double score) {
  if (score >= 90) return _NiveauRessemblance.tresForte;
  if (score >= 70) return _NiveauRessemblance.forte;
  if (score >= 50) return _NiveauRessemblance.moyenne;
  return _NiveauRessemblance.faible;
}

class _RangBadge extends StatelessWidget {
  const _RangBadge({required this.rang, required this.actif});

  final int rang;
  final bool actif;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 20,
      height: 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: actif ? _CompareTheme.petrole : Colors.white,
        shape: BoxShape.circle,
        border: Border.all(
          color: actif ? _CompareTheme.petrole : _CompareTheme.borderStrong,
        ),
      ),
      child: Text(
        '$rang',
        style: TextStyle(
          color: actif ? Colors.white : _CompareTheme.secondary,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _Etiquette extends StatelessWidget {
  const _Etiquette({
    required this.texte,
    required this.couleur,
    required this.icone,
  });

  final String texte;
  final Color couleur;
  final IconData icone;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(5, 2, 7, 2),
      decoration: BoxDecoration(
        color: couleur.withAlpha(20),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, size: 12, color: couleur),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              texte,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: couleur,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PhotoIdentite extends StatelessWidget {
  const _PhotoIdentite({
    this.url,
    required this.nom,
    this.largeur = 120,
    this.hauteur = 150,
    this.rayon = 8,
  });

  final String? url;
  final String nom;
  final double largeur;
  final double hauteur;
  final double rayon;

  String get _initiales {
    final mots = nom
        .trim()
        .split(RegExp(r'\s+'))
        .where((mot) => mot.isNotEmpty)
        .toList();
    if (mots.isEmpty) return '';
    if (mots.length == 1) {
      final mot = mots.first;
      return mot.substring(0, mot.length >= 2 ? 2 : 1).toUpperCase();
    }
    return '${mots[0].substring(0, 1)}${mots[1].substring(0, 1)}'
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final photo = url?.trim() ?? '';
    return Container(
      width: largeur,
      height: hauteur,
      decoration: BoxDecoration(
        color: _CompareTheme.primarySoft,
        borderRadius: BorderRadius.circular(rayon),
        border: Border.all(color: _CompareTheme.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: photo.isEmpty
          ? _repli()
          : Image.network(
              photo,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return const Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                );
              },
              errorBuilder: (_, __, ___) => _repli(),
            ),
    );
  }

  Widget _repli() {
    final initiales = _initiales;
    final petit = largeur < 64;
    return Center(
      child: initiales.isEmpty
          ? Icon(
              Icons.person_outline,
              size: petit ? 20 : 40,
              color: _CompareTheme.faint,
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  initiales,
                  style: TextStyle(
                    color: _CompareTheme.petrole,
                    fontSize: petit ? 14 : 28,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (!petit) ...[
                  const SizedBox(height: 4),
                  const Text(
                    'Sans photo',
                    style: TextStyle(
                      color: _CompareTheme.faint,
                      fontSize: 11,
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _ScoreAnneau extends StatelessWidget {
  const _ScoreAnneau({required this.score, required this.compact});

  final double score;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final niveau = _niveauPour(score);
    final couleur = niveau.couleur;
    final taille = compact ? 84.0 : 112.0;
    return SizedBox(
      width: compact ? 104 : 150,
      child: Column(
        children: [
          SizedBox(
            width: taille,
            height: taille,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: (score / 100).clamp(0, 1),
                  strokeWidth: compact ? 7 : 9,
                  backgroundColor: _CompareTheme.border,
                  color: couleur,
                  strokeCap: StrokeCap.round,
                ),
                Center(
                  child: Text(
                    '${score == score.roundToDouble() ? score.toStringAsFixed(0) : score.toStringAsFixed(1).replaceAll('.', ',')} %',
                    style: TextStyle(
                      color: couleur,
                      fontSize: compact ? 17 : 21,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            niveau.libelle,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: couleur,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _TableComparaison extends StatelessWidget {
  const _TableComparaison({required this.comparaison});

  final _Comparaison comparaison;

  @override
  Widget build(BuildContext context) {
    if (comparaison.champs.isEmpty) {
      return const Text(
        'Aucun champ comparable pour ce candidat.',
        style: TextStyle(color: _CompareTheme.secondary, fontSize: 12.5),
      );
    }
    return LayoutBuilder(
      builder: (context, contraintes) {
        final etroit = contraintes.maxWidth < 520;
        const entete = TextStyle(
          color: _CompareTheme.secondary,
          fontSize: 11,
          letterSpacing: .5,
          fontWeight: FontWeight.w700,
        );
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _CompareTheme.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Container(
                color: _CompareTheme.subtle,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: etroit ? 92 : 140,
                      child: const Text('CHAMP', style: entete),
                    ),
                    const Expanded(child: Text('DEMANDE', style: entete)),
                    const SizedBox(width: 8),
                    const Expanded(child: Text('CANDIDAT', style: entete)),
                    SizedBox(
                      width: etroit ? 28 : 128,
                      child: etroit
                          ? const SizedBox.shrink()
                          : const Text('CONCORDANCE', style: entete),
                    ),
                  ],
                ),
              ),
              for (final champ in comparaison.champs)
                _LigneChamp(champ: champ, etroit: etroit),
            ],
          ),
        );
      },
    );
  }
}

class _LigneChamp extends StatelessWidget {
  const _LigneChamp({required this.champ, required this.etroit});

  final _ChampCompare champ;
  final bool etroit;

  @override
  Widget build(BuildContext context) {
    final concordance = champ.concordance;
    final ecart = concordance == _Concordance.different ||
        concordance == _Concordance.proche;
    final fond = concordance == _Concordance.different
        ? const Color(0xFFFDF1F1)
        : concordance == _Concordance.proche
            ? const Color(0xFFFFF8EA)
            : Colors.white;
    TextStyle valeur(bool candidat) => TextStyle(
          color: ecart && candidat ? concordance.couleur : _CompareTheme.ink,
          fontSize: 13,
          fontWeight: ecart && candidat ? FontWeight.w700 : FontWeight.w500,
        );
    return Container(
      decoration: BoxDecoration(
        color: fond,
        border: const Border(
          top: BorderSide(color: _CompareTheme.border),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Row(
        children: [
          SizedBox(
            width: etroit ? 92 : 140,
            child: Text(
              champ.libelle,
              style: const TextStyle(
                color: _CompareTheme.secondary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              champ.demande.isEmpty ? '—' : champ.demande,
              style: valeur(false),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              champ.candidat.isEmpty ? '—' : champ.candidat,
              style: valeur(true),
            ),
          ),
          SizedBox(
            width: etroit ? 28 : 128,
            child: etroit
                ? Tooltip(
                    message: concordance.libelle,
                    child: Icon(
                      concordance.icone,
                      size: 17,
                      color: concordance.couleur,
                    ),
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Icon(
                          concordance.icone,
                          size: 16,
                          color: concordance.couleur,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              concordance.libelle,
                              style: TextStyle(
                                color: concordance.couleur,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (champ.egalite != null)
                              Text(
                                '${champ.egalite == champ.egalite!.roundToDouble() ? champ.egalite!.toStringAsFixed(0) : champ.egalite!.toStringAsFixed(1).replaceAll('.', ',')} %',
                                style: const TextStyle(
                                  color: _CompareTheme.faint,
                                  fontSize: 10.5,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _Facteurs extends StatelessWidget {
  const _Facteurs({required this.facteurs});

  final List<Map<String, dynamic>> facteurs;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [for (final facteur in facteurs) _ligne(facteur)],
    );
  }

  Widget _ligne(Map<String, dynamic> facteur) {
    final libelle = '${facteur['champ'] ?? 'Critère'}';
    final poids = double.tryParse('${facteur['poids'] ?? ''}') ?? 0;
    final egalite = double.tryParse(
          '${facteur['egalite'] ?? ''}'.replaceAll(',', '.').replaceAll('%', ''),
        ) ??
        0;
    final points = poids * egalite / 100;
    final ratio = poids <= 0 ? null : (egalite / 100).clamp(0.0, 1.0);
    final couleur = _niveauPour(egalite).couleur;
    String nombre(double valeur) => valeur == valeur.roundToDouble()
        ? valeur.toStringAsFixed(0)
        : valeur.toStringAsFixed(1).replaceAll('.', ',');
    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  libelle,
                  style: const TextStyle(
                    color: _CompareTheme.ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '${nombre(points)} / ${nombre(poids)}',
                style: TextStyle(
                  color: couleur,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              minHeight: 6,
              value: ratio ?? (points > 0 ? 1 : 0),
              backgroundColor: _CompareTheme.border,
              color: couleur,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Correspondance ${nombre(egalite)} % — poids ${nombre(poids)}',
            style: const TextStyle(
              color: _CompareTheme.secondary,
              fontSize: 11.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _ValeursDocument extends StatelessWidget {
  const _ValeursDocument({required this.valeurs});

  final Map<String, dynamic> valeurs;

  @override
  Widget build(BuildContext context) {
    final entries = valeurs.entries
        .where((entry) => '${entry.value ?? ''}'.trim().isNotEmpty)
        .toList();
    if (entries.isEmpty) {
      return const Text(
        'Aucune valeur de résultat mappée pour ce document.',
        style: TextStyle(color: _CompareTheme.secondary, fontSize: 12.5),
      );
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: entries
          .map(
            (entry) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: _CompareTheme.subtle,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _CompareTheme.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${entry.key} : ',
                    style: const TextStyle(
                      color: _CompareTheme.secondary,
                      fontSize: 12,
                    ),
                  ),
                  Text(
                    '${entry.value}',
                    style: const TextStyle(
                      color: _CompareTheme.ink,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          )
          .toList(),
    );
  }
}

class _ComparaisonVide extends StatelessWidget {
  const _ComparaisonVide({this.aucunCandidat = false, this.chargement = false});

  final bool aucunCandidat;
  final bool chargement;

  @override
  Widget build(BuildContext context) {
    return _Carte(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 16),
        child: Column(
          children: [
            if (chargement)
              const CircularProgressIndicator()
            else
              Icon(
                aucunCandidat
                    ? Icons.person_off_outlined
                    : Icons.compare_arrows_rounded,
                size: 40,
                color: _CompareTheme.faint,
              ),
            const SizedBox(height: 12),
            Text(
              chargement
                  ? 'Recherche des correspondances…'
                  : aucunCandidat
                      ? 'Aucun élève ressemblant trouvé'
                      : 'Choisissez un candidat',
              style: const TextStyle(
                color: _CompareTheme.ink,
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              chargement
                  ? 'Le serveur compare cette demande aux résultats importés.'
                  : aucunCandidat
                      ? 'Le moteur de rapprochement n’a proposé aucun candidat pour cette archive. Vous pouvez refuser le dossier ou vérifier le mappage des colonnes.'
                      : 'Sélectionnez un candidat dans la liste pour le comparer champ par champ à la demande.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _CompareTheme.secondary,
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Carte extends StatelessWidget {
  const _Carte({required this.child, this.titre, this.sousTitre});

  final Widget child;
  final String? titre;
  final String? sousTitre;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _CompareTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (titre != null) ...[
            Text(
              titre!,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: _CompareTheme.encre,
                fontSize: 14,
              ),
            ),
            if (sousTitre != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  sousTitre!,
                  style: const TextStyle(
                    color: _CompareTheme.secondary,
                    fontSize: 12.5,
                  ),
                ),
              ),
            const SizedBox(height: 12),
          ],
          child,
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.titre,
    required this.enfant,
    this.trailing,
  });

  final String titre;
  final Widget enfant;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _CompareTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  titre,
                  style: const TextStyle(
                    color: _CompareTheme.encre,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 12),
          enfant,
        ],
      ),
    );
  }
}

class _CartePointsAttention extends StatelessWidget {
  const _CartePointsAttention({required this.points});

  final List<String> points;

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      titre: 'Points d’attention',
      trailing: points.isEmpty
          ? null
          : Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: _CompareTheme.orange.withAlpha(30),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '${points.length}',
                style: const TextStyle(
                  color: _CompareTheme.orange,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
      enfant: points.isEmpty
          ? Row(
              children: const [
                Icon(Icons.check_circle, size: 16, color: _CompareTheme.green),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Aucune anomalie signalée.',
                    style: TextStyle(
                      color: _CompareTheme.ink,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
            )
          : Column(
              children: [
                for (final point in points)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 1),
                          child: Icon(
                            Icons.warning_amber_rounded,
                            size: 16,
                            color: _CompareTheme.orange,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            point,
                            style: const TextStyle(
                              color: _CompareTheme.ink,
                              fontSize: 12.5,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class _InfoLigne extends StatelessWidget {
  const _InfoLigne({required this.label, required this.valeur});

  final String label;
  final String valeur;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: const TextStyle(
                color: _CompareTheme.secondary,
                fontSize: 12,
              ),
            ),
          ),
          Expanded(
            child: Text(
              valeur.trim().isEmpty ? '—' : valeur,
              style: const TextStyle(
                color: _CompareTheme.ink,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategorieChip extends StatelessWidget {
  const _CategorieChip({required this.label, required this.couleur});

  final String label;
  final Color couleur;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: couleur.withAlpha(24),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: couleur.withAlpha(80)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: couleur,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _Pastille extends StatelessWidget {
  const _Pastille({
    required this.texte,
    required this.couleur,
    required this.icone,
  });

  final String texte;
  final Color couleur;
  final IconData icone;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 3, 9, 3),
      decoration: BoxDecoration(
        color: couleur.withAlpha(20),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: couleur.withAlpha(80)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, size: 14, color: couleur),
          const SizedBox(width: 4),
          Text(
            texte,
            style: TextStyle(
              color: couleur,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _Bandeau extends StatelessWidget {
  const _Bandeau({required this.icone, required this.texte});

  final IconData icone;
  final String texte;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: _CompareTheme.safranSoft,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _CompareTheme.safran.withAlpha(130)),
      ),
      child: Row(
        children: [
          Icon(icone, size: 17, color: const Color(0xFF8A5A0B)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              texte,
              style: const TextStyle(
                color: Color(0xFF8A5A0B),
                fontSize: 12.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.libelle, required this.valeur});

  final String libelle;
  final String valeur;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$libelle : ',
            style: const TextStyle(color: _CompareTheme.secondary),
          ),
          TextSpan(
            text: valeur,
            style: const TextStyle(
              color: _CompareTheme.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
      style: const TextStyle(fontSize: 12),
    );
  }
}

class _MetaLigne extends StatelessWidget {
  const _MetaLigne({required this.libelle, required this.valeur});

  final String libelle;
  final String valeur;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: _Meta(libelle: libelle, valeur: valeur),
    );
  }
}
