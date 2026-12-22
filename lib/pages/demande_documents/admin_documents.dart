import 'package:educ_app_admin/pages/demande_documents/demande_documents_controller.dart';
import 'package:educ_app_admin/pages/demande_documents/details_demande.dart';
import 'package:educ_app_admin/pages/demande_documents/document_stats.dart';
import 'package:educ_app_admin/pages/demande_documents/resultats_import_page.dart';
import 'package:educ_app_admin/pages/demande_documents/resultat_demande_validation_dialog.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class AdminDocumentsPage extends StatefulWidget {
  final Map user;

  const AdminDocumentsPage({Key? key, required this.user}) : super(key: key);

  @override
  State<AdminDocumentsPage> createState() => _AdminDocumentsPageState();
}

class _AdminDocumentsPageState extends State<AdminDocumentsPage> {
  late final DemandeDocumentsController _controller;

  List<Map<String, dynamic>> _demandes = [];
  List<Map<String, dynamic>> _tarifs = [];
  List<Map<String, dynamic>> _historique = [];
  final Map<String, TextEditingController> _prixControllers = {};
  final TextEditingController _rechercheActivite = TextEditingController();
  final TextEditingController _rechercheDemande = TextEditingController();
  final ScrollController _statsScrollController = ScrollController();

  bool _chargement = true;
  bool _sauvegardeTarifs = false;
  bool _chargementDossier = false;
  String? _erreurChargementTarifs;
  String? _erreurDemandes;
  String _filtreStatut = '';
  String _filtreType = '';
  String _filtreEcole = '';
  String _filtreProvince = '';
  String _filtreDeposant = '';
  String _filtreResultat = '';
  dynamic _selectedId;
  Map<String, dynamic>? _dossierDocument;
  List<Map<String, dynamic>> _historiqueSelectionne = [];
  int _onglet = 0;

  @override
  void initState() {
    super.initState();
    _controller = Get.isRegistered<DemandeDocumentsController>()
        ? Get.find<DemandeDocumentsController>()
        : Get.put(DemandeDocumentsController());
    _charger();
  }

  @override
  void dispose() {
    for (final controller in _prixControllers.values) {
      controller.dispose();
    }
    _rechercheActivite.dispose();
    _rechercheDemande.dispose();
    _statsScrollController.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    if (mounted) {
      setState(() {
        _chargement = true;
        _erreurDemandes = null;
      });
    }
    List<Map<String, dynamic>> demandes = [];
    String? erreurDemandes;
    try {
      demandes = await _controller.fetchDemandes('');
    } catch (e) {
      erreurDemandes = "Chargement des demandes impossible : $e";
    }

    List<Map<String, dynamic>> tarifs;
    String? erreurChargementTarifs;
    try {
      tarifs = await _controller.fetchTarifsDocuments();
    } catch (e) {
      // Garder les tarifs modifiables pendant que l'API est indisponible.
      erreurChargementTarifs = e.toString();
      List<String> types = [];
      try {
        types = await _controller.fetchTypesDocuments();
      } catch (_) {
        types = [];
      }
      if (types.isEmpty) {
        types = demandes
            .map((demande) => _textValue(demande, ['documenrDemande']))
            .where((type) => type.isNotEmpty)
            .toSet()
            .toList();
      }
      tarifs = types
          .map((type) => <String, dynamic>{
                'typeDocument': type,
                'prix': type.toLowerCase().contains('performance') ? 1.0 : 8.0,
              })
          .toList();
    }
    List<Map<String, dynamic>> historique = [];
    try {
      historique = await _controller.fetchHistoriqueGlobal();
    } catch (_) {
      historique = [];
    }
    if (!mounted) return;
    _mettreAJourTarifs(tarifs);
    setState(() {
      _demandes = demandes;
      _historique = historique;
      _erreurChargementTarifs = erreurChargementTarifs;
      _erreurDemandes = erreurDemandes;
      _chargement = false;
    });
  }

  void _mettreAJourTarifs(List<Map<String, dynamic>> tarifs) {
    _tarifs = tarifs;
    final types = tarifs
        .map(
            (tarif) => '${tarif['typeDocument'] ?? tarif['type'] ?? ''}'.trim())
        .where((type) => type.isNotEmpty)
        .toSet();
    for (final key in _prixControllers.keys.toList()) {
      if (!types.contains(key)) {
        _prixControllers.remove(key)?.dispose();
      }
    }
    for (final tarif in tarifs) {
      final type = '${tarif['typeDocument'] ?? tarif['type'] ?? ''}'.trim();
      if (type.isEmpty) continue;
      final prix = tarif['prix'];
      final texte = prix is num
          ? (prix == prix.roundToDouble() ? '${prix.toInt()}' : '$prix')
          : '$prix';
      final controller =
          _prixControllers.putIfAbsent(type, () => TextEditingController());
      controller.text = texte;
    }
  }

