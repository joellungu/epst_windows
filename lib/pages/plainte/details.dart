import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:educ_app_admin/main.dart';
import 'package:educ_app_admin/pages/plainte/mgp_stats.dart';
import 'package:educ_app_admin/utils/connexion.dart';
import 'package:educ_app_admin/widgets/osm_map_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:process_run/shell.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

final List<String> mgpThematiques = <String>[
  "Gratuité de l'enseignement",
  "Violences basées sur le genre (VBG)",
  "Diplôme d'état",
  "Examen d'état",
  "TENAFEP",
  "TENASOP",
  "Mesure disciplinaire",
  "Suspension",
  "Salaire ou prime",
  "Corruption",
  "Matricule",
  "Autres...",
];

bool mgpEstThematiqueVbg(String label) {
  final lower = label.toLowerCase();
  return lower.contains('violence') ||
      lower.contains('vbg') ||
      lower.contains('genre');
}

String mgpNormaliserThematique(String label) {
  final trimmed = label.trim();
  final lower = trimmed.toLowerCase();
  if (lower.contains('violence') &&
      lower.contains('genre') &&
      !lower.contains('vbg')) {
    return "$trimmed (VBG)";
  }
  return trimmed;
}

String mgpThematiqueLabel(dynamic raw) {
  final text = raw?.toString().trim() ?? '';
  final index = int.tryParse(text);
  if (index != null && index >= 0 && index < mgpThematiques.length) {
    return mgpNormaliserThematique(mgpThematiques[index]);
  }
  return text.isEmpty ? "Autres..." : mgpNormaliserThematique(text);
}

String mgpStatusLabel(int status) {
  switch (status) {
    case 1:
      return "À traiter";
    case 2:
      return "Traitée";
    case 3:
      return "Classée";
    default:
      return "Nouvelle";
  }
}

Color mgpStatusColor(int status) {
  switch (status) {
    case 1:
      return Colors.orange.shade800;
    case 2:
      return Colors.green.shade700;
    case 3:
      return Colors.purple.shade600;
    default:
      return Colors.blue.shade700;
  }
}

IconData mgpStatusIcon(int status) {
  switch (status) {
    case 1:
      return Icons.pending_actions_outlined;
    case 2:
      return Icons.task_alt_outlined;
    case 3:
      return Icons.archive_outlined;
    default:
      return Icons.fiber_new_outlined;
  }
}

String plainteText(Map data, List<String> keys, {String fallback = ''}) {
  for (final key in keys) {
    final value = data[key];
    if (value != null && value.toString().trim().isNotEmpty) {
      return value.toString().trim();
    }
  }
  return fallback;
}

int plainteInt(dynamic value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value != null) {
    return int.tryParse(value.toString()) ?? fallback;
  }
  return fallback;
}

String plainteFullName(Map data) {
  final parts = [
    plainteText(data, ['nom']),
    plainteText(data, ['postnom']),
    plainteText(data, ['prenom']),
  ].where((element) => element.isNotEmpty).toList();
  if (parts.isNotEmpty) return parts.join(' ');
  return plainteText(data, ['envoyeur']);
}

String _formatDate(String raw) {
  final date = DateTime.tryParse(raw);
  if (date == null) return raw;
  String two(int value) => value.toString().padLeft(2, '0');
  return "${two(date.day)}/${two(date.month)}/${date.year} "
      "${two(date.hour)}:${two(date.minute)}";
}

String _cleanText(dynamic value) {
  final text = value?.toString() ?? '';
  if (text.contains('Ã') || text.contains('Â')) {
    try {
      return utf8.decode(latin1.encode(text));
    } catch (_) {
      return text;
    }
  }
  return text;
}

double? _plainteDouble(dynamic value) {
  if (value is num) return value.toDouble();
  if (value == null) return null;
  final text = value.toString().trim().replaceAll(',', '.');
  if (text.isEmpty) return null;
  return double.tryParse(text);
}

class Details extends StatefulWidget {
  Map<String, dynamic> element = {};
  State? state;
  int? role;
  Map<String, dynamic>? user;
  VoidCallback? onUpdated;

  Details(
    this.element, {
    Key? key,
    this.state,
    this.role,
    this.user,
    this.onUpdated,
  }) : super(key: key);

  @override
  State<StatefulWidget> createState() {
    return _Details();
  }
}

class _Details extends State<Details> {
  final TextEditingController _noteController = TextEditingController();

