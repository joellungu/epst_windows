import 'package:educ_app_admin/pages/plainte/details.dart';
import 'package:educ_app_admin/utils/connexion.dart';
import 'package:flutter/material.dart';

class Plainte extends StatefulWidget {
  static Widget? details;
  static late State plainteState;

  int? role;

  Plainte(this.role, {Key? key}) : super(key: key);

  @override
  State<StatefulWidget> createState() {
    return _Plainte();
  }
}

class _Plainte extends State<Plainte> {
  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> _plaintes = [];
  bool _loading = true;
  String? _error;

  String _thematiqueFilter = '';
  String _statutFilter = '';
  String _provinceFilter = '';
  String _provinceEducationFilter = '';

  dynamic _selectedId;

  @override
  void initState() {
    super.initState();
    Plainte.details = Container();
    _loadPlaintes(showLoading: false);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _estAutorisee(Map<String, dynamic> plainte) {
    final statut = plainteInt(plainte['id_statut']);
    final role = widget.role;
    if (role == 0) return true;
    if (role == 2) {
      return statut == 0 || statut == 2 || statut == 3;
    }
    if (role == 3) {
      return statut == 1 || statut == 2;
    }
    return true;
  }

  List<int> _statutsDisponiblesPourRole() {
    final role = widget.role;
    if (role == 0) return [0, 1, 2, 3];
    if (role == 2) return [0, 2, 3];
    if (role == 3) return [1, 2];
    return [0, 1, 2, 3];
  }

  Future<void> _loadPlaintes({bool showLoading = true}) async {
    if (showLoading && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final all = await Connexion.liste_toutes_plaintes();
      final filtered = all.where(_estAutorisee).toList();
      filtered.sort((a, b) {
        final da = plainteText(a, ['date']);
        final db = plainteText(b, ['date']);
        return db.compareTo(da);
      });

      if (!mounted) return;
      setState(() {
        _plaintes = filtered;
        _loading = false;
        _error = null;
        if (_selectedId != null &&
            !_plaintes.any((item) => '${item['id']}' == '$_selectedId')) {
          _selectedId = null;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = "Chargement impossible: $e";
      });
    }
  }

  Map<String, dynamic>? get _selectedPlainte {
    if (_selectedId == null) return null;
    for (final item in _plaintes) {
      if ('${item['id']}' == '$_selectedId') {
        return item;
      }
    }
    return null;
  }

  List<Map<String, dynamic>> _filteredPlaintes() {
    final query = _searchController.text.trim().toLowerCase();
    return _plaintes.where((plainte) {
      final statut = plainteInt(plainte['id_statut']);
      final thematique = mgpThematiqueLabel(plainte['id_tiquet']);

      if (_thematiqueFilter.isNotEmpty && thematique != _thematiqueFilter) {
        return false;
      }
      if (_statutFilter.isNotEmpty && '$statut' != _statutFilter) {
        return false;
      }
      if (_provinceFilter.isNotEmpty &&
          plainteText(plainte, ['province']).toLowerCase() !=
              _provinceFilter.toLowerCase()) {
        return false;
      }
      if (_provinceEducationFilter.isNotEmpty &&
          plainteText(plainte, ['province_education']).toLowerCase() !=
              _provinceEducationFilter.toLowerCase()) {
        return false;
      }

      if (query.isEmpty) return true;
      final haystack = [
        plainteFullName(plainte),
        plainteText(plainte, ['envoyeur']),
        plainteText(plainte, ['telephone']),
        plainteText(plainte, ['email']),
        plainteText(plainte, ['reference']),
        plainteText(plainte, ['etablissement']),
        plainteText(plainte, ['profil']),
        plainteText(plainte, ['province']),
        plainteText(plainte, ['province_education']),
        plainteText(plainte, ['message']),
        thematique,
      ].join(' ').toLowerCase();
      return haystack.contains(query);
    }).toList();
  }

  List<_FilterOption> _optionsFor(String key) {
    final values = _plaintes
        .map((plainte) => plainteText(plainte, [key]))
        .where((value) => value.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return values.map((value) => _FilterOption(value, value)).toList();
  }

  void _resetFilters() {
    setState(() {
      _thematiqueFilter = '';
      _statutFilter = '';
      _provinceFilter = '';
      _provinceEducationFilter = '';
      _searchController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    Plainte.plainteState = this;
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
    final filtered = _filteredPlaintes();
    final thematiqueOptions = mgpThematiques
        .map((value) => _FilterOption(value, value))
        .toList();
    final statutOptions = _statutsDisponiblesPourRole()
        .map((value) => _FilterOption('$value', mgpStatusLabel(value)))
        .toList();
    final provinceOptions = _optionsFor('province');
    final provinceEducationOptions = _optionsFor('province_education');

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
                    "MGP - Plaintes",
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: "Actualiser",
                  onPressed: () => _loadPlaintes(),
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
                hintText: "Rechercher nom, reference, telephone",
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
                  label: "Thematique",
                  value: _thematiqueFilter,
                  allLabel: "Toutes les thematiques",
                  options: thematiqueOptions,
                  onChanged: (value) =>
                      setState(() => _thematiqueFilter = value),
                ),
                const SizedBox(height: 8),
                _FilterDropdown(
                  label: "Statut",
                  value: _statutFilter,
                  allLabel: "Tous les statuts",
                  options: statutOptions,
                  onChanged: (value) => setState(() => _statutFilter = value),
                ),
                const SizedBox(height: 8),
                _FilterDropdown(
                  label: "Province",
                  value: _provinceFilter,
                  allLabel: "Toutes les provinces",
                  options: provinceOptions,
                  onChanged: (value) =>
                      setState(() => _provinceFilter = value),
                ),
                const SizedBox(height: 8),
                _FilterDropdown(
                  label: "Province educationnelle",
                  value: _provinceEducationFilter,
                  allLabel: "Toutes les provinces educationnelles",
                  options: provinceEducationOptions,
                  onChanged: (value) =>
                      setState(() => _provinceEducationFilter = value),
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
                "${filtered.length} plainte(s) sur ${_plaintes.length}",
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
                            icon: Icons.report_problem_outlined,
                            text: "Aucune plainte trouvee.",
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 4),
                            itemBuilder: (context, index) {
                              return _buildPlainteTile(filtered[index]);
                            },
                          ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlainteTile(Map<String, dynamic> plainte) {
    final selected = '${plainte['id']}' == '$_selectedId';
    final statut = plainteInt(plainte['id_statut']);
    final thematique = mgpThematiqueLabel(plainte['id_tiquet']);
    final nom = plainteFullName(plainte);
    final telephone = plainteText(plainte, ['telephone']);
    final date = plainteText(plainte, ['date']);
    final reference = plainteText(plainte, ['reference']);
    final color = mgpStatusColor(statut);

    return Material(
      color: selected ? Colors.blue.shade50 : Colors.white,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => setState(() => _selectedId = plainte['id']),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: selected ? Colors.blue.shade700 : color,
                child: const Icon(
                  Icons.report_problem_outlined,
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
                      thematique,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      nom.isEmpty ? 'Plaignant inconnu' : nom,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.grey.shade700),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        MgpStatusBadge(status: statut),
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
                    if (telephone.isNotEmpty || reference.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (reference.isNotEmpty) "Ref: $reference",
                          if (telephone.isNotEmpty) telephone,
                        ].join(' • '),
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
    final plainte = _selectedPlainte;
    if (plainte == null) {
      return const ColoredBox(
        color: Colors.white,
        child: _EmptyState(
          icon: Icons.touch_app_outlined,
          text:
              "Selectionnez une plainte pour voir toutes les informations, les pieces jointes et le traitement.",
        ),
      );
    }

    return ColoredBox(
      color: Colors.white,
      child: Details(
        plainte,
        key: ValueKey('${plainte['id']}'),
        role: widget.role,
        onUpdated: () => _loadPlaintes(showLoading: false),
        state: this,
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