  double _prixPourType(String type) {
    for (final tarif in _tarifs) {
      final libelle = '${tarif['typeDocument'] ?? tarif['type'] ?? ''}'.trim();
      if (libelle == type) {
        final prix = tarif['prix'];
        if (prix is num) return prix.toDouble();
        return double.tryParse('$prix'.replaceAll(',', '.')) ?? 0;
      }
    }
    return type.toLowerCase().contains('performance') ? 1 : 8;
  }

  Future<void> _enregistrerTarifs() async {
    final payload = <Map<String, dynamic>>[];
    for (final tarif in _tarifs) {
      final type = '${tarif['typeDocument'] ?? tarif['type'] ?? ''}'.trim();
      if (type.isEmpty) continue;
      final texte =
          (_prixControllers[type]?.text ?? '').trim().replaceAll(',', '.');
      final prix = double.tryParse(texte);
      if (prix == null || prix < 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Prix invalide pour « $type »."),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
      payload.add({'typeDocument': type, 'prix': prix});
    }
    if (payload.isEmpty) return;
    setState(() => _sauvegardeTarifs = true);
    try {
      final ok = await _controller.enregistrerTarifsDocuments(payload);
      if (!mounted) return;
      if (ok) {
        var tarifs = payload;
        try {
          tarifs = await _controller.fetchTarifsDocuments();
        } catch (_) {
          // L'enregistrement a réussi : conserver les valeurs envoyées si le
          // rafraîchissement de la liste échoue momentanément.
        }
        if (!mounted) return;
        setState(() {
          _mettreAJourTarifs(tarifs);
          _erreurChargementTarifs = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Prix des documents enregistrés."),
            backgroundColor: Colors.green,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Impossible d'enregistrer les prix."),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Erreur : $e"),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sauvegardeTarifs = false);
    }
  }

  int _intValue(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('${value ?? 0}') ?? 0;
  }

  String _textValue(Map map, List<String> keys, {String fallback = ''}) {
    for (final key in keys) {
      final value = map[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString().trim();
      }
    }
    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFFF7F9FC),
      child: Column(
        children: [
          _buildTopBar(),
          Expanded(
            child: _chargement
                ? const Center(child: CircularProgressIndicator())
                : _buildContenuOnglet(),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(
          bottom: BorderSide(color: Color(0xFFE2EAF6)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFDBEAFE)),
                ),
                child: const Icon(
                  Icons.folder_copy_outlined,
                  size: 20,
                  color: Color(0xFF1D4ED8),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Gestion des documents",
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F2A4A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "Demandes, tarifs et activité administrative",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: "Actualiser",
                onPressed: _charger,
                icon: const Icon(Icons.refresh_rounded),
                color: const Color(0xFF1D4ED8),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _NavPill(
                icon: Icons.folder_copy_rounded,
                label: "Demandes",
                badge: '${_demandes.length}',
                selected: _onglet == 0,
                onTap: () => setState(() => _onglet = 0),
              ),
              _NavPill(
                icon: Icons.insights_rounded,
                label: "Statistiques",
                selected: _onglet == 1,
                onTap: () => setState(() => _onglet = 1),
              ),
              _NavPill(
                icon: Icons.price_change_rounded,
                label: "Tarifs",
                selected: _onglet == 2,
                onTap: () => setState(() => _onglet = 2),
              ),
              _NavPill(
                icon: Icons.history_rounded,
                label: "Activité",
                badge: '${_historique.length}',
                selected: _onglet == 3,
                onTap: () => setState(() => _onglet = 3),
              ),
              _NavPill(
                icon: Icons.table_view_rounded,
                label: "Résultats",
                selected: _onglet == 4,
                onTap: () => setState(() => _onglet = 4),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildErreur(String message) {
    return Center(
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0F172A).withAlpha(12),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withAlpha(20),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.cloud_off_rounded,
                size: 28,
                color: Color(0xFFEF4444),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF334155),
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _charger,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text("Réessayer"),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContenuOnglet() {
    switch (_onglet) {
      case 1:
        return _buildStats();
      case 2:
        return _buildTarifs();
      case 3:
        return _buildActivite();
      case 4:
        return ResultatsImportPage(
          key: const ValueKey('admin-documents-resultats'),
          demandes: _demandes,
          user: widget.user,
          onChanged: _charger,
        );
      default:
        return _erreurDemandes == null
            ? _buildDemandes()
            : _buildErreur(_erreurDemandes!);
    }
  }

  Map<String, dynamic>? get _documentSelectionne {
    if (_selectedId == null) return null;
    if (_dossierDocument != null &&
        '${_dossierDocument!['id']}' == '$_selectedId') {
      return _dossierDocument;
    }
    for (final item in _demandes) {
      if ('${item['id']}' == '$_selectedId') return item;
    }
    return null;
  }

  List<Map<String, dynamic>> _demandesFiltrees() {
    final requete = _rechercheDemande.text.trim().toLowerCase();
    return _demandes.where((demande) {
      final statut = _intValue(demande['valider']);
      if (_filtreStatut.isNotEmpty && '$statut' != _filtreStatut) return false;
      if (_filtreType.isNotEmpty &&
          _textValue(demande, ['documenrDemande']).toLowerCase() !=
              _filtreType.toLowerCase()) {
        return false;
      }
      if (_filtreEcole.isNotEmpty &&
          _textValue(demande, ['ecole']).toLowerCase() !=
              _filtreEcole.toLowerCase()) {
        return false;
      }
      if (_filtreProvince.isNotEmpty &&
          _textValue(demande, ['provinceEducationnel']).toLowerCase() !=
              _filtreProvince.toLowerCase()) {
        return false;
      }
      if (_filtreDeposant.isNotEmpty) {
        final type = _textValue(demande, ['demandeurType']).toLowerCase();
        final assiste = type == 'assiste' || type == 'assisté';
        if (_filtreDeposant == 'assiste' && !assiste) return false;
        if (_filtreDeposant == 'lui_meme' && assiste) return false;
      }
      if (_filtreResultat.isNotEmpty) {
        final typeDocument = _textValue(demande, ['documenrDemande']);
        final resultatRequis =
            demande['resultatRequis'] == true ||
                documentRequiertResultat(typeDocument);
        final resultatValide = demande['resultatValide'] == true;
        if (_filtreResultat == 'requis' && !resultatRequis) return false;
        if (_filtreResultat == 'a_comparer' &&
            !(resultatRequis && statut == 0 && !resultatValide)) {
          return false;
        }
        if (_filtreResultat == 'valide' &&
            !(resultatRequis && resultatValide)) {
          return false;
        }
      }
      if (requete.isEmpty) return true;
      final haystack = [
        _textValue(demande, ['nom']),
        _textValue(demande, ['postnom']),
        _textValue(demande, ['prenom']),
        _textValue(demande, ['matricule']),
        _textValue(demande, ['documenrDemande']),
        _textValue(demande, ['ecole']),
        _textValue(demande, ['provinceEcole']),
        _textValue(demande, ['provinceEducationnel']),
        _textValue(demande, ['reference']),
        _textValue(demande, ['annee']),
        _textValue(demande, ['assistantNom']),
        '${demande['id'] ?? ''}',
      ].join(' ').toLowerCase();
      return haystack.contains(requete);
    }).toList();
  }

  List<String> _optionsDemande(String key) {
    final uniques = <String, String>{};
    for (final demande in _demandes) {
      final valeur = _textValue(demande, [key]);
      if (valeur.isNotEmpty) {
        uniques.putIfAbsent(valeur.toLowerCase(), () => valeur);
      }
    }
    final valeurs = uniques.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return valeurs;
  }

  void _resetFiltresDemandes() {
    setState(() {
      _filtreStatut = '';
      _filtreType = '';
      _filtreEcole = '';
      _filtreProvince = '';
      _filtreDeposant = '';
      _filtreResultat = '';
      _rechercheDemande.clear();
    });
  }

  Future<void> _selectionnerDemande(Map<String, dynamic> demande) async {
    final id = demande['id'];
    setState(() {
      _selectedId = id;
      _dossierDocument = demande;
      _chargementDossier = true;
      _historiqueSelectionne = _historique
          .where((item) => '${item['documentId']}' == '$id')
          .toList();
    });
    try {
      final dossier = await _controller.fetchDossier(id);
      if (!mounted || '$id' != '$_selectedId') return;
      if (dossier != null) {
        final doc = dossier['document'];
        final hist = dossier['historique'];
        setState(() {
          if (doc is Map) {
            _dossierDocument = Map<String, dynamic>.from(doc);
          }
          if (hist is List) {
            _historiqueSelectionne = hist
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList();
          }
          _chargementDossier = false;
        });
      } else {
        setState(() => _chargementDossier = false);
      }
    } catch (_) {
      if (mounted) setState(() => _chargementDossier = false);
    }
  }

  String get _adminNom {
    final parts = [
      _textValue(widget.user, ['nom']),
      _textValue(widget.user, ['postnom']),
      _textValue(widget.user, ['prenom']),
    ].where((element) => element.isNotEmpty).toList();
    if (parts.isNotEmpty) return parts.join(' ');
    return _textValue(widget.user, ['matricule'], fallback: 'Administration');
  }

  String get _adminMatricule => _textValue(widget.user, ['matricule']);

  Future<bool> _onDecision(int status, String raison) async {
    final document = _documentSelectionne;
    if (document == null) return false;
    try {
      if (status == 1 &&
          documentRequiertResultat(
            _textValue(document, ['documenrDemande']),
          )) {
        final validation =
            await _controller.fetchValidationResultat(document['id']);
        if (!mounted) return false;
        final bool dejaValide = _intValue(document['valider']) == 1;
        if (!dejaValide || validation?['action'] != 'APPROUVER') {
          final resultatValide = await showDialog<bool>(
            context: context,
            barrierDismissible: false,
            builder: (context) => ResultatDemandeValidationDialog(
              controller: _controller,
              document: document,
              user: widget.user,
            ),
          );
          if (resultatValide != true) return false;
        }
      }
      final result = await _controller.envoyerDecision(
        id: document['id'],
        status: status,
        raison: raison,
        admin: _adminNom,
        matricule: _adminMatricule,
      );
      if (result == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                  'La validation du document a échoué. Vérifiez le serveur EPST et réessayez.'),
              backgroundColor: Color(0xFFB42318),
            ),
          );
        }
        return false;
      }
      if (!mounted) return true;
      final updatedDoc = result['document'];
      final updatedHist = result['historique'];
      setState(() {
        if (updatedDoc is Map) {
          final updated = Map<String, dynamic>.from(updatedDoc);
          final index = _demandes.indexWhere(
            (item) => '${item['id']}' == '${document['id']}',
          );
          if (index >= 0) _demandes[index] = updated;
          _dossierDocument = updated;
        }
        if (updatedHist is List) {
          _historiqueSelectionne = updatedHist
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
        }
      });
      try {
        final historique = await _controller.fetchHistoriqueGlobal();
        if (mounted) setState(() => _historique = historique);
      } catch (_) {}
      return true;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$error'),
            backgroundColor: const Color(0xFFB42318),
            duration: const Duration(seconds: 6),
          ),
        );
      }
      return false;
    }
  }

  Widget _buildDemandes() {
    final filtered = _demandesFiltrees();
    return LayoutBuilder(
      builder: (context, constraints) {
        final double listWidth = constraints.maxWidth < 1250 ? 320.0 : 360.0;
        final double statsWidth =
            (constraints.maxWidth * 0.32).clamp(340.0, 460.0).toDouble();
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: listWidth,
              child: _buildListeDemandes(filtered),
            ),
            const VerticalDivider(width: 1),
            Expanded(
              child: ColoredBox(
                color: Colors.white,
                child: _buildDetailsDemande(),
              ),
            ),
            const VerticalDivider(width: 1),
            SizedBox(
              width: statsWidth,
              child: Container(
                color: const Color(0xFFF7F9FC),
                child: Scrollbar(
                  controller: _statsScrollController,
                  thumbVisibility: true,
                  interactive: true,
                  child: SingleChildScrollView(
                    controller: _statsScrollController,
                    primary: false,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 16),
                    child: _buildStatsFiltrees(filtered),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildListeDemandes(List<Map<String, dynamic>> filtered) {
    final typeOptions = _optionsDemande('documenrDemande');
    final ecoleOptions = _optionsDemande('ecole');
    final provinceOptions = _optionsDemande('provinceEducationnel');

    return Container(
      color: const Color(0xFFF7F9FC),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _rechercheDemande,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: "Rechercher demandeur, référence, école...",
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Column(
              children: [
                _FiltreSelect(
                  label: "Statut de validation",
                  value: _filtreStatut,
                  allLabel: "Tous les statuts",
                  options: const [
                    _OptionFiltre('0', 'En attente'),
                    _OptionFiltre('1', 'Validées'),
                    _OptionFiltre('2', 'Refusées'),
                    _OptionFiltre('3', 'Expirées'),
                  ],
                  onChanged: (value) => setState(() => _filtreStatut = value),
                ),
                const SizedBox(height: 8),
                _FiltreSelect(
                  label: "Type de document",
                  value: _filtreType,
                  allLabel: "Tous les documents",
                  options: typeOptions
                      .map((value) => _OptionFiltre(value, value))
                      .toList(),
                  onChanged: (value) => setState(() => _filtreType = value),
                ),
                const SizedBox(height: 8),
                _FiltreSelect(
                  label: "École",
                  value: _filtreEcole,
                  allLabel: "Toutes les écoles",
                  options: ecoleOptions
                      .map((value) => _OptionFiltre(value, value))
                      .toList(),
                  onChanged: (value) => setState(() => _filtreEcole = value),
                ),
                const SizedBox(height: 8),
                _FiltreSelect(
                  label: "Province éducationnelle",
                  value: _filtreProvince,
                  allLabel: "Toutes les provinces",
                  options: provinceOptions
                      .map((value) => _OptionFiltre(value, value))
                      .toList(),
                  onChanged: (value) => setState(() => _filtreProvince = value),
                ),
                const SizedBox(height: 8),
                _FiltreSelect(
                  label: "Déposant",
                  value: _filtreDeposant,
                  allLabel: "Tous les déposants",
                  options: const [
                    _OptionFiltre('lui_meme', 'Lui-même'),
                    _OptionFiltre('assiste', 'En assistance'),
                  ],
                  onChanged: (value) => setState(() => _filtreDeposant = value),
                ),
                const SizedBox(height: 8),
                _FiltreSelect(
                  label: "Résultats",
                  value: _filtreResultat,
                  allLabel: "Toutes les demandes",
                  options: const [
                    _OptionFiltre('requis', 'Résultat requis'),
                    _OptionFiltre('a_comparer', 'Résultat à comparer'),
                    _OptionFiltre('valide', 'Résultat validé'),
                  ],
                  onChanged: (value) => setState(() => _filtreResultat = value),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _resetFiltresDemandes,
                    icon: const Icon(Icons.filter_alt_off, size: 18),
                    label: const Text("Réinitialiser"),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                "${filtered.length} demande(s) sur ${_demandes.length}",
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey.shade700,
                ),
              ),
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? const _EmptyState(
                    icon: Icons.folder_off_outlined,
                    text: "Aucune demande trouvée.",
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 4),
                    itemBuilder: (_, index) =>
                        _buildDemandeTile(filtered[index]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildDemandeTile(Map<String, dynamic> demande) {
    final selected = '${demande['id']}' == '$_selectedId';
    final statut = _intValue(demande['valider']);
    final type = _textValue(demande, ['documenrDemande'], fallback: 'Document');
    final nom = [
      _textValue(demande, ['nom']),
      _textValue(demande, ['postnom']),
      _textValue(demande, ['prenom']),
    ].where((element) => element.isNotEmpty).join(' ');
    final ecole = _textValue(demande, ['ecole']);
    final date = _textValue(demande, ['datedemande']);
    final couleur = _statutCouleur(statut);
    final assiste = ['assiste', 'assisté']
            .contains(_textValue(demande, ['demandeurType']).toLowerCase()) &&
        _textValue(demande, ['demandeurType']).isNotEmpty;
    final hasProcuration = demande['hasProcuration'] == true;
    final resultatRequis =
        demande['resultatRequis'] == true || documentRequiertResultat(type);
    final resultatValide = demande['resultatValide'] == true;

    return Material(
      color: selected ? Colors.blue.shade50 : Colors.white,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _selectionnerDemande(demande),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: selected ? Colors.blue.shade700 : couleur,
                child: const Icon(
                  Icons.description_outlined,
                  size: 20,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      type,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      nom.isEmpty ? 'Demandeur inconnu' : nom,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.grey.shade700),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        _BadgeStatutDocument(statut: statut),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            date,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (ecole.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        ecole,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                    if (assiste) ...[
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.purple.shade50,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.purple.shade200),
                        ),
                        child: Text(
                          "Déposée en assistance",
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Colors.purple.shade700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: hasProcuration
                              ? Colors.green.shade50
                              : Colors.red.shade50,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: hasProcuration
                                ? Colors.green.shade200
                                : Colors.red.shade200,
                          ),
                        ),
                        child: Text(
                          hasProcuration
                              ? "Procuration jointe"
                              : "Procuration manquante",
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: hasProcuration
                                ? Colors.green.shade800
                                : Colors.red.shade700,
                          ),
                        ),
                      ),
                    ],
                    if (resultatRequis && statut == 0) ...[
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: resultatValide
                              ? Colors.green.shade50
                              : Colors.orange.shade50,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: resultatValide
                                ? Colors.green.shade200
                                : Colors.orange.shade200,
                          ),
                        ),
                        child: Text(
                          resultatValide
                              ? "Résultat validé"
                              : "Résultat à comparer",
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: resultatValide
                                ? Colors.green.shade800
                                : Colors.orange.shade800,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailsDemande() {
    final document = _documentSelectionne;
    if (document == null) {
      return const _EmptyState(
        icon: Icons.touch_app_outlined,
        text:
            "Sélectionnez une demande pour voir toutes les informations, les pièces jointes et le traitement.",
      );
    }
    return DetailsDemande(
      key: ValueKey('${document['id']}'),
      document: document,
      historique: _historiqueSelectionne,
      user: widget.user,
      loadingDossier: _chargementDossier,
      onDecision: _onDecision,
      onRefresh: () => _selectionnerDemande(document),
    );
  }

  Widget _buildStatsFiltrees(List<Map<String, dynamic>> demandes) {
    return DocumentStatsPanel(
      key: ValueKey(
        'doc-stats-filtrees-$_filtreStatut-$_filtreType-$_filtreEcole-'
        '$_filtreProvince-$_filtreDeposant-$_filtreResultat',
      ),
      title: "Statistiques filtrées",
      subtitle: "${demandes.length} demande(s) correspondant aux filtres",
      demandes: demandes,
      prixPourType: _prixPourType,
      compact: true,
    );
  }

  Widget _buildStats() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: DocumentStatsPanel(
        key: const ValueKey('doc-stats-global'),
        title: "Statistiques des demandes de documents",
        subtitle:
            "${_demandes.length} demande(s) • ${_tarifs.length} type(s) tarifé(s)",
        demandes: _demandes,
        prixPourType: _prixPourType,
        compact: false,
        showDetails: true,
      ),
    );
  }

  String _statutLabel(int statut) {
    switch (statut) {
      case 1:
        return 'Validée';
      case 2:
        return 'Refusée';
      case 3:
        return 'Expirée';
      default:
        return 'En attente';
    }
  }

  Color _statutCouleur(int statut) {
    switch (statut) {
      case 1:
        return const Color(0xFF10B981);
      case 2:
        return const Color(0xFFEF4444);
      case 3:
        return const Color(0xFFF59E0B);
      default:
        return const Color(0xFF3B82F6);
    }
  }

  IconData _actionIcone(String action, int statut) {
    final texte = action.toLowerCase();
    if (texte.contains('refus')) return Icons.cancel_rounded;
    if (texte.contains('valid')) return Icons.verified_rounded;
    if (texte.contains('expir')) return Icons.timer_off_rounded;
    if (texte.contains('soumis') || texte.contains('demande')) {
      return Icons.upload_file_rounded;
    }
    if (statut == 1) return Icons.verified_rounded;
    if (statut == 2) return Icons.cancel_rounded;
    if (statut == 3) return Icons.timer_off_rounded;
    return Icons.history_rounded;
  }

  Widget _buildActivite() {
    final requete = _rechercheActivite.text.trim().toLowerCase();
    final filtres = _historique.where((item) {
      if (requete.isEmpty) return true;
      final haystack = [
        _textValue(item, ['action']),
        _textValue(item, ['auteur']),
        _textValue(item, ['auteurMatricule']),
        _textValue(item, ['typeDocument']),
        _textValue(item, ['referenceDocument', 'reference']),
        _textValue(item, ['demandeur']),
        _textValue(item, ['ecole']),
        _textValue(item, ['raison']),
      ].join(' ').toLowerCase();
      return haystack.contains(requete);
    }).toList();

    final agents = <String>{};
    for (final item in _historique) {
      final auteur = _textValue(item, ['auteur']);
      if (auteur.isNotEmpty) agents.add(auteur);
    }
    final validations =
        _historique.where((e) => _intValue(e['statut']) == 1).length;
    final refus = _historique.where((e) => _intValue(e['statut']) == 2).length;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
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
          child: Column(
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
                      Icons.history_rounded,
                      color: Colors.white,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Journal d'activité",
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F2A4A),
                          ),
                        ),
                        Text(
                          "${_historique.length} action(s) • ${agents.length} agent(s) intervenu(s)",
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final bool narrow = constraints.maxWidth < 760;
                  final double width = narrow
                      ? (constraints.maxWidth - 8) / 2
                      : (constraints.maxWidth - 24) / 4;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _KpiCard(
                        width: width,
                        label: "Actions enregistrées",
                        value: '${_historique.length}',
                        icon: Icons.history_rounded,
                        color: const Color(0xFF2563EB),
                      ),
                      _KpiCard(
                        width: width,
                        label: "Agents intervenus",
                        value: '${agents.length}',
                        icon: Icons.people_alt_rounded,
                        color: const Color(0xFF7C3AED),
                      ),
                      _KpiCard(
                        width: width,
                        label: "Validations",
                        value: '$validations',
                        icon: Icons.verified_rounded,
                        color: const Color(0xFF10B981),
                      ),
                      _KpiCard(
                        width: width,
                        label: "Refus",
                        value: '$refus',
                        icon: Icons.cancel_rounded,
                        color: const Color(0xFFEF4444),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _rechercheActivite,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: "Rechercher agent, action, référence, demandeur...",
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: Colors.white,
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (filtres.isEmpty)
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: const Color(0xFF2563EB).withAlpha(18),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.history_toggle_off_rounded,
                    size: 28,
                    color: Color(0xFF2563EB),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  "Aucune activité enregistrée pour le moment.",
                  style: TextStyle(color: Color(0xFF64748B)),
                ),
              ],
            ),
          )
        else
          ...filtres.map((item) {
            final action = _textValue(
              item,
              ['action'],
              fallback: _statutLabel(_intValue(item['statut'])),
            );
            final statut = _intValue(item['statut']);
            final couleur = _statutCouleur(statut);
            final auteur = _textValue(
              item,
              ['auteur'],
              fallback: 'Administration',
            );
            final matricule = _textValue(item, ['auteurMatricule']);
            final date = _textValue(item, ['date']);
            final type = _textValue(item, ['typeDocument']);
            final reference = _textValue(
              item,
              ['referenceDocument', 'reference'],
            );
            final demandeur = _textValue(item, ['demandeur']);
            final ecole = _textValue(item, ['ecole']);
            final raison = _textValue(item, ['raison']);
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2EAF6)),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0F172A).withAlpha(10),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: couleur.withAlpha(24),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      _actionIcone(action, statut),
                      color: couleur,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                action,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                            ),
                            if (date.isNotEmpty)
                              Text(
                                date,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            const Icon(
                              Icons.person_outline,
                              size: 15,
                              color: Color(0xFF64748B),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                matricule.isEmpty
                                    ? auteur
                                    : "$auteur (matricule : $matricule)",
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF334155),
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: couleur.withAlpha(22),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                _statutLabel(statut),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: couleur,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (type.isNotEmpty ||
                            reference.isNotEmpty ||
                            demandeur.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            [
                              if (type.isNotEmpty) type,
                              if (reference.isNotEmpty) 'Réf. $reference',
                              if (demandeur.isNotEmpty) demandeur,
                              if (ecole.isNotEmpty) ecole,
                            ].join(' • '),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF475569),
                            ),
                          ),
                        ],
                        if (raison.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Text(
                              "Observation : $raison",
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF334155),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget _buildTarifs() {
    final prix = <double>[];
    for (final tarif in _tarifs) {
      final type = '${tarif['typeDocument'] ?? tarif['type'] ?? ''}'.trim();
      if (type.isEmpty) continue;
      final texte =
          (_prixControllers[type]?.text ?? '').trim().replaceAll(',', '.');
      final valeur = double.tryParse(texte);
      if (valeur != null && valeur >= 0) prix.add(valeur);
    }
    double minPrix = 0;
    double maxPrix = 0;
    double moyenne = 0;
    if (prix.isNotEmpty) {
      minPrix = prix.first;
      maxPrix = prix.first;
      double somme = 0;
      for (final valeur in prix) {
        if (valeur < minPrix) minPrix = valeur;
        if (valeur > maxPrix) maxPrix = valeur;
        somme += valeur;
      }
      moyenne = somme / prix.length;
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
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
          child: Column(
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
                      Icons.price_change_rounded,
                      color: Colors.white,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Tarifs des documents",
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F2A4A),
                          ),
                        ),
                        Text(
                          "${_tarifs.length} type(s) de document configuré(s) • prix utilisés sur mobile",
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final bool narrow = constraints.maxWidth < 760;
                  final double width = narrow
                      ? (constraints.maxWidth - 8) / 2
                      : (constraints.maxWidth - 24) / 4;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _KpiCard(
                        width: width,
                        label: "Types tarifés",
                        value: '${_tarifs.length}',
                        icon: Icons.description_outlined,
                        color: const Color(0xFF2563EB),
                      ),
                      _KpiCard(
                        width: width,
                        label: "Prix minimum",
                        value: '${_formatPrix(minPrix)} \$',
                        icon: Icons.trending_down_rounded,
                        color: const Color(0xFF10B981),
                      ),
                      _KpiCard(
                        width: width,
                        label: "Prix maximum",
                        value: '${_formatPrix(maxPrix)} \$',
                        icon: Icons.trending_up_rounded,
                        color: const Color(0xFFF59E0B),
                      ),
                      _KpiCard(
                        width: width,
                        label: "Prix moyen",
                        value: '${_formatPrix(moyenne)} \$',
                        icon: Icons.calculate_rounded,
                        color: const Color(0xFF7C3AED),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFBFDBFE)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      color: Color(0xFF1D4ED8),
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        "Fixez le prix total (en USD) payé par le demandeur pour chaque type de document. "
                        "Ces prix sont utilisés automatiquement dans l'application mobile.",
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF1E3A8A),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_erreurChargementTarifs != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF7ED),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFED7AA)),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        color: Color(0xFFC2410C),
                        size: 20,
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          "Les tarifs enregistrés n'ont pas pu être chargés. "
                          "Vous pouvez modifier les valeurs affichées et tenter de les enregistrer. "
                          "Détail : $_erreurChargementTarifs",
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFF9A3412),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (_tarifs.isEmpty)
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: const Center(
              child: Text(
                "Aucun tarif disponible.",
                style: TextStyle(color: Color(0xFF64748B)),
              ),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final int colonnes = constraints.maxWidth >= 1250
                  ? 3
                  : (constraints.maxWidth >= 820 ? 2 : 1);
              final double cardWidth =
                  (constraints.maxWidth - (colonnes - 1) * 12) / colonnes;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: _tarifs.map((tarif) {
                  final type =
                      '${tarif['typeDocument'] ?? tarif['type'] ?? ''}'.trim();
                  final controller = _prixControllers[type];
                  return SizedBox(
                    width: cardWidth,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE2EAF6)),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF0F172A).withAlpha(10),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: const Color(0xFF2563EB).withAlpha(22),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.description_outlined,
                              size: 19,
                              color: Color(0xFF2563EB),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              type,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          SizedBox(
                            width: 120,
                            child: TextField(
                              controller: controller,
                              enabled: !_sauvegardeTarifs,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              textAlign: TextAlign.right,
                              decoration: InputDecoration(
                                labelText: "Prix",
                                suffixText: "\$",
                                isDense: true,
                                filled: true,
                                fillColor: const Color(0xFFF8FAFC),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide: const BorderSide(
                                    color: Color(0xFFE2E8F0),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerRight,
          child: ElevatedButton.icon(
            onPressed: _sauvegardeTarifs || _tarifs.isEmpty
                ? null
                : _enregistrerTarifs,
            icon: _sauvegardeTarifs
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.save_rounded, size: 19),
            label: Text(
              _sauvegardeTarifs ? "Enregistrement..." : "Enregistrer les prix",
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0D47A1),
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
      ],
    );
  }

  String _formatPrix(double value) {
    return value.toStringAsFixed(value == value.roundToDouble() ? 0 : 2);
  }
}

class _OptionFiltre {
  const _OptionFiltre(this.value, this.label);

  final String value;
  final String label;
}

class _FiltreSelect extends StatelessWidget {
  const _FiltreSelect({
    required this.label,
    required this.value,
    required this.allLabel,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final String value;
  final String allLabel;
  final List<_OptionFiltre> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final items = <_OptionFiltre>[
      _OptionFiltre('', allLabel),
      ...options,
    ];
    final current = items.any((item) => item.value == value) ? value : '';
    return DropdownButtonFormField<String>(
      key: ValueKey('$label-$current'),
      initialValue: current,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
      ),
      items: items
          .map((item) => DropdownMenuItem<String>(
                value: item.value,
                child: Text(
                  item.label,
                  overflow: TextOverflow.ellipsis,
                ),
              ))
          .toList(),
      onChanged: (newValue) => onChanged(newValue ?? ''),
    );
  }
}

class _BadgeStatutDocument extends StatelessWidget {
  const _BadgeStatutDocument({required this.statut});

  final int statut;

  @override
  Widget build(BuildContext context) {
    String label;
    Color color;
    switch (statut) {
      case 1:
        label = 'Validée';
        color = const Color(0xFF10B981);
        break;
      case 2:
        label = 'Refusée';
        color = const Color(0xFFEF4444);
        break;
      case 3:
        label = 'Expirée';
        color = const Color(0xFFF59E0B);
        break;
      default:
        label = 'En attente';
        color = const Color(0xFF3B82F6);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withAlpha(22),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withAlpha(70)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.width = 190,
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

class _NavPill extends StatelessWidget {
  const _NavPill({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final Widget content = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: selected ? const Color(0xFFEFF6FF) : Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: selected ? const Color(0xFF93C5FD) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 17,
            color: selected ? const Color(0xFF1D4ED8) : const Color(0xFF475569),
          ),
          const SizedBox(width: 7),
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color:
                  selected ? const Color(0xFF1D4ED8) : const Color(0xFF334155),
            ),
          ),
          if (badge != null && badge!.isNotEmpty) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: selected
                    ? const Color(0xFFD6E8FF)
                    : const Color(0xFF2563EB).withAlpha(18),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                badge!,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF2563EB),
                ),
              ),
            ),
          ],
        ],
      ),
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: content,
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: const Color(0xFF2563EB).withAlpha(16),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 32, color: const Color(0xFF2563EB)),
            ),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF64748B)),
            ),
          ],
        ),
      ),
    );
  }
}
