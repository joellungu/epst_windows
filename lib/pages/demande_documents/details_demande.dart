import 'package:educ_app_admin/utils/connexion.dart';
import 'package:flutter/material.dart';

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
