import 'dart:math' as math;

import 'package:educ_app_admin/pages/demande_documents/demande_documents_controller.dart';
import 'package:educ_app_admin/pages/demande_documents/details_demande.dart';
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

  bool _chargement = true;
  bool _sauvegardeTarifs = false;
  bool _chargementDossier = false;
  String? _erreur;
  String _filtreStatut = '';
  String _filtreType = '';
  String _filtreEcole = '';
  String _filtreProvince = '';
  String _filtreDeposant = '';
  dynamic _selectedId;
  Map<String, dynamic>? _dossierDocument;
  List<Map<String, dynamic>> _historiqueSelectionne = [];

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
    super.dispose();
  }

  Future<void> _charger() async {
    if (mounted) {
      setState(() {
        _chargement = true;
        _erreur = null;
      });
    }
    try {
      final demandes = await _controller.fetchDemandes('');
      final tarifs = await _controller.fetchTarifsDocuments();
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
        _chargement = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _chargement = false;
        _erreur = "Chargement impossible : $e";
      });
    }
  }

  void _mettreAJourTarifs(List<Map<String, dynamic>> tarifs) {
    _tarifs = tarifs;
    final types = tarifs
        .map((tarif) => '${tarif['typeDocument'] ?? tarif['type'] ?? ''}'.trim())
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
          ? (prix == prix.roundToDouble()
              ? '${prix.toInt()}'
              : '$prix')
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
      final texte = (_prixControllers[type]?.text ?? '').trim().replaceAll(',', '.');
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
        final tarifs = await _controller.fetchTarifsDocuments();
        if (!mounted) return;
        setState(() => _mettreAJourTarifs(tarifs));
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

  DateTime? _parseDate(String raw) {
    final texte = raw.trim();
    if (texte.isEmpty) return null;
    final direct = DateTime.tryParse(texte);
    if (direct != null) return direct;
    final parts = texte.split('/');
    if (parts.length >= 3) {
      final jour = int.tryParse(parts[0]);
      final mois = int.tryParse(parts[1]);
      final annee = int.tryParse(parts[2].substring(0, parts[2].length >= 4 ? 4 : parts[2].length));
      if (jour != null && mois != null && annee != null) {
        return DateTime(annee, mois, jour);
      }
    }
    return null;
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
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F7FB),
        appBar: AppBar(
          title: const Text(
            "Admin Documents",
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF0D47A1),
          elevation: 0,
          actions: [
            IconButton(
              tooltip: "Actualiser",
              onPressed: _charger,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
          bottom: const TabBar(
            labelColor: Color(0xFF0D47A1),
            indicatorColor: Color(0xFF0D47A1),
            tabs: [
              Tab(icon: Icon(Icons.folder_copy_rounded), text: "Demandes"),
              Tab(icon: Icon(Icons.insights_rounded), text: "Statistiques"),
              Tab(icon: Icon(Icons.price_change_rounded), text: "Tarifs"),
              Tab(icon: Icon(Icons.history_rounded), text: "Activité"),
            ],
          ),
        ),
        body: _chargement
            ? const Center(child: CircularProgressIndicator())
            : _erreur != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.cloud_off, size: 42, color: Colors.grey.shade500),
                        const SizedBox(height: 10),
                        Text(_erreur!),
                        const SizedBox(height: 10),
                        OutlinedButton(
                          onPressed: _charger,
                          child: const Text("Réessayer"),
                        ),
                      ],
                    ),
                  )
                : TabBarView(
                    children: [
                      _buildDemandes(),
                      _buildStats(),
                      _buildTarifs(),
                      _buildActivite(),
                    ],
                  ),
      ),
    );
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
      final result = await _controller.envoyerDecision(
        id: document['id'],
        status: status,
        raison: raison,
        admin: _adminNom,
        matricule: _adminMatricule,
      );
      if (result == null) return false;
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
    } catch (_) {
      return false;
    }
  }

  Widget _buildDemandes() {
    final filtered = _demandesFiltrees();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 360,
          child: _buildListeDemandes(filtered),
        ),
        const VerticalDivider(width: 1),
        Expanded(child: _buildDetailsDemande()),
        const VerticalDivider(width: 1),
        SizedBox(
          width: 390,
          child: Container(
            color: const Color(0xFFF7F9FC),
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 16),
              child: _buildStatsFiltrees(filtered),
            ),
          ),
        ),
      ],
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
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Admin Documents – Demandes",
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        "Toutes les demandes, tous les agents",
                        style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: "Actualiser",
                  onPressed: _charger,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          ),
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
                ? Center(
                    child: Text(
                      "Aucune demande trouvée.",
                      style: TextStyle(color: Colors.grey.shade600),
                    ),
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
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.touch_app_outlined, size: 42, color: Colors.grey.shade400),
            const SizedBox(height: 10),
            Text(
              "Sélectionnez une demande pour voir tous les détails.",
              style: TextStyle(color: Colors.grey.shade700),
            ),
          ],
        ),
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
    int enAttente = 0;
    int validees = 0;
    int refusees = 0;
    int expirees = 0;
    final parJour = <DateTime, int>{};
    double revenus = 0;
    for (final demande in demandes) {
      final statut = _intValue(demande['valider']);
      if (statut == 0) enAttente++;
      if (statut == 1) {
        validees++;
        revenus += _prixPourType(_textValue(demande, ['documenrDemande']));
      }
      if (statut == 2) refusees++;
      if (statut == 3) expirees++;
      final date = _parseDate(_textValue(demande, ['datedemande']));
      if (date != null) {
        final jour = DateTime(date.year, date.month, date.day);
        parJour[jour] = (parJour[jour] ?? 0) + 1;
      }
    }
    final slices = [
      _ChartSlice('En attente', enAttente, const Color(0xFF3B82F6)),
      _ChartSlice('Validées', validees, const Color(0xFF10B981)),
      _ChartSlice('Refusées', refusees, const Color(0xFFEF4444)),
      _ChartSlice('Expirées', expirees, const Color(0xFFF59E0B)),
    ].where((slice) => slice.value > 0).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  "Statistiques filtrées",
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            "${demandes.length} demande(s) correspondant aux filtres",
            style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _KpiCard(
                label: "Demandes",
                value: '${demandes.length}',
                icon: Icons.folder_copy_rounded,
                color: const Color(0xFF2563EB),
              ),
              _KpiCard(
                label: "En attente",
                value: '$enAttente',
                icon: Icons.hourglass_top_rounded,
                color: const Color(0xFF3B82F6),
              ),
              _KpiCard(
                label: "Validées",
                value: '$validees',
                icon: Icons.verified_rounded,
                color: const Color(0xFF10B981),
              ),
              _KpiCard(
                label: "Refusées",
                value: '$refusees',
                icon: Icons.cancel_rounded,
                color: const Color(0xFFEF4444),
              ),
              _KpiCard(
                label: "Expirées",
                value: '$expirees',
                icon: Icons.timer_off_rounded,
                color: const Color(0xFFF59E0B),
              ),
              _KpiCard(
                label: "Revenus estimés",
                value:
                    '${revenus.toStringAsFixed(revenus == revenus.roundToDouble() ? 0 : 2)} \$',
                icon: Icons.payments_rounded,
                color: const Color(0xFF7C3AED),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: _ChartCardLarge(
            title: "Répartition par statut",
            child: Row(
              children: [
                SizedBox(
                  width: 110,
                  height: 110,
                  child: CustomPaint(painter: _DonutPainter(slices)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: slices.isEmpty
                      ? const Text("Aucune donnée")
                      : Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: slices.map((slice) {
                            final pct = demandes.isEmpty
                                ? 0
                                : (slice.value * 100 / demandes.length).round();
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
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
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                  Text(
                                    '${slice.value} ($pct%)',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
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
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: _ChartCardLarge(
            title: "Demandes par jour",
            child: SizedBox(
              height: 140,
              child: CustomPaint(
                painter: _LinePainter(parJour),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStats() {
    int enAttente = 0;
    int validees = 0;
    int refusees = 0;
    int expirees = 0;
    double revenus = 0;
    final Map<String, int> parType = {};
    final Map<String, int> parTypeValide = {};
    final Map<String, int> parProvince = {};
    final Map<DateTime, int> parJourBrut = {};

    for (final demande in _demandes) {
      final statut = _intValue(demande['valider']);
      final type = _textValue(demande, ['documenrDemande'], fallback: 'Document');
      parType[type] = (parType[type] ?? 0) + 1;
      if (statut == 0) enAttente++;
      if (statut == 1) {
        validees++;
        parTypeValide[type] = (parTypeValide[type] ?? 0) + 1;
        revenus += _prixPourType(type);
      }
      if (statut == 2) refusees++;
      if (statut == 3) expirees++;
      final province = _textValue(
        demande,
        ['provinceEducationnel', 'provinceEcole'],
        fallback: 'Non renseignée',
      );
      parProvince[province] = (parProvince[province] ?? 0) + 1;
      final date = _parseDate(_textValue(demande, ['datedemande']));
      if (date != null) {
        final jour = DateTime(date.year, date.month, date.day);
        parJourBrut[jour] = (parJourBrut[jour] ?? 0) + 1;
      }
    }

    final typesTries = parType.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final provincesTries = parProvince.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final statutSlices = [
      _ChartSlice('En attente', enAttente, const Color(0xFF3B82F6)),
      _ChartSlice('Validées', validees, const Color(0xFF10B981)),
      _ChartSlice('Refusées', refusees, const Color(0xFFEF4444)),
      _ChartSlice('Expirées', expirees, const Color(0xFFF59E0B)),
    ].where((slice) => slice.value > 0).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _KpiCard(
              label: "Total demandes",
              value: '${_demandes.length}',
              icon: Icons.folder_copy_rounded,
              color: const Color(0xFF2563EB),
            ),
            _KpiCard(
              label: "En attente",
              value: '$enAttente',
              icon: Icons.hourglass_top_rounded,
              color: const Color(0xFF3B82F6),
            ),
            _KpiCard(
              label: "Validées",
              value: '$validees',
              icon: Icons.verified_rounded,
              color: const Color(0xFF10B981),
            ),
            _KpiCard(
              label: "Refusées",
              value: '$refusees',
              icon: Icons.cancel_rounded,
              color: const Color(0xFFEF4444),
            ),
            _KpiCard(
              label: "Expirées",
              value: '$expirees',
              icon: Icons.timer_off_rounded,
              color: const Color(0xFFF59E0B),
            ),
            _KpiCard(
              label: "Revenus estimés",
              value: '${revenus.toStringAsFixed(revenus == revenus.roundToDouble() ? 0 : 2)} \$',
              icon: Icons.payments_rounded,
              color: const Color(0xFF7C3AED),
            ),
          ],
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final largeur = (constraints.maxWidth - 12) / 2;
            final charts = [
              _ChartCardLarge(
                title: "Répartition par statut",
                child: Row(
                  children: [
                    SizedBox(
                      width: 120,
                      height: 120,
                      child: CustomPaint(
                        painter: _DonutPainter(statutSlices),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: statutSlices.map((slice) {
                          final pct = _demandes.isEmpty
                              ? 0
                              : (slice.value * 100 / _demandes.length).round();
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color: slice.color,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    slice.label,
                                    style: const TextStyle(fontSize: 12.5),
                                  ),
                                ),
                                Text(
                                  '${slice.value} ($pct%)',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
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
              _ChartCardLarge(
                title: "Demandes par jour",
                child: SizedBox(
                  height: 140,
                  child: CustomPaint(
                    painter: _LinePainter(parJourBrut),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ];
            if (constraints.maxWidth < 950) {
              return Column(
                children: [
                  charts[0],
                  const SizedBox(height: 12),
                  charts[1],
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: charts[0]),
                const SizedBox(width: 12),
                Expanded(child: charts[1]),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final repartition = _carteRepartitionTypes(typesTries, parTypeValide);
            final provinces = _carteProvinces(provincesTries);
            if (constraints.maxWidth < 950) {
              return Column(
                children: [
                  repartition,
                  const SizedBox(height: 12),
                  provinces,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: repartition),
                const SizedBox(width: 12),
                Expanded(child: provinces),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _carteRepartitionTypes(
    List<MapEntry<String, int>> types,
    Map<String, int> valides,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Répartition par type de document",
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          if (types.isEmpty)
            const Text("Aucune demande.")
          else
            ...types.map((entry) {
              final valide = valides[entry.key] ?? 0;
              final pct = _demandes.isEmpty ? 0.0 : entry.value / _demandes.length;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            entry.key,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ),
                        Text(
                          '${entry.value} (validées : $valide)',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF475569),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: pct.clamp(0, 1),
                        minHeight: 6,
                        backgroundColor: const Color(0xFFE8EEF7),
                        valueColor: const AlwaysStoppedAnimation(Color(0xFF2563EB)),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _carteProvinces(List<MapEntry<String, int>> provinces) {
    final maxVal = provinces.isEmpty ? 1 : provinces.first.value;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Demandes par province éducationnelle",
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          if (provinces.isEmpty)
            const Text("Aucune demande.")
          else
            ...provinces.take(10).map((entry) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text(
                        entry.key,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 4,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: entry.value / maxVal,
                          minHeight: 7,
                          backgroundColor: const Color(0xFFE8EEF7),
                          valueColor: const AlwaysStoppedAnimation(Color(0xFF10B981)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 32,
                      child: Text(
                        '${entry.value}',
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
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

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _KpiCard(
              label: "Actions enregistrées",
              value: '${_historique.length}',
              icon: Icons.history_rounded,
              color: const Color(0xFF2563EB),
            ),
            _KpiCard(
              label: "Agents intervenus",
              value: '${agents.length}',
              icon: Icons.people_alt_rounded,
              color: const Color(0xFF7C3AED),
            ),
            _KpiCard(
              label: "Validations",
              value:
                  '${_historique.where((e) => _intValue(e['statut']) == 1).length}',
              icon: Icons.verified_rounded,
              color: const Color(0xFF10B981),
            ),
            _KpiCard(
              label: "Refus",
              value:
                  '${_historique.where((e) => _intValue(e['statut']) == 2).length}',
              icon: Icons.cancel_rounded,
              color: const Color(0xFFEF4444),
            ),
          ],
        ),
        const SizedBox(height: 14),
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
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (filtres.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              children: const [
                Icon(Icons.history_toggle_off_rounded, size: 42, color: Colors.grey),
                SizedBox(height: 8),
                Text("Aucune activité enregistrée pour le moment."),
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
                border: Border.all(color: const Color(0xFFE2E8F0)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlpha(8),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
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
                            const Icon(Icons.person_outline,
                                size: 15, color: Color(0xFF64748B)),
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
                              border: Border.all(color: const Color(0xFFE2E8F0)),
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
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFBFDBFE)),
          ),
          child: Row(
            children: const [
              Icon(Icons.info_outline, color: Color(0xFF1D4ED8)),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  "Fixez le prix total (en USD) payé par le demandeur pour chaque type de document. "
                  "Ces prix sont utilisés automatiquement dans l'application mobile.",
                  style: TextStyle(fontSize: 12.5, color: Color(0xFF1E3A8A)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (_tarifs.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 40),
            child: Center(child: Text("Aucun tarif disponible.")),
          )
        else
          ..._tarifs.map((tarif) {
            final type = '${tarif['typeDocument'] ?? tarif['type'] ?? ''}'.trim();
            final controller = _prixControllers[type];
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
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
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 130,
                    child: TextField(
                      controller: controller,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      textAlign: TextAlign.right,
                      decoration: InputDecoration(
                        labelText: "Prix (USD)",
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerRight,
          child: ElevatedButton.icon(
            onPressed: _sauvegardeTarifs || _tarifs.isEmpty ? null : _enregistrerTarifs,
            icon: _sauvegardeTarifs
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.save_rounded),
            label: Text(
              _sauvegardeTarifs ? "Enregistrement..." : "Enregistrer les prix",
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0D47A1),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            ),
          ),
        ),
      ],
    );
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

class _ChartSlice {
  const _ChartSlice(this.label, this.value, this.color);

  final String label;
  final int value;
  final Color color;
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 190,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withAlpha(45)),
        boxShadow: [
          BoxShadow(
            color: color.withAlpha(18),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withAlpha(28),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF0F172A),
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChartCardLarge extends StatelessWidget {
  const _ChartCardLarge({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  const _DonutPainter(this.slices);

  final List<_ChartSlice> slices;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    const strokeWidth = 16.0;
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
    final total = slices.fold<int>(0, (sum, slice) => sum + slice.value);
    if (total <= 0) return;
    var start = -math.pi / 2;
    for (final slice in slices) {
      final sweep = slice.value / total * math.pi * 2;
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
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) => true;
}

class _LinePainter extends CustomPainter {
  const _LinePainter(this.parJour);

  final Map<DateTime, int> parJour;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 6.0;
    const right = 6.0;
    const top = 8.0;
    const bottom = 14.0;
    final chart = Rect.fromLTRB(left, top, size.width - right, size.height - bottom);
    final gridPaint = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = chart.top + chart.height * i / 3;
      canvas.drawLine(Offset(chart.left, y), Offset(chart.right, y), gridPaint);
    }
    if (parJour.isEmpty) return;
    final jours = parJour.keys.toList()..sort();
    if (jours.length > 30) {
      jours.removeRange(0, jours.length - 30);
    }
    final valeurs = jours.map((jour) => parJour[jour] ?? 0).toList();
    final maxVal = math.max(1, valeurs.fold<int>(0, math.max));
    final points = <Offset>[];
    for (var i = 0; i < jours.length; i++) {
      final x = jours.length == 1
          ? chart.center.dx
          : chart.left + chart.width * i / (jours.length - 1);
      final y = chart.bottom - chart.height * valeurs[i] / maxVal;
      points.add(Offset(x, y));
    }
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    final area = Path.from(path)
      ..lineTo(points.last.dx, chart.bottom)
      ..lineTo(points.first.dx, chart.bottom)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x442563EB), Color(0x052563EB)],
        ).createShader(chart),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF2563EB)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeJoin = StrokeJoin.round,
    );
    for (final point in points) {
      canvas.drawCircle(point, 3, Paint()..color = Colors.white);
      canvas.drawCircle(
        point,
        3,
        Paint()
          ..color = const Color(0xFF2563EB)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8,
      );
    }
    String label(DateTime d) =>
        '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
    final painterDebut = TextPainter(
      text: TextSpan(
        text: label(jours.first),
        style: const TextStyle(fontSize: 9, color: Color(0xFF94A3B8)),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painterDebut.paint(canvas, Offset(chart.left, chart.bottom + 3));
    if (jours.length > 1) {
      final texte = label(jours.last);
      final painterFin = TextPainter(
        text: TextSpan(
          text: texte,
          style: const TextStyle(fontSize: 9, color: Color(0xFF94A3B8)),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painterFin.paint(
        canvas,
        Offset(chart.right - painterFin.width, chart.bottom + 3),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LinePainter oldDelegate) => true;
}
