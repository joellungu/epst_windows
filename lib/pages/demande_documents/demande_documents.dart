import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'demande_documents_controller.dart';
import 'details_demande.dart';
import 'resultat_demande_validation_dialog.dart';

class DemandeDocuments extends StatefulWidget {
  final Map user;

  const DemandeDocuments(this.user, {Key? key}) : super(key: key);

  @override
  State<DemandeDocuments> createState() => _DemandeDocumentsState();
}

class _DemandeDocumentsState extends State<DemandeDocuments> {
  static const List<String> _typesDocumentsSecours = [
    "Attestation d'équivalence",
    "Attestation de non délivrance de diplôme",
    "Attestation reussite (EXETAT)",
    "Brevet de spécialisation professionnelle et pédagogique",
    "Brevet professionnel",
    "Bulletin scolaire",
    "Certificat d'aptitude professionnelle en enseignement",
    "Certificat d'étude primaire",
    "Certificat de réussite à l'examen d'état",
    "Diplôme d'aptitude professionnelle",
    "Diplôme d'etat",
    "Note d'acquis de droit",
    "Performance par épreuve et par établissement",
    "Releve de côtes",
  ];

  static const Set<String> _typesMasques = {
    "attestation de n.d.d",
  };

  final DemandeDocumentsController _controller =
      Get.find<DemandeDocumentsController>();
  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> _demandes = [];
  List<String> _typesDocuments = [];
  List<String> _ecoles = [];
  bool _loading = true;
  String? _error;

  String _statusFilter = '';
  String _typeFilter = '';
  String _schoolFilter = '';
  String _educationProvinceFilter = '';

  dynamic _selectedId;
  Map<String, dynamic>? _dossier;
  bool _loadingDossier = false;

  @override
  void initState() {
    super.initState();
    _loadDemandes(showLoading: false);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadDemandes({bool showLoading = true}) async {
    if (showLoading && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final role = int.tryParse('${widget.user['role']}') ?? -1;
      final province =
          (role == 0 || role == 22) ? '' : '${widget.user['province'] ?? ''}';
      final list = await _controller.fetchDemandes(province);
      List<String> types = [];
      try {
        types = await _controller.fetchTypesDocuments();
      } catch (_) {
        types = [];
      }
      types = types
          .where((type) => !_typesMasques.contains(type.trim().toLowerCase()))
          .toList();
      if (types.isEmpty) {
        final fromDemandes = _typesFromDemandes(list);
        types = <String>{
          ..._typesDocumentsSecours,
          ...fromDemandes,
        }.where((type) => !_typesMasques.contains(type.trim().toLowerCase())).toList();
      }

      final Map<String, String> uniqueSchools = {};
      for (final demande in list) {
        final ecole = demandeText(demande, ['ecole']);
        if (ecole.isNotEmpty) {
          uniqueSchools.putIfAbsent(ecole.toLowerCase(), () => ecole);
        }
      }
      final sortedSchools = uniqueSchools.values.toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

      if (!mounted) return;
      setState(() {
        _demandes = list;
        _typesDocuments = types;
        _ecoles = sortedSchools;
        _loading = false;
        _error = null;
        if (_selectedId != null &&
            !_demandes.any((item) => '${item['id']}' == '$_selectedId')) {
          _selectedId = null;
          _dossier = null;
        }
      });
      if (_selectedId != null) {
        await _loadDossier(_selectedId, silent: true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = "Chargement impossible: $e";
      });
    }
  }

  Future<void> _selectDemande(Map<String, dynamic> demande) async {
    final id = demande['id'];
    setState(() {
      _selectedId = id;
      _dossier = null;
      _loadingDossier = true;
    });
    await _loadDossier(id);
  }

  Future<void> _loadDossier(dynamic id, {bool silent = false}) async {
    if (!silent && mounted) {
      setState(() => _loadingDossier = true);
    }
    try {
      final dossier = await _controller.fetchDossier(id);
      if (!mounted || '$id' != '$_selectedId') return;
      setState(() {
        _dossier = dossier;
        _loadingDossier = false;
      });
    } catch (_) {
      if (!mounted || '$id' != '$_selectedId') return;
      setState(() => _loadingDossier = false);
    }
  }

  Map<String, dynamic>? get _selectedDocument {
    if (_selectedId == null) return null;
    final dossierDocument = _dossier?['document'];
    if (dossierDocument is Map) {
      return Map<String, dynamic>.from(dossierDocument);
    }
    for (final item in _demandes) {
      if ('${item['id']}' == '$_selectedId') {
        return item;
      }
    }
    return null;
  }

  List<Map<String, dynamic>> get _selectedHistorique {
    final raw = _dossier?['historique'];
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
    return [];
  }

  String get _adminName {
    final user = widget.user;
    final parts = [
      demandeText(user, ['nom']),
      demandeText(user, ['postnom']),
      demandeText(user, ['prenom']),
    ].where((element) => element.isNotEmpty).toList();
    if (parts.isNotEmpty) {
      return parts.join(' ');
    }
    final fallback = demandeText(user, ['matricule']);
    return fallback.isEmpty ? 'Administrateur' : fallback;
  }

  String get _adminMatricule => demandeText(widget.user, ['matricule']);

  Future<void> _refreshSelected() async {
    await _loadDemandes(showLoading: false);
  }

  Future<bool> _onDecision(int status, String raison) async {
    final current = _selectedDocument;
    if (current == null) return false;

    try {
      if (status == 1 &&
          documentRequiertResultat(
            demandeText(current, ['documenrDemande']),
          )) {
        final validation =
            await _controller.fetchValidationResultat(current['id']);
        if (!mounted) return false;
        if (validation?['action'] != 'APPROUVER') {
          final resultatValide = await showDialog<bool>(
            context: context,
            barrierDismissible: false,
            builder: (context) => ResultatDemandeValidationDialog(
              controller: _controller,
              document: current,
              user: widget.user,
            ),
          );
          if (resultatValide != true) return false;
        }
      }

      final result = await _controller.envoyerDecision(
        id: current['id'],
        status: status,
        raison: raison,
        admin: _adminName,
        matricule: _adminMatricule,
      );
      if (result == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Impossible d'enregistrer la décision."),
              backgroundColor: Colors.red,
            ),
          );
        }
        return false;
      }

