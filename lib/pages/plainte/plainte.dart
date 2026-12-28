import 'package:educ_app_admin/pages/plainte/details.dart';
import 'package:educ_app_admin/pages/plainte/mgp_report_pdf.dart';
import 'package:educ_app_admin/pages/plainte/mgp_stats.dart';
import 'package:educ_app_admin/utils/connexion.dart';
import 'package:educ_app_admin/utils/roles.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

class Plainte extends StatefulWidget {
  static Widget? details;
  static late State plainteState;

  final int role;
  final Map<String, dynamic>? user;
  final bool adminMode;

  Plainte(dynamic role, {Key? key, this.user, this.adminMode = false})
      : role = roleIndex(role),
        super(key: key);

  @override
  State<StatefulWidget> createState() {
    return _Plainte();
  }
}

class _Plainte extends State<Plainte> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _statsScrollController = ScrollController();

  List<Map<String, dynamic>> _plaintes = [];
  List<Map<String, dynamic>> _allPlaintes = [];
  List<Map<String, dynamic>> _actions = [];
  bool _loading = true;
  bool _generatingReport = false;
  String? _error;
  int _selectedMonth = DateTime.now().month;
  int _selectedYear = DateTime.now().year;

  int? _jourFilter;
  int? _moisFilter;
  int? _anneeFilter;
  String _thematiqueFilter = '';
  String _statutFilter = '';
  String _provinceFilter = '';
  String _provinceEducationFilter = '';

  dynamic _selectedId;

  /// En mode orientation, la vue se comporte toujours comme le profil
  /// MGP-utilisateur (droits limites), meme si le compte connecte est admin.
  int get _roleVue => widget.adminMode ? widget.role : 2;

  @override
  void initState() {
    super.initState();
    Plainte.details = Container();
    _loadPlaintes(showLoading: false);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _statsScrollController.dispose();
    super.dispose();
  }

  bool _estAutorisee(Map<String, dynamic> plainte) {
    final statut = plainteInt(plainte['id_statut']);
    final role = _roleVue;
    if (role == 0) return true;
    if (role == 2) {
      // Les plaintes VBG sont transmises directement par e-mail au point focal
      // et ne passent pas par les agents de premier ordre.
      if (mgpEstVbg(plainte)) return false;
      return statut == 0 || statut == 2 || statut == 3;
    }
    if (role == 3) {
      return statut == 1 || statut == 2;
    }
    return true;
  }

  List<int> _statutsDisponiblesPourRole() {
    final role = _roleVue;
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
      final results = await Future.wait<dynamic>([
        Connexion.liste_toutes_plaintes(),
        Connexion.liste_actions_plainte(),
        Connexion.liste_thematiques_plainte(),
      ]);
      final all = results[0] as List<Map<String, dynamic>>;
      final actions = results[1] as List<Map<String, dynamic>>;
      final themes = results[2] as List<String>;
      if (themes.isNotEmpty) {
        mgpThematiques
          ..clear()
          ..addAll(themes.map(mgpNormaliserThematique));
      }
      final filtered = all.where(_estAutorisee).toList();
      filtered.sort((a, b) {
        final da = plainteText(a, ['date']);
        final db = plainteText(b, ['date']);
        return db.compareTo(da);
      });

      if (!mounted) return;
      setState(() {
        _allPlaintes = all;
        _actions = actions;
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

  bool _correspondAuxFiltres(Map<String, dynamic> plainte) {
    final query = _searchController.text.trim().toLowerCase();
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
    if (_jourFilter != null ||
        _moisFilter != null ||
        _anneeFilter != null) {
      final date = mgpParseDate(plainteText(plainte, ['date']));
      if (date == null) return false;
      if (_jourFilter != null && date.day != _jourFilter) return false;
      if (_moisFilter != null && date.month != _moisFilter) return false;
      if (_anneeFilter != null && date.year != _anneeFilter) return false;
    }

    if (query.isEmpty) return true;
    final haystack = [
      plainteFullName(plainte),
      plainteText(plainte, ['envoyeur']),
      plainteText(plainte, ['telephone']),
      plainteText(plainte, ['email']),
      plainteText(plainte, ['reference']),
      plainteText(plainte, ['etablissement']),
      plainteText(plainte, ['province']),
      plainteText(plainte, ['province_education']),
      plainteText(plainte, ['message']),
      plainteText(plainte, ['date']),
      mgpFormatDateTime(plainte['date']),
      thematique,
    ].join(' ').toLowerCase();
    return haystack.contains(query);
  }

  List<Map<String, dynamic>> _filteredPlaintes() {
    return _plaintes.where(_correspondAuxFiltres).toList();
  }

  bool get _aDesFiltresActifs =>
      _jourFilter != null ||
      _moisFilter != null ||
      _anneeFilter != null ||
      _thematiqueFilter.isNotEmpty ||
      _statutFilter.isNotEmpty ||
      _provinceFilter.isNotEmpty ||
      _provinceEducationFilter.isNotEmpty ||
      _searchController.text.trim().isNotEmpty;

  String _descriptionFiltresActifs() {
    final filtres = <String>[];
    final recherche = _searchController.text.trim();
    if (recherche.isNotEmpty) filtres.add('Recherche : "$recherche"');
    if (_jourFilter != null || _moisFilter != null || _anneeFilter != null) {
      final parts = <String>[];
      if (_jourFilter != null) parts.add('jour $_jourFilter');
      if (_moisFilter != null) parts.add(mgpMoisNoms[_moisFilter! - 1]);
      if (_anneeFilter != null) parts.add('$_anneeFilter');
      filtres.add('Date : ${parts.join(' ')}');
    }
    if (_thematiqueFilter.isNotEmpty) {
      filtres.add('Thématique : $_thematiqueFilter');
    }
    if (_statutFilter.isNotEmpty) {
      final statut = int.tryParse(_statutFilter);
      filtres.add(
        'Statut : ${statut == null ? _statutFilter : mgpStatusLabel(statut)}',
      );
    }
    if (_provinceFilter.isNotEmpty) {
      filtres.add('Province : $_provinceFilter');
    }
    if (_provinceEducationFilter.isNotEmpty) {
      filtres.add('Province éducationnelle : $_provinceEducationFilter');
    }
    if (filtres.isEmpty) return 'Aucun filtre (toutes les plaintes)';
    return filtres.join(' • ');
  }

  List<Map<String, dynamic>> _plaintesPourRapport() {
    return _allPlaintes.where(_correspondAuxFiltres).toList();
  }

  List<Map<String, dynamic>> _actionsPourRapport(
    List<Map<String, dynamic>> plaintesFiltrees,
  ) {
    if (!_aDesFiltresActifs) return _actionsEffectives;
    final references = <String>{};
    final ids = <String>{};
    for (final plainte in plaintesFiltrees) {
      final reference = plainteText(plainte, ['reference']);
      if (reference.isNotEmpty) references.add(reference);
      if (plainte['id'] != null) ids.add('${plainte['id']}');
    }
    return _actionsEffectives.where((action) {
      final reference = '${action['reference'] ?? ''}'.trim();
      final plainteId = '${action['plainteId'] ?? ''}'.trim();
      if (reference.isNotEmpty && references.contains(reference)) return true;
      if (plainteId.isNotEmpty && ids.contains(plainteId)) return true;
      return false;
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
      _jourFilter = null;
      _moisFilter = null;
      _anneeFilter = null;
      _thematiqueFilter = '';
      _statutFilter = '';
      _provinceFilter = '';
      _provinceEducationFilter = '';
      _searchController.clear();
    });
  }

  List<int> _anneesDisponibles() {
    final annees = _plaintes
        .map((plainte) => mgpParseDate(plainteText(plainte, ['date']))?.year)
        .whereType<int>()
        .toSet();
    annees.add(DateTime.now().year);
    if (_anneeFilter != null) annees.add(_anneeFilter!);
    return annees.toList()..sort((a, b) => b.compareTo(a));
  }

  String get _currentAgentName {
    final user = widget.user;
    if (user == null) return '';
    final parts = [
      plainteText(user, ['nom']),
      plainteText(user, ['postnom']),
      plainteText(user, ['prenom']),
    ].where((value) => value.isNotEmpty).toList();
    if (parts.isNotEmpty) return parts.join(' ');
    return plainteText(user, ['matricule']);
  }

  String get _currentAgentMatricule {
    final user = widget.user;
    if (user == null) return '';
    return plainteText(user, ['matricule']);
  }

  /// Journal des actions. Si le serveur n'expose pas encore /plainte/actions,
  /// on reconstitue des statistiques a partir des plaintes et de leurs statuts
  /// pour que les graphiques restent alimentes et reagissent au mois choisi.
  List<Map<String, dynamic>> get _actionsEffectives {
    if (_actions.isNotEmpty) return _actions;
    final result = <Map<String, dynamic>>[];
    for (final plainte in _allPlaintes) {
      final id = plainte['id'];
      final reference = plainteText(plainte, ['reference']);
      final thematique = plainteText(plainte, ['id_tiquet']);
      final date = plainteText(plainte, ['date']);
      final statut = plainteInt(plainte['id_statut']);
      final auteur = plainteFullName(plainte);
      Map<String, dynamic> baseAction(String action, String auteurAction,
          int role, String note) {
        return {
          'plainteId': id,
          'reference': reference,
          'thematique': thematique,
          'action': action,
          'statutAvant': statut,
          'statutApres': statut,
          'auteur': auteurAction,
          'auteurMatricule': '',
          'roleAuteur': role,
          'date': date,
          'note': note,
        };
      }

      final estVbg = mgpEstVbg(plainte);
      result.add(baseAction('creation', auteur, 99, ''));
      if (estVbg) {
        result.add(baseAction(
          'transmission_vbg',
          'Système (e-mail direct VBG)',
          99,
          '',
        ));
      } else if (statut == 1) {
        result.add(baseAction('envoyer_admin', 'Agent MGP', 2, ''));
      } else if (statut == 2) {
        result.add(baseAction('traitement', 'Superviseur MGP', 3, ''));
      } else if (statut == 3) {
        result.add(baseAction('classement', 'Agent MGP', 2, ''));
      }
    }
    return result;
  }

  bool _actionDansMois(Map<String, dynamic> action) {
    final date = mgpParseDate(action['date']);
    return date != null &&
        date.year == _selectedYear &&
        date.month == _selectedMonth;
  }

  List<Map<String, dynamic>> _actionsPourStats() {
    final bool afficherEquipe =
        widget.adminMode && (widget.role == 0 || widget.role == 3);
    return _actionsEffectives.where((action) {
      final code = '${action['action'] ?? ''}'.trim();
      if (code.isEmpty || code == 'creation') return false;
      if (!_actionDansMois(action)) return false;
      if (afficherEquipe) return true;
      // MGP orientation : uniquement les actions du profil connecte.
      final matricule = '${action['auteurMatricule'] ?? ''}'.trim();
      final auteur = '${action['auteur'] ?? ''}'.trim().toLowerCase();
      final matriculeCorrespond = _currentAgentMatricule.isNotEmpty &&
          matricule == _currentAgentMatricule;
      final auteurCorrespond = _currentAgentName.isNotEmpty &&
          auteur == _currentAgentName.trim().toLowerCase();
      return matriculeCorrespond || auteurCorrespond;
    }).toList();
  }

  Widget _buildReportControls() {
    final anneeActuelle = DateTime.now().year;
    final annees = <int>[
      for (var a = anneeActuelle - 5; a <= anneeActuelle + 1; a++) a,
    ];
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              value: _selectedMonth,
              isDense: true,
              items: List.generate(12, (index) {
                return DropdownMenuItem<int>(
                  value: index + 1,
                  child: Text(
                    mgpMoisNoms[index],
                    style: const TextStyle(fontSize: 12.5),
                  ),
                );
              }),
              onChanged: (value) {
                if (value == null) return;
                setState(() => _selectedMonth = value);
              },
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              value: _selectedYear,
              isDense: true,
              items: annees
                  .map((annee) => DropdownMenuItem<int>(
                        value: annee,
                        child: Text(
                          '$annee',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ))
                  .toList(),
              onChanged: (value) {
                if (value == null) return;
                setState(() => _selectedYear = value);
              },
            ),
          ),
        ),
        ElevatedButton.icon(
          onPressed: _generatingReport ? null : _genererRapportMensuel,
          icon: _generatingReport
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.picture_as_pdf_outlined, size: 18),
          label: Text(
            _generatingReport ? "Génération..." : "Rapport PDF",
            style: const TextStyle(fontSize: 12.5),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red.shade700,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          ),
        ),
      ],
    );
  }

  Future<void> _afficherListeThematiques() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.list_alt),
              SizedBox(width: 8),
              Text("Liste des thématiques"),
            ],
          ),
          content: SizedBox(
            width: 460,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 420),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: mgpThematiques.length,
                separatorBuilder: (_, __) => const SizedBox(height: 4),
                itemBuilder: (context, index) {
                  final libelle = mgpThematiqueLabel('$index');
                  final estVbg = index == 1 || mgpEstThematiqueVbg(libelle);
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: estVbg ? Colors.red.shade50 : Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: estVbg
                            ? Colors.red.shade400
                            : Colors.grey.shade300,
                      ),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 14,
                          backgroundColor:
                              estVbg ? Colors.red.shade700 : Colors.blueGrey,
                          child: Text(
                            '${index + 1}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            libelle,
                            style: TextStyle(
                              fontWeight:
                                  estVbg ? FontWeight.w800 : FontWeight.w600,
                              color: estVbg ? Colors.red.shade800 : null,
                            ),
                          ),
                        ),
                        if (estVbg)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.red.shade700,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Text(
                              "VBG",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
          actions: [
            if (widget.adminMode && (widget.role == 0 || widget.role == 3))
              TextButton.icon(
                onPressed: () {
                  Navigator.of(dialogContext).pop();
                  _ajouterThematique();
                },
                icon: const Icon(Icons.add, size: 18),
                label: const Text("Ajouter"),
              ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text("Fermer"),
            ),
          ],
        );
      },
    );
  }

  Future<void> _ajouterThematique() async {
    if (!(widget.adminMode && (widget.role == 0 || widget.role == 3))) return;
    final controller = TextEditingController();
    final libelle = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text("Nouvelle thématique de plainte"),
          content: TextField(
            controller: controller,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: "Libellé de la thématique",
              hintText: "Ex. : Harcèlement scolaire",
              border: OutlineInputBorder(),
            ),
            onSubmitted: (value) =>
                Navigator.of(dialogContext).pop(value.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text("Annuler"),
            ),
            ElevatedButton.icon(
              onPressed: () => Navigator.of(dialogContext)
                  .pop(controller.text.trim()),
              icon: const Icon(Icons.add, size: 18),
              label: const Text("Ajouter"),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (libelle == null || libelle.isEmpty) return;
    final code = await Connexion.ajouter_thematique_plainte(libelle);
    if (!mounted) return;
    if (code == 200 || code == 201) {
      await _loadPlaintes(showLoading: false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Thématique ajoutée : $libelle"),
          backgroundColor: Colors.green,
        ),
      );
    } else if (code == 409) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Cette thématique existe déjà."),
          backgroundColor: Colors.orange,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Impossible d'ajouter la thématique (code $code)."),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _genererRapportMensuel() async {
    if (!widget.adminMode || !(widget.role == 0 || widget.role == 3)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Seuls les superviseurs MGP peuvent générer le rapport."),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    setState(() => _generatingReport = true);
    try {
      final generePar = _currentAgentName.isNotEmpty
          ? _currentAgentName
          : 'Superviseur MGP';
      final plaintesRapport = _plaintesPourRapport();
      final actionsRapport = _actionsPourRapport(plaintesRapport);
      final bytes = await buildMgpMonthlyReportPdf(
        year: _selectedYear,
        month: _selectedMonth,
        actions: actionsRapport,
        plaintes: plaintesRapport,
        generePar: generePar,
        filtres: _descriptionFiltresActifs(),
      );
      final mois = _selectedMonth.toString().padLeft(2, '0');
      final chemin = await FilePicker.platform.saveFile(
        dialogTitle: "Enregistrer le rapport mensuel MGP",
        fileName: "rapport_mgp_${_selectedYear}_$mois.pdf",
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        bytes: bytes,
      );
      if (!mounted) return;
      if (chemin != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Rapport PDF enregistré : $chemin"),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Erreur lors de la génération du rapport : $e"),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _generatingReport = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Plainte.plainteState = this;
    final actionsStats = _actionsPourStats();
    final estAdmin = widget.adminMode && (widget.role == 0 || widget.role == 3);
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final double listWidth =
              constraints.maxWidth < 1250 ? 320.0 : 360.0;
          final double statsWidth =
              (constraints.maxWidth * 0.32).clamp(340.0, 460.0).toDouble();
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: listWidth,
                child: _buildListPane(),
              ),
              const VerticalDivider(width: 1),
              Expanded(child: _buildDetailsPane()),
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
                      child: MgpStatsPanel(
                        key: ValueKey(
                          'mgp-stats-$_selectedYear-$_selectedMonth-${widget.adminMode}-$_roleVue',
                        ),
                        title: widget.adminMode
                            ? "Statistiques de l'équipe MGP"
                            : "Mes statistiques d'activité",
                        subtitle:
                            "Mois de ${mgpMoisNoms[_selectedMonth - 1]} $_selectedYear • ${actionsStats.length} action(s)",
                        actions: actionsStats,
                        showAgents: widget.adminMode,
                        actionWidget: estAdmin ? _buildReportControls() : null,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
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
    final anneesTriees = _anneesDisponibles();

    return Container(
      color: const Color(0xFFF7F9FC),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.adminMode
                            ? "Superviseur MGP – Plaintes"
                            : "MGP – Orientation",
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (widget.adminMode)
                        Text(
                          "Plaintes transmises par les agents de premier ordre",
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade600,
                          ),
                        ),
                    ],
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
          if (widget.adminMode)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Column(
                children: [
                  if (widget.role == 0 || widget.role == 3) ...[
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _ajouterThematique,
                        icon: const Icon(Icons.playlist_add, size: 18),
                        label: const Text("Ajouter une thématique"),
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _afficherListeThematiques,
                      icon: const Icon(Icons.list_alt, size: 18),
                      label: const Text("Liste des thématiques"),
                    ),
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
                Container(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Recherche par date",
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.grey.shade700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: _FilterDropdown(
                              label: "Jour",
                              value: _jourFilter?.toString() ?? '',
                              allLabel: "Tous",
                              compact: true,
                              options: [
                                for (var jour = 1; jour <= 31; jour++)
                                  _FilterOption('$jour', '$jour'),
                              ],
                              onChanged: (value) => setState(
                                () => _jourFilter = int.tryParse(value),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            flex: 3,
                            child: _FilterDropdown(
                              label: "Mois",
                              value: _moisFilter?.toString() ?? '',
                              allLabel: "Tous",
                              compact: true,
                              options: [
                                for (var mois = 1; mois <= 12; mois++)
                                  _FilterOption(
                                    '$mois',
                                    mgpMoisNoms[mois - 1],
                                  ),
                              ],
                              onChanged: (value) => setState(
                                () => _moisFilter = int.tryParse(value),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            flex: 2,
                            child: _FilterDropdown(
                              label: "Année",
                              value: _anneeFilter?.toString() ?? '',
                              allLabel: "Toutes",
                              compact: true,
                              options: anneesTriees
                                  .map(
                                    (annee) =>
                                        _FilterOption('$annee', '$annee'),
                                  )
                                  .toList(),
                              onChanged: (value) => setState(
                                () => _anneeFilter = int.tryParse(value),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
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
    final estVbg = mgpEstVbg(plainte) || mgpEstThematiqueVbg(thematique);
    final nom = plainteFullName(plainte);
    final telephone = plainteText(plainte, ['telephone']);
    final date = plainteText(plainte, ['date']);
    final reference = plainteText(plainte, ['reference']);
    final color = mgpStatusColor(statut);

    return Material(
      color: selected
          ? Colors.blue.shade50
          : (estVbg ? const Color(0xFFFFF3F3) : Colors.white),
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
                backgroundColor: selected
                    ? Colors.blue.shade700
                    : (estVbg ? Colors.red.shade700 : color),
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
                    Container(
                      padding: estVbg
                          ? const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            )
                          : EdgeInsets.zero,
                      decoration: estVbg
                          ? BoxDecoration(
                              color: Colors.red.shade50,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: Colors.red.shade400,
                                width: 1.4,
                              ),
                            )
                          : null,
                      child: Text(
                        thematique,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: estVbg ? Colors.red.shade800 : null,
                        ),
                      ),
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
                    if (estVbg) ...[
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: Text(
                          "VBG • transmission directe par e-mail",
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Colors.red.shade800,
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
        role: _roleVue,
        user: widget.user,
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
    this.compact = false,
  });

  final String label;
  final String value;
  final List<_FilterOption> options;
  final ValueChanged<String> onChanged;
  final String allLabel;
  final bool compact;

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
        labelStyle: compact ? const TextStyle(fontSize: 11.5) : null,
        isDense: true,
        contentPadding: compact
            ? const EdgeInsets.symmetric(horizontal: 8, vertical: 8)
            : null,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
      ),
      items: items.map((item) {
        final estVbg =
            item.value.isNotEmpty && mgpEstThematiqueVbg(item.label);
        return DropdownMenuItem<String>(
          value: item.value,
          child: Text(
            item.label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: compact ? 12 : null,
              color: estVbg ? Colors.red.shade800 : null,
              fontWeight: estVbg ? FontWeight.w700 : null,
            ),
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
