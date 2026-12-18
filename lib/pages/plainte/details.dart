import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:educ_app_admin/main.dart';
import 'package:educ_app_admin/utils/connexion.dart';
import 'package:flutter/material.dart';
import 'package:process_run/shell.dart';
import 'package:video_player/video_player.dart';

const List<String> mgpThematiques = [
  "Gratuité de l'enseignement",
  "Violences basées sur le genre",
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

String mgpThematiqueLabel(dynamic raw) {
  final text = raw?.toString().trim() ?? '';
  final index = int.tryParse(text);
  if (index != null && index >= 0 && index < mgpThematiques.length) {
    return mgpThematiques[index];
  }
  return text.isEmpty ? "Autres..." : text;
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

class Details extends StatefulWidget {
  Map<String, dynamic> element = {};
  State? state;
  int? role;
  VoidCallback? onUpdated;

  Details(
    this.element, {
    Key? key,
    this.state,
    this.role,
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

  Future<void> _updateStatut(int status, {String? note}) async {
    if (_saving) return;
    setState(() => _saving = true);

    try {
      final map = Map<String, dynamic>.from(widget.element);
      map['id_statut'] = status;
      final code = await Connexion.majPlainte(map);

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

      if (note != null && note.trim().isNotEmpty) {
        await Connexion.saveNote({
          "nom_admin": nomC,
          "reference": "${widget.element['reference'] ?? ''}",
          "note": note.trim(),
        });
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
                      Text(
                        thematique,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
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
          child: _KeyValueGrid(values: [
            _FieldValue("Nom", plainteText(plainte, ['nom'])),
            _FieldValue("Post-nom", plainteText(plainte, ['postnom'])),
            _FieldValue("Prénom", plainteText(plainte, ['prenom'])),
            _FieldValue("Sexe", plainteText(plainte, ['sexe'])),
            _FieldValue("Téléphone", plainteText(plainte, ['telephone'])),
            _FieldValue("Email", plainteText(plainte, ['email'])),
            _FieldValue("Profil", plainteText(plainte, ['profil'])),
            _FieldValue("Établissement", plainteText(plainte, ['etablissement'])),
          ]),
        ),
        const SizedBox(height: 16),
        _InfoSection(
          title: "Localisation",
          child: _KeyValueGrid(values: [
            _FieldValue("Province", plainteText(plainte, ['province'])),
            _FieldValue(
              "Province éducationnelle",
              plainteText(plainte, ['province_education']),
            ),
            _FieldValue(
              "Latitude",
              plainteInt(plainte['latitude']) == 0
                  ? ''
                  : '${plainte['latitude']}',
            ),
            _FieldValue(
              "Longitude",
              plainteInt(plainte['longitude']) == 0
                  ? ''
                  : '${plainte['longitude']}',
            ),
          ]),
        ),
        const SizedBox(height: 16),
        _InfoSection(
          title: "Plainte",
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _KeyValueGrid(values: [
                _FieldValue("Thématique", thematique),
                _FieldValue("Référence", reference),
                _FieldValue("Date", date),
                _FieldValue("Statut", mgpStatusLabel(statut)),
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
        final imageBytes = _isImage(type) ? _decodePiece(piece) : null;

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
                label: const Text("Envoyer"),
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

  Future<void> _openPiece(Map<String, dynamic> piece) async {
    final type = '${piece['type'] ?? ''}';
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