      if (!mounted) return true;
      final updatedDocument = result['document'];
      final updatedHistorique = result['historique'];
      setState(() {
        if (updatedDocument is Map) {
          final updated = Map<String, dynamic>.from(updatedDocument);
          final index = _demandes.indexWhere(
            (item) => '${item['id']}' == '${current['id']}',
          );
          if (index >= 0) {
            _demandes[index] = updated;
          }
          _dossier = {
            'document': updated,
            'historique': updatedHistorique is List
                ? updatedHistorique
                    .whereType<Map>()
                    .map((item) => Map<String, dynamic>.from(item))
                    .toList()
                : <Map<String, dynamic>>[],
          };
        }
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            status == 1
                ? "Demande validée avec succès."
                : "Demande refusée.",
          ),
          backgroundColor: status == 1 ? Colors.green : Colors.red,
        ),
      );
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Erreur: $e"),
            backgroundColor: Colors.red,
          ),
        );
      }
      return false;
    }
  }

  List<Map<String, dynamic>> _filteredDemandes() {
    final query = _searchController.text.trim().toLowerCase();
    return _demandes.where((demande) {
      final status = demandeInt(demande['valider']);
      if (_statusFilter.isNotEmpty && '$status' != _statusFilter) {
        return false;
      }
      if (_typeFilter.isNotEmpty &&
          demandeText(demande, ['documenrDemande']).toLowerCase() !=
              _typeFilter.toLowerCase()) {
        return false;
      }
      if (_schoolFilter.isNotEmpty &&
          demandeText(demande, ['ecole']).toLowerCase() !=
              _schoolFilter.toLowerCase()) {
        return false;
      }
      if (_educationProvinceFilter.isNotEmpty &&
          demandeText(demande, ['provinceEducationnel']).toLowerCase() !=
              _educationProvinceFilter.toLowerCase()) {
        return false;
      }

      if (query.isEmpty) return true;
      final haystack = [
        demandeText(demande, ['nom']),
        demandeText(demande, ['postnom']),
        demandeText(demande, ['prenom']),
        demandeText(demande, ['matricule']),
        demandeText(demande, ['documenrDemande']),
        demandeText(demande, ['ecole']),
        demandeText(demande, ['provinceEcole']),
        demandeText(demande, ['provinceEducationnel']),
        demandeText(demande, ['reference']),
        demandeText(demande, ['annee']),
        '${demande['id'] ?? ''}',
      ].join(' ').toLowerCase();
      return haystack.contains(query);
    }).toList();
  }

  List<String> _typesFromDemandes(List<Map<String, dynamic>> demandes) {
    final values = demandes
        .map((demande) => demandeText(demande, ['documenrDemande']))
        .where((value) => value.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return values;
  }

  List<_FilterOption> _optionsFor(String key) {
    final Map<String, String> unique = {};
    for (final demande in _demandes) {
      final value = demandeText(demande, [key]);
      if (value.isNotEmpty) {
        unique.putIfAbsent(value.toLowerCase(), () => value);
      }
    }
    final values = unique.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return values.map((value) => _FilterOption(value, value)).toList();
  }

  void _resetFilters() {
    setState(() {
      _statusFilter = '';
      _typeFilter = '';
      _schoolFilter = '';
      _educationProvinceFilter = '';
      _searchController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        children: [
          SizedBox(
            width: 360,
            child: _buildListPane(),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: _buildDetailsPane()),
        ],
      ),
    );
  }

  Widget _buildListPane() {
    final filtered = _filteredDemandes();
    final typeOptions = _typesDocuments
        .map((value) => _FilterOption(value, value))
        .toList();
    final provinceOptions = _optionsFor('provinceEducationnel');

    return Container(
      color: const Color(0xFFF7F9FC),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 4),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    "Demandes de documents",
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: "Actualiser",
                  onPressed: () => _loadDemandes(),
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: "Rechercher demandeur, ecole, matricule",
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
                _FilterDropdown(
                  label: "Statut de validation",
                  value: _statusFilter,
                  allLabel: "Tous les statuts",
                  options: const [
                    _FilterOption('0', 'En attente'),
                    _FilterOption('1', 'Validées'),
                    _FilterOption('2', 'Refusées'),
                    _FilterOption('3', 'Expirées'),
                  ],
                  onChanged: (value) =>
                      setState(() => _statusFilter = value),
                ),
                const SizedBox(height: 8),
                _FilterDropdown(
                  label: "Type de document",
                  value: _typeFilter,
                  allLabel: "Tous les documents",
                  options: typeOptions,
                  onChanged: (value) => setState(() => _typeFilter = value),
                ),
                const SizedBox(height: 8),
                _SchoolPickerField(
                  label: "Ecole",
                  value: _schoolFilter,
                  allLabel: "Toutes les ecoles",
                  schools: _ecoles,
                  onChanged: (value) => setState(() => _schoolFilter = value),
                ),
                const SizedBox(height: 8),
                _FilterDropdown(
                  label: "Province educationnelle",
                  value: _educationProvinceFilter,
                  allLabel: "Toutes les provinces",
                  options: provinceOptions,
                  onChanged: (value) =>
                      setState(() => _educationProvinceFilter = value),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _resetFilters,
                    icon: const Icon(Icons.filter_alt_off, size: 18),
                    label: const Text("Reinitialiser"),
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
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? _EmptyState(
                        icon: Icons.cloud_off,
                        text: _error!,
                      )
                    : filtered.isEmpty
                        ? const _EmptyState(
                            icon: Icons.folder_copy_outlined,
                            text: "Aucune demande trouvee.",
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 4),
                            itemBuilder: (context, index) {
                              return _buildDemandeTile(filtered[index]);
                            },
                          ),
          ),
        ],
      ),
    );
  }

  Widget _buildDemandeTile(Map<String, dynamic> demande) {
    final selected = '${demande['id']}' == '$_selectedId';
    final status = demandeInt(demande['valider']);
    final type = demandeText(
      demande,
      ['documenrDemande'],
      fallback: 'Document',
    );
    final nom = demandeFullName(demande);
    final ecole = demandeText(demande, ['ecole']);
    final date = demandeText(demande, ['datedemande']);
    final color = demandeStatusColor(status);

    return Material(
      color: selected ? Colors.blue.shade50 : Colors.white,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _selectDemande(demande),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: selected ? Colors.blue.shade700 : color,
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
                        DemandeStatusBadge(status: status),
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
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailsPane() {
    final document = _selectedDocument;
    if (document == null) {
      return const ColoredBox(
        color: Colors.white,
        child: _EmptyState(
          icon: Icons.touch_app_outlined,
          text:
              "Sélectionnez une demande pour voir tous les détails, la validation et son historique.",
        ),
      );
    }

    return ColoredBox(
      color: Colors.white,
      child: DetailsDemande(
        key: ValueKey('${document['id']}'),
        document: document,
        historique: _selectedHistorique,
        user: widget.user,
        loadingDossier: _loadingDossier,
        onDecision: _onDecision,
        onRefresh: _refreshSelected,
      ),
    );
  }
}

class _FilterOption {
  const _FilterOption(this.value, this.label);

  final String value;
  final String label;
}

class _FilterDropdown extends StatelessWidget {
  const _FilterDropdown({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.allLabel = "Tous",
  });

  final String label;
  final String value;
  final List<_FilterOption> options;
  final ValueChanged<String> onChanged;
  final String allLabel;

  @override
  Widget build(BuildContext context) {
    final items = <_FilterOption>[
      _FilterOption('', allLabel),
      ...options,
    ];
    final currentValue =
        items.any((item) => item.value == value) ? value : '';

    return DropdownButtonFormField<String>(
      key: ValueKey('$label-$currentValue'),
      initialValue: currentValue,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
      ),
      items: items.map((item) {
        return DropdownMenuItem<String>(
          value: item.value,
          child: Text(
            item.label,
            overflow: TextOverflow.ellipsis,
          ),
        );
      }).toList(),
      onChanged: (value) => onChanged(value ?? ''),
    );
  }
}