  List<Map<String, dynamic>> _pieces = [];
  bool _loadingPieces = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadPieces();
  }

  @override
  void didUpdateWidget(covariant Details oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ('${oldWidget.element['piecejointe_id']}' !=
        '${widget.element['piecejointe_id']}') {
      _loadPieces();
    }
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _loadPieces() async {
    final pieceId = '${widget.element['piecejointe_id'] ?? ''}'.trim();
    if (pieceId.isEmpty) {
      if (mounted) {
        setState(() {
          _pieces = [];
          _loadingPieces = false;
        });
      }
      return;
    }

    if (mounted) {
      setState(() => _loadingPieces = true);
    }
    try {
      final pieces = await Connexion.liste_piecejointe(pieceId);
      if (!mounted) return;
      setState(() {
        _pieces = pieces
            .map((piece) => Map<String, dynamic>.from(piece))
            .toList();
        _loadingPieces = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _pieces = [];
        _loadingPieces = false;
      });
    }
  }

  String get _auteurAction {
    final user = widget.user;
    if (user != null) {
      final parts = [
        plainteText(user, ['nom']),
        plainteText(user, ['postnom']),
        plainteText(user, ['prenom']),
      ].where((value) => value.isNotEmpty).toList();
      if (parts.isNotEmpty) return parts.join(' ');
      final matricule = plainteText(user, ['matricule']);
      if (matricule.isNotEmpty) return matricule;
    }
    return nomC;
  }

  String get _matriculeAction {
    final user = widget.user;
    if (user == null) return '';
    return plainteText(user, ['matricule']);
  }

  Future<void> _updateStatut(int status, {String? note}) async {
    if (_saving) return;
    setState(() => _saving = true);

    try {
      final action = status == 1
          ? 'envoyer_admin'
          : status == 2
              ? 'traitement'
              : status == 3
                  ? 'classement'
                  : 'mise_a_jour';
      final code = await Connexion.actionPlainte({
        "id": widget.element['id'],
        "statut": status,
        "action": action,
        "auteur": _auteurAction,
        "matricule": _matriculeAction,
        "role": widget.role ?? 0,
        "note": note == null ? '' : note.trim(),
      });

      if (code != 200 && code != 201) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text("Erreur lors de la mise à jour (code $code)."),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Statut mis à jour : ${mgpStatusLabel(status)}"),
          backgroundColor: Colors.green,
        ),
      );
      widget.onUpdated?.call();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Erreur: $e"),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _traiterPlainte() async {
    final note = _noteController.text.trim();
    if (note.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Veuillez saisir une note pour traiter la plainte."),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    await _updateStatut(2, note: note);
    if (mounted) {
      _noteController.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final plainte = widget.element;
    final statut = plainteInt(plainte['id_statut']);
    final thematique = mgpThematiqueLabel(plainte['id_tiquet']);
    final estVbg = mgpEstVbg(plainte);
    final reference = plainteText(plainte, ['reference'], fallback: '-');
    final date = _formatDate(plainteText(plainte, ['date']));
    final etablissement = plainteText(plainte, ['etablissement']);
    final message = _cleanText(plainte['message']);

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
                Icons.report_problem_outlined,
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
                      Container(
                        padding: estVbg
                            ? const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              )
                            : EdgeInsets.zero,
                        decoration: estVbg
                            ? BoxDecoration(
                                color: Colors.red.shade50,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: Colors.red.shade400,
                                  width: 1.5,
                                ),
                              )
                            : null,
                        child: Text(
                          thematique,
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: estVbg ? Colors.red.shade800 : null,
                          ),
                        ),
                      ),
                      MgpStatusBadge(status: statut),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    "Référence : $reference${date.isEmpty ? '' : ' • $date'}",
                    style: TextStyle(
                      color: Colors.grey.shade700,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (etablissement.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      etablissement,
                      style: TextStyle(color: Colors.grey.shade600),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: "Actualiser",
              onPressed: widget.onUpdated,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _InfoSection(
          title: "Identité du plaignant",
          child: _KeyValueGrid(values: _identityFields(plainte)),
        ),
        const SizedBox(height: 16),
        _InfoSection(
          title: "Déposant de la plainte",
          child: _KeyValueGrid(values: _deposantFields(plainte)),
        ),
        const SizedBox(height: 16),
        _InfoSection(
          title: "Géolocalisation",
          child: _PlainteLocationCard(plainte: plainte),
        ),
        const SizedBox(height: 16),
        _InfoSection(
          title: "Plainte",
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (mgpEstVbg(plainte))
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.mark_email_unread_outlined,
                        size: 18,
                        color: Colors.red.shade800,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          "Plainte VBG : transmission directe par e-mail au point focal, hors circuit des agents de premier ordre.",
                          style: TextStyle(
                            color: Colors.red.shade900,
                            fontWeight: FontWeight.w600,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              _KeyValueGrid(values: [
                _FieldValue("Identifiant", '${plainte['id'] ?? ''}'),
                _FieldValue("Thématique", thematique, highlightRed: estVbg),
                _FieldValue("Référence", reference),
                _FieldValue("Date", date),
                _FieldValue("Statut", mgpStatusLabel(statut)),
                _FieldValue("Envoyeur", plainteText(plainte, ['envoyeur'])),
                _FieldValue(
                  "Destinateur",
                  plainteText(plainte, ['destinateur']),
                ),
                _FieldValue(
                  "Pièce jointe",
                  plainteText(plainte, ['piecejointe_id']),
                ),
              ]),
              const SizedBox(height: 12),
              Text(
                "Message",
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: Colors.grey.shade700,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: SelectableText(
                  message.isEmpty ? "Aucun message." : message,
                  style: const TextStyle(height: 1.4),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _InfoSection(
          title: "Pièces jointes",
          child: _buildPiecesSection(),
        ),
        const SizedBox(height: 16),
        _InfoSection(
          title: "Traitement",
          child: _buildActionsSection(statut),
        ),
      ],
    );
  }

  List<_FieldValue> _identityFields(Map<String, dynamic> plainte) {
    final nom = plainteText(plainte, ['nom']);
    final postnom = plainteText(plainte, ['postnom']);
    final prenom = plainteText(plainte, ['prenom']);
    final envoyeur = plainteText(plainte, ['envoyeur']);
    final complete = [nom, postnom, prenom]
        .where((element) => element.isNotEmpty)
        .join(' ');
    final fallback = complete.isEmpty ? envoyeur : '';
    String affiche(String valeur) =>
        valeur.isEmpty ? "Non renseigné" : valeur;
    return [
      _FieldValue("Nom", affiche(nom)),
      _FieldValue("Post-nom", affiche(postnom)),
      _FieldValue("Prénom", affiche(prenom)),
      if (fallback.isNotEmpty)
        _FieldValue("Nom complet (déposant)", fallback),
      _FieldValue("Sexe", affiche(plainteText(plainte, ['sexe']))),
      _FieldValue(
        "Téléphone",
        affiche(plainteText(plainte, ['telephone'])),
      ),
      _FieldValue("Email", affiche(plainteText(plainte, ['email']))),
      _FieldValue(
        "Établissement",
        affiche(plainteText(plainte, ['etablissement'])),
      ),
      _FieldValue("Province", affiche(plainteText(plainte, ['province']))),
      _FieldValue(
        "Province éducationnelle",
        affiche(plainteText(plainte, ['province_education'])),
      ),
    ];
  }

  List<_FieldValue> _deposantFields(Map<String, dynamic> plainte) {
    final type = plainteText(plainte, ['demandeurType', 'demandeur_type'])
        .toLowerCase()
        .trim();
    final assistantNom =
        plainteText(plainte, ['assistantNom', 'assistant_nom']);
    final assistantPostnom =
        plainteText(plainte, ['assistantPostnom', 'assistant_postnom']);
    final assistantPrenom =
        plainteText(plainte, ['assistantPrenom', 'assistant_prenom']);
    final assistantTelephone =
        plainteText(plainte, ['assistantTelephone', 'assistant_telephone']);
    final assistantAffinite =
        plainteText(plainte, ['assistantAffinite', 'assistant_affinite']);
    final hasAssistantInfo = assistantNom.isNotEmpty ||
        assistantPostnom.isNotEmpty ||
        assistantPrenom.isNotEmpty ||
        assistantTelephone.isNotEmpty ||
        assistantAffinite.isNotEmpty;
    final assiste = type == 'assiste' ||
        type == 'assisté' ||
        type.contains('assist') ||
        (type.isEmpty && hasAssistantInfo);
    final mode = assiste
        ? "Se fait assister"
        : (type == 'lui_meme' || type == 'lui-même' || type == 'lui meme'
            ? "Lui-même"
            : "Lui-même (non précisé)");
    String affiche(String valeur) =>
        valeur.isEmpty ? "Non renseigné" : valeur;
    return [
      _FieldValue("Mode de dépôt", mode),
      if (assiste) ...[
        _FieldValue("Nom de l'assistant", affiche(assistantNom)),
        _FieldValue(
          "Post-nom de l'assistant",
          affiche(assistantPostnom),
        ),
        _FieldValue(
          "Prénom de l'assistant",
          affiche(assistantPrenom),
        ),
        _FieldValue(
          "Téléphone de l'assistant",
          affiche(assistantTelephone),
        ),
        _FieldValue(
          "Affinité",
          affiche(assistantAffinite),
        ),
      ],
    ];
  }

  Widget _buildPiecesSection() {
    if (_loadingPieces) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_pieces.isEmpty) {
      return Text(
        "Aucune pièce jointe.",
        style: TextStyle(color: Colors.grey.shade700),
      );
    }

    return Column(
      children: _pieces.map((piece) {
        final type = '${piece['type'] ?? ''}';
        final url = _pieceUrl(piece);
        final isImage = _isImage(type);
        final imageBytes = !isImage || url != null ? null : _decodePiece(piece);

        if (url != null && isImage) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => _showImageUrl(url),
              child: Container(
                height: 220,
                width: double.infinity,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Image.network(
                  url,
                  fit: BoxFit.contain,
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) return child;
                    return const Center(child: CircularProgressIndicator());
                  },
                  errorBuilder: (context, error, stackTrace) => Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.broken_image_outlined,
                        size: 40,
                        color: Colors.grey.shade500,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        "Aperçu indisponible",
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        if (imageBytes != null) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => _showImage(imageBytes),
              child: Container(
                height: 220,
                width: double.infinity,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Image.memory(
                  imageBytes,
                  fit: BoxFit.contain,
                ),
              ),
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: Colors.grey.shade50,
            borderRadius: BorderRadius.circular(8),
            child: ListTile(
              dense: true,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(color: Colors.grey.shade300),
              ),
              leading: Icon(
                _isVideo(type)
                    ? Icons.video_library_outlined
                    : Icons.insert_drive_file_outlined,
                color: Colors.blue.shade700,
              ),
              title: Text(_isVideo(type) ? "Vidéo" : "Document"),
              subtitle: Text(
                "Pièce #${piece['id'] ?? ''} • ${type.toUpperCase()}",
              ),
              trailing: const Icon(Icons.open_in_new),
              onTap: () => _openPiece(piece),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildActionsSection(int statut) {
    final role = widget.role;
    final bool peutClasserEnvoyer = role == 0 || role == 2;
    final bool peutTraiter = role == 0 || role == 3;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Statut actuel : ${mgpStatusLabel(statut)}",
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        if (peutClasserEnvoyer)
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _saving || statut == 3
                    ? null
                    : () => _updateStatut(3),
                icon: const Icon(Icons.archive_outlined),
                label: const Text("Classer"),
              ),
              ElevatedButton.icon(
                onPressed: _saving || statut == 1
                    ? null
                    : () => _updateStatut(1),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange.shade700,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.send_outlined),
                label: const Text("Envoyer au superviseur MGP"),
              ),
            ],
          ),
        if (peutClasserEnvoyer && peutTraiter)
          const SizedBox(height: 12),
        if (peutTraiter) ...[
          TextField(
            controller: _noteController,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: "Note de traitement",
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          ElevatedButton.icon(
            onPressed: _saving ? null : _traiterPlainte,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green.shade700,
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
                : const Icon(Icons.task_alt_outlined),
            label: const Text("Traiter la plainte"),
          ),
        ],
        if (peutClasserEnvoyer && !peutTraiter)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              "Le profil MGP orientation peut uniquement classer la plainte ou l'envoyer au superviseur MGP.",
              style: TextStyle(
                color: Colors.grey.shade700,
                fontSize: 12.5,
              ),
            ),
          ),
        if (!peutClasserEnvoyer && !peutTraiter)
          Text(
            "Aucune action disponible pour votre rôle.",
            style: TextStyle(color: Colors.grey.shade700),
          ),
      ],
    );
  }

  bool _isImage(String type) {
    return [
      'jpg',
      'jpeg',
      'png',
      'gif',
      'bmp',
      'webp',
      'tif',
      'tiff',
      'raw',
      'cr2',
      'nef',
      'orf',
      'sr2',
    ].contains(type.toLowerCase());
  }

  bool _isVideo(String type) {
    return [
      'mp4',
      'mov',
      'wmv',
      'avi',
      'avchd',
      'flv',
      'f4v',
      'swf',
      'mkv',
      'mpeg-2',
      'webm',
    ].contains(type.toLowerCase());
  }

  String? _pieceUrl(Map<String, dynamic> piece) {
    final raw = '${piece['url'] ?? ''}'.trim();
    if (raw.isEmpty) return null;
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      return raw;
    }
    return Connexion.lien + raw.replaceFirst(RegExp(r'^/+'), '');
  }

  Uint8List? _decodePiece(Map<String, dynamic> piece) {
    try {
      final raw = '${piece['donne'] ?? ''}'.trim();
      if (raw.isEmpty) return null;
      return base64Decode(raw);
    } catch (_) {
      return null;
    }
  }

  Future<File?> _writePieceFile(Map<String, dynamic> piece) async {
    try {
      final bytes = _decodePiece(piece);
      if (bytes == null) return null;
      final dir = tempDirectory ?? Directory.systemTemp.path;
      final type = '${piece['type'] ?? 'bin'}';
      final file = File('$dir\\${piece['id'] ?? DateTime.now().millisecondsSinceEpoch}.$type');
      await file.writeAsBytes(bytes, flush: true);
      return file;
    } catch (_) {
      return null;
    }
  }

  void _showImage(Uint8List bytes) {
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
                  child: Image.memory(bytes, fit: BoxFit.contain),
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

  void _showImageUrl(String url) {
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
                    loadingBuilder: (context, child, progress) {
                      if (progress == null) return child;
                      return const Center(
                        child: CircularProgressIndicator(color: Colors.white),
                      );
                    },
                    errorBuilder: (context, error, stackTrace) => const Center(
                      child: Icon(
                        Icons.broken_image_outlined,
                        color: Colors.white70,
                        size: 48,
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

  Future<void> _openVideoUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      final controller = VideoPlayerController.networkUrl(uri);
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      await controller.play();
      await showDialog<void>(
        context: context,
        builder: (context) {
          return Dialog(
            backgroundColor: Colors.black,
            insetPadding: const EdgeInsets.all(24),
            child: Stack(
              children: [
                Center(
                  child: AspectRatio(
                    aspectRatio: controller.value.aspectRatio,
                    child: VideoPlayer(controller),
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
      await controller.dispose();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Impossible de lire la vidéo."),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _openPiece(Map<String, dynamic> piece) async {
    final type = '${piece['type'] ?? ''}';
    final url = _pieceUrl(piece);
    if (url != null) {
      if (_isVideo(type)) {
        await _openVideoUrl(url);
        return;
      }
      final uri = Uri.tryParse(url);
      if (uri != null) {
        try {
          final opened =
              await launchUrl(uri, mode: LaunchMode.externalApplication);
          if (opened) return;
        } catch (_) {}
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Impossible d'ouvrir cette pièce jointe."),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    final file = await _writePieceFile(piece);
    if (!mounted) return;
    if (file == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Impossible de lire cette pièce jointe."),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (_isVideo(type)) {
      try {
        final controller = VideoPlayerController.file(file);
        await controller.initialize();
        if (!mounted) {
          await controller.dispose();
          return;
        }
        await controller.play();
        await showDialog<void>(
          context: context,
          builder: (context) {
            return Dialog(
              backgroundColor: Colors.black,
              insetPadding: const EdgeInsets.all(24),
              child: Stack(
                children: [
                  Center(
                    child: AspectRatio(
                      aspectRatio: controller.value.aspectRatio,
                      child: VideoPlayer(controller),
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
        await controller.dispose();
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Impossible de lire la vidéo."),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
      return;
    }

    try {
      final shell = Shell();
      await shell.run('Start chrome "${file.path}"');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Impossible d'ouvrir le fichier : ${file.path}"),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}

class MgpStatusBadge extends StatelessWidget {
  const MgpStatusBadge({required this.status, this.large = false});

  final int status;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final color = mgpStatusColor(status);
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
          Icon(mgpStatusIcon(status), size: large ? 18 : 15, color: color),
          const SizedBox(width: 6),
          Text(
            mgpStatusLabel(status),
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
  _FieldValue(this.label, this.value, {this.highlightRed = false});

  final String label;
  final String value;
  final bool highlightRed;
}

class _PlainteLocationCard extends StatefulWidget {
  const _PlainteLocationCard({required this.plainte});

  final Map<String, dynamic> plainte;

  @override
  State<_PlainteLocationCard> createState() => _PlainteLocationCardState();
}

class _PlainteLocationCardState extends State<_PlainteLocationCard> {
  bool _expanded = false;

  double? get _lat => _plainteDouble(widget.plainte['latitude']);
  double? get _lon => _plainteDouble(widget.plainte['longitude']);

  bool get _hasCoords {
    final lat = _lat;
    final lon = _lon;
    if (lat == null || lon == null) return false;
    if (lat == 0 && lon == 0) return false;
    return lat.abs() <= 90 && lon.abs() <= 180;
  }

  String get _reference => plainteText(
        widget.plainte,
        ['reference'],
        fallback: '#${widget.plainte['id'] ?? ''}',
      );

  String get _addressLine {
    final parts = [
      plainteText(widget.plainte, ['etablissement']),
      plainteText(widget.plainte, ['province']),
      plainteText(widget.plainte, ['province_education']),
    ].where((value) => value.isNotEmpty).toList();
    return parts.join(' • ');
  }

  String get _googleUrl {
    final lat = _lat!.toStringAsFixed(6);
    final lon = _lon!.toStringAsFixed(6);
    return 'https://www.google.com/maps/search/?api=1&query=$lat,$lon';
  }

  String get _osmUrl {
    final lat = _lat!.toStringAsFixed(6);
    final lon = _lon!.toStringAsFixed(6);
    return 'https://www.openstreetmap.org/?mlat=$lat&mlon=$lon#map=15/$lat/$lon';
  }

  Future<void> _copyCoords() async {
    final text = '${_lat!.toStringAsFixed(6)}, ${_lon!.toStringAsFixed(6)}';
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Coordonnées copiées.")),
      );
    }
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Impossible d'ouvrir la carte."),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final province = plainteText(widget.plainte, ['province']);
    final provinceEducation =
        plainteText(widget.plainte, ['province_education']);
    final lat = _lat;
    final lon = _lon;
    final hasCoords = _hasCoords;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _KeyValueGrid(values: [
          _FieldValue("Province", province),
          _FieldValue("Province éducationnelle", provinceEducation),
          _FieldValue(
            "Latitude",
            hasCoords ? lat!.toStringAsFixed(6) : '',
          ),
          _FieldValue(
            "Longitude",
            hasCoords ? lon!.toStringAsFixed(6) : '',
          ),
          _FieldValue(
            "Source",
            hasCoords ? "GPS / formulaire mobile" : '',
          ),
        ]),
        const SizedBox(height: 12),
        if (!hasCoords)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.orange.shade200),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.location_off_outlined,
                  color: Colors.orange.shade800,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    "Aucune coordonnée géographique renseignée pour cette plainte.",
                  ),
                ),
              ],
            ),
          )
        else ...[
          OsmMapPreview(
            key: ValueKey(
              '${lat!.toStringAsFixed(6)},${lon!.toStringAsFixed(6)}-$_expanded',
            ),
            lat: lat!,
            lon: lon!,
            title: "Référence : $_reference",
            subtitle: _addressLine,
            height: _expanded ? 420 : 240,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _copyCoords,
                icon: const Icon(Icons.copy, size: 18),
                label: const Text("Copier"),
              ),
              OutlinedButton.icon(
                onPressed: () => _openUrl(_googleUrl),
                icon: const Icon(Icons.map_outlined, size: 18),
                label: const Text("Google Maps"),
              ),
              OutlinedButton.icon(
                onPressed: () => _openUrl(_osmUrl),
                icon: const Icon(Icons.public_outlined, size: 18),
                label: const Text("OpenStreetMap"),
              ),
              OutlinedButton.icon(
                onPressed: () => setState(() => _expanded = !_expanded),
                icon: Icon(
                  _expanded ? Icons.fullscreen_exit : Icons.fullscreen,
                  size: 18,
                ),
                label: Text(_expanded ? "Réduire la carte" : "Agrandir la carte"),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SelectableText(
            "Google Maps : $_googleUrl\nOpenStreetMap : $_osmUrl",
            style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
          ),
        ],
      ],
    );
  }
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
                    Container(
                      padding: item.highlightRed
                          ? const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            )
                          : EdgeInsets.zero,
                      decoration: item.highlightRed
                          ? BoxDecoration(
                              color: Colors.red.shade50,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: Colors.red.shade300),
                            )
                          : null,
                      child: Text(
                        item.value,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: item.highlightRed ? Colors.red.shade800 : null,
                        ),
                      ),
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