class _SchoolPickerField extends StatelessWidget {
  const _SchoolPickerField({
    required this.label,
    required this.value,
    required this.allLabel,
    required this.schools,
    required this.onChanged,
  });

  final String label;
  final String value;
  final String allLabel;
  final List<String> schools;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final hasValue = value.isNotEmpty;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () async {
        final selected = await showDialog<String>(
          context: context,
          builder: (_) => _SchoolPickerDialog(
            schools: schools,
            selected: value,
            allLabel: allLabel,
          ),
        );
        if (selected != null) {
          onChanged(selected);
        }
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
          suffixIcon: const Icon(Icons.arrow_drop_down),
        ),
        child: Text(
          hasValue ? value : allLabel,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}

class _SchoolPickerDialog extends StatefulWidget {
  const _SchoolPickerDialog({
    required this.schools,
    required this.selected,
    required this.allLabel,
  });

  final List<String> schools;
  final String selected;
  final String allLabel;

  @override
  State<_SchoolPickerDialog> createState() => _SchoolPickerDialogState();
}

class _SchoolPickerDialogState extends State<_SchoolPickerDialog> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<String> _filteredSchools() {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) {
      return widget.schools.take(150).toList();
    }
    final results = <String>[];
    for (final school in widget.schools) {
      if (school.toLowerCase().contains(query)) {
        results.add(school);
        if (results.length >= 300) break;
      }
    }
    return results;
  }

  @override
  Widget build(BuildContext context) {
    final results = _filteredSchools();
    final queryEmpty = _query.trim().isEmpty;

    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.school_outlined),
          const SizedBox(width: 8),
          const Expanded(child: Text("Choisir une ecole")),
          IconButton(
            tooltip: "Fermer",
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      content: SizedBox(
        width: 520,
        height: 480,
        child: Column(
          children: [
            TextField(
              controller: _searchController,
              autofocus: true,
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: "Rechercher une ecole...",
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                queryEmpty
                    ? "${widget.schools.length} ecoles disponibles - tapez pour filtrer"
                    : "${results.length} resultat(s) affiche(s)",
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade600,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: ListView.builder(
                itemCount: results.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return ListTile(
                      dense: true,
                      leading: const Icon(Icons.clear_all),
                      title: Text(widget.allLabel),
                      selected: widget.selected.isEmpty,
                      onTap: () => Navigator.of(context).pop(''),
                    );
                  }
                  final school = results[index - 1];
                  return ListTile(
                    dense: true,
                    title: Text(school),
                    selected: school == widget.selected,
                    onTap: () => Navigator.of(context).pop(school),
                  );
                },
              ),
            ),
          ],
        ),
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
            Icon(icon, size: 42, color: Colors.grey.shade500),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade700),
            ),
          ],
        ),
      ),
    );
  }
}
