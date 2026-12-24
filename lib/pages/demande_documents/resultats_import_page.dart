import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:educ_app_admin/utils/connexion.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class ResultatsImportPage extends StatefulWidget {
  const ResultatsImportPage({
    Key? key,
    required this.demandes,
    required this.user,
    this.onChanged,
  }) : super(key: key);

  final List<Map<String, dynamic>> demandes;
  final Map user;
  final VoidCallback? onChanged;

  @override
  State<ResultatsImportPage> createState() => _ResultatsImportPageState();
}

class _ResultatsImportPageState extends State<ResultatsImportPage> {
  static const _bleu = Color(0xFF1D4ED8);
  static const _encre = Color(0xFF0F2A4A);
  static const _identite = <String, String>{
    'nomComplet': 'Nom complet',
    'nom': 'Nom',
    'postnom': 'Postnom',
    'prenom': 'Prénom',
    'dateNaissance': 'Date de naissance',
    'ecole': 'Établissement',
    'annee': 'Année scolaire',
    'option': 'Option',
    'reference': 'Référence / matricule',
    'pourcentage': 'Pourcentage',
    'mention': 'Mention',
  };

  final _client = http.Client();
  final _annee = TextEditingController();
  List<String> _types = [];
  List<Map<String, dynamic>> _imports = [];
  List<String> _headers = [];
  List<Map<String, dynamic>> _preview = [];
  Map<String, dynamic>? _importSelectionne;
  final Map<String, String> _mappageIdentite = {};
  final List<_MappingResultat> _mappageResultats = [];
  String? _type;
  String? _cheminFichier;
  double _progression = 0;
  bool _chargement = true;
  bool _envoi = false;
  bool _chargeDetail = false;
  bool _sauvegardeMappage = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _charger();
  }


  @override
  void dispose() {
    _client.close();
    _annee.dispose();
    for (final row in _mappageResultats) {
      row.label.dispose();
    }
    super.dispose();
  }

  String get _base => '${Connexion.lien}documentscolaire/resultats';

  String _acteur() {
    for (final key in const ['nomComplet', 'nom', 'username', 'matricule']) {
      final value = widget.user[key]?.toString().trim() ?? '';
      if (value.isNotEmpty) return value;
    }
    return 'Administrateur';
  }

  Future<void> _charger() async {
    if (mounted) {
      setState(() {
        _chargement = true;
        _erreur = null;
      });
    }
    try {
      final typesResponse = await _client.get(
        Uri.parse('${Connexion.lien}documentscolaire/types'),
        headers: const {'Accept': 'application/json'},
      );
      final dynamic typesBody = _decode(typesResponse.body);
      if (typesResponse.statusCode >= 200 &&
          typesResponse.statusCode < 300 &&
          typesBody is List) {
        _types = typesBody
            .map((item) => item.toString().trim())
            .where((item) => item.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
      } else {
        _types = widget.demandes
            .map((item) => '${item['documenrDemande'] ?? ''}'.trim())
            .where((item) => item.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
      }
      final response = await _client.get(
        Uri.parse('$_base/imports'),
        headers: const {'Accept': 'application/json'},
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(_message(response.body, response.statusCode));
      }
      final dynamic body = _decode(response.body);
      _imports = body is List
          ? body
              .whereType<Map>()
              .map((row) => Map<String, dynamic>.from(row))
              .toList()
          : <Map<String, dynamic>>[];
      if (_imports.isNotEmpty && _importSelectionne == null) {
        _importSelectionne = _imports.first;
        await _chargerDetail(_id(_importSelectionne!['id']));
      }
      if (mounted) setState(() => _chargement = false);
    } catch (error) {
      if (mounted) {
        setState(() {
          _chargement = false;
          _erreur = '$error';
        });
      }
    }
  }

  dynamic _decode(String raw) {
    if (raw.trim().isEmpty) return null;
    try {
      return jsonDecode(raw);
    } catch (_) {
      return raw;
    }
  }

  String _message(String raw, int status) {
    final body = _decode(raw);
    if (body is Map && body['error'] != null) return body['error'].toString();
    if (status == 404) {
      return 'La route d’import des résultats est absente du serveur EPST appelé. '
          'Redémarrez le serveur local mis à jour ou déployez cette version de l’API.';
    }
    return 'Erreur HTTP $status';
  }

  int _id(dynamic value) => int.tryParse('$value') ?? 0;

  String _normaliserEntete(String value) {
    return value
        .toLowerCase()
        .replaceAll(RegExp(r'[àáâä]'), 'a')
        .replaceAll(RegExp(r'[èéêë]'), 'e')
        .replaceAll(RegExp(r'[ìíîï]'), 'i')
        .replaceAll(RegExp(r'[òóôö]'), 'o')
        .replaceAll(RegExp(r'[ùúûü]'), 'u')
        .replaceAll('ç', 'c')
        .replaceAll(RegExp(r'[^a-z0-9%]+'), ' ')
        .trim();
  }

  Uri _uri(String path) => Uri.parse('$_base$path');

  Future<Map<String, dynamic>> _jsonRequest(
    String method,
    String path, {
    Map<String, dynamic>? data,
  }) async {
    final uri = _uri(path);
    final headers = const {
      'Accept': 'application/json',
      'Content-Type': 'application/json; charset=utf-8',
    };
    late http.Response response;
    if (method == 'GET') {
      response = await _client
          .get(uri, headers: headers)
          .timeout(const Duration(minutes: 2));
    } else if (method == 'PUT') {
      response = await _client
          .put(uri, headers: headers, body: jsonEncode(data ?? {}))
          .timeout(const Duration(minutes: 2));
    } else {
      response = await _client
          .post(uri, headers: headers, body: jsonEncode(data ?? {}))
          .timeout(const Duration(minutes: 2));
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
          _message(utf8.decode(response.bodyBytes), response.statusCode));
    }
    final dynamic body = _decode(utf8.decode(response.bodyBytes));
    return body is Map ? Map<String, dynamic>.from(body) : <String, dynamic>{};
  }

  Future<void> _choisirFichier() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['xlsx', 'csv'],
      withData: false,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.single;
    if (file.path == null || file.path!.isEmpty) {
      _alerte('Le chemin du fichier n’est pas disponible sur cet appareil.');
      return;
    }
    setState(() => _cheminFichier = file.path);
  }

  Future<void> _importer() async {
    final type = _type?.trim() ?? '';
    final annee = _annee.text.trim();
    final path = _cheminFichier;
    if (type.isEmpty || annee.isEmpty || path == null) {
      _alerte('Choisissez un type, une année scolaire et un fichier.');
      return;
    }
    final file = File(path);
    final filename = path.split(Platform.pathSeparator).last;
    final extension = filename.split('.').last.toLowerCase();
    final contentType = extension == 'csv'
        ? 'text/csv; charset=utf-8'
        : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
    setState(() {
      _envoi = true;
      _progression = 0;
      _erreur = null;
    });
    try {
      final size = await file.length();
      final empreinte = await sha256.bind(file.openRead()).first;
      final ticket = await _jsonRequest('POST', '/imports', data: {
        'typeDocument': type,
        'anneeScolaire': annee,
        'nomFichier': filename,
        'contentType': contentType,
        'acteur': _acteur(),
        'sha256': empreinte.toString(),
      });
      final uploadUrl = ticket['uploadUrl']?.toString() ?? '';
      final importId = _id(ticket['id']);
      final maxBytes = int.tryParse('${ticket['maxFileSizeBytes'] ?? ''}');
      if (maxBytes != null && size > maxBytes) {
        throw StateError(
            'Le fichier dépasse la limite autorisée de ${_taille(maxBytes)}.');
      }
      if (uploadUrl.isEmpty || importId <= 0) {
        throw StateError('Le serveur n’a pas fourni de destination d’envoi.');
      }
      final upload = http.StreamedRequest('PUT', Uri.parse(uploadUrl));
      upload.contentLength = size;
      upload.headers.addAll(<String, String>{
        if (ticket['headers'] is Map)
          for (final entry in (ticket['headers'] as Map).entries)
            entry.key.toString(): entry.value.toString(),
        'Content-Length': '$size',
      });
      final responseFuture =
          _client.send(upload).timeout(const Duration(minutes: 30));
      var sent = 0;
      final progressStream = file.openRead().transform(
        StreamTransformer<List<int>, List<int>>.fromHandlers(
          handleData: (chunk, sink) {
            sent += chunk.length;
            if (mounted) {
              setState(() => _progression = size == 0 ? 0 : sent / size);
            }
            sink.add(chunk);
          },
        ),
      );
      await upload.sink.addStream(progressStream);
      await upload.sink.close();
      final uploadResponse = await responseFuture;
      if (uploadResponse.statusCode < 200 || uploadResponse.statusCode >= 300) {
        throw Exception(
            'Échec du stockage du fichier : HTTP ${uploadResponse.statusCode}.');
      }
      await _jsonRequest('POST', '/imports/$importId/finaliser');
      if (mounted) {
        setState(() {
          _envoi = false;
          _progression = 1;
        });
        _info('Fichier reçu. Le serveur analyse les lignes en arrière-plan.');
      }
      await _attendreImport(importId);
    } catch (error) {
      if (mounted) {
        setState(() {
          _envoi = false;
          _erreur = '$error';
        });
      }
    }
  }

  Future<void> _attendreImport(int id) async {
    for (var attempt = 0; attempt < 240 && mounted; attempt++) {
      await Future<void>.delayed(const Duration(seconds: 3));
      if (!mounted) return;
      try {
        final detail = await _jsonRequest('GET', '/imports/$id');
        final status = detail['statut']?.toString() ?? '';
        if (status == 'A_MAPPER' || status == 'ERREUR' || status == 'DOUBLON') {
          await _chargerImports(id);
          if (status == 'A_MAPPER') {
            _info(
                'Analyse terminée. Configurez les colonnes avant la comparaison.');
          } else {
            _alerte(detail['erreur']?.toString() ??
                'Le traitement du fichier a échoué.');
          }
          return;
        }
      } catch (_) {
        // Le traitement serveur continue même si une actualisation échoue.
      }
    }
    if (mounted) await _chargerImports(id);
  }

  Future<void> _chargerImports([int? selection]) async {
    try {
      final response = await _client.get(_uri('/imports'));
      if (response.statusCode < 200 || response.statusCode >= 300) return;
      final dynamic body = _decode(response.body);
      final rows = body is List
          ? body
              .whereType<Map>()
              .map((row) => Map<String, dynamic>.from(row))
              .toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _imports = rows;
        if (selection != null) {
          _importSelectionne = rows.cast<Map<String, dynamic>?>().firstWhere(
                (row) => row != null && _id(row['id']) == selection,
                orElse: () => null,
              );
        }
      });
      if (selection != null) await _chargerDetail(selection);
    } catch (_) {}
  }

  Future<void> _chargerDetail(int id) async {
    if (id <= 0) return;
    setState(() => _chargeDetail = true);
    try {
      final detail = await _jsonRequest('GET', '/imports/$id');
      final headers = (detail['entetes'] as List? ?? const [])
          .map((item) => item.toString())
          .toList();
      final preview = (detail['apercu'] as List? ?? const [])
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList();
      final mapping = detail['mappage'] is Map
          ? Map<String, dynamic>.from(detail['mappage'] as Map)
          : <String, dynamic>{};
      final identity = mapping['identite'] is Map
          ? Map<String, dynamic>.from(mapping['identite'] as Map)
          : <String, dynamic>{};
      final documentFields = mapping['champsDocument'] is Map
          ? Map<String, dynamic>.from(mapping['champsDocument'] as Map)
          : <String, dynamic>{};
      for (final row in _mappageResultats) {
        row.label.dispose();
      }
      if (!mounted) return;
      setState(() {
        _importSelectionne = detail;
        _headers = headers;
        _preview = preview;
        _mappageIdentite
          ..clear()
          ..addEntries(_identite.keys
              .map((key) => MapEntry(key, identity[key]?.toString() ?? '')));
        final identiteVide =
            _mappageIdentite.values.every((valeur) => valeur.trim().isEmpty);
        if (identiteVide && headers.isNotEmpty) {
          const alias = <String, List<String>>{
            'nomComplet': ['nms_cdt', 'nom complet'],
            'dateNaissance': ['daten', 'date de naissance'],
            'ecole': ['nm_ets', 'ecole', 'etablissement'],
            'option': ['cd_op', 'nm_op', 'option'],
            'reference': ['cd_cdt', 'nid', 'reference'],
            'pourcentage': ['%', 'pourcentage'],
            'mention': ['mention'],
          };
          final parEntete = <String, String>{
            for (final header in headers) _normaliserEntete(header): header,
          };
          for (final entry in alias.entries) {
            if (!_identite.containsKey(entry.key)) continue;
            for (final candidat in entry.value) {
              final trouve = parEntete[_normaliserEntete(candidat)];
              if (trouve != null) {
                _mappageIdentite[entry.key] = trouve;
                break;
              }
            }
          }
        }
        _mappageResultats
          ..clear()
          ..addAll(documentFields.entries.map((entry) => _MappingResultat(
                label: TextEditingController(text: entry.key),
                source: entry.value.toString(),
              )));
        if (_mappageResultats.isEmpty && headers.isNotEmpty) {
          var source = headers.last;
          var label = 'Cote / résultat';
          for (final header in headers) {
            final normalise = _normaliserEntete(header);
            if (normalise == '%' || normalise.contains('pourcent')) {
              source = header;
              label = 'Pourcentage';
              break;
            }
          }
          _mappageResultats.add(_MappingResultat(
            label: TextEditingController(text: label),
            source: source,
          ));
        }
      });
    } catch (error) {
      if (mounted) _alerte('$error');
    } finally {
      if (mounted) setState(() => _chargeDetail = false);
    }
  }

  Future<void> _enregistrerMappage() async {
    final item = _importSelectionne;
    if (item == null) return;
    final identity = <String, String>{
      for (final key in _identite.keys) key: _mappageIdentite[key] ?? '',
    };
    if (identity.values.every((column) => column.isEmpty)) {
      _alerte(
          'Mappez au moins une colonne d’identité pour comparer les élèves.');
      return;
    }
    final fields = <String, String>{};
    for (final row in _mappageResultats) {
      final label = row.label.text.trim();
      if (label.isNotEmpty && row.source.isNotEmpty) fields[label] = row.source;
    }
    setState(() => _sauvegardeMappage = true);
    try {
      await _jsonRequest('PUT', '/imports/${_id(item['id'])}/mappage', data: {
        'identite': identity,
        'champsDocument': fields,
      });
      _info('Mappage enregistré. L’indexation des candidats a commencé.');
      await _attendreIndexation(_id(item['id']));
    } catch (error) {
      _alerte('$error');
    } finally {
      if (mounted) setState(() => _sauvegardeMappage = false);
    }
  }

  Future<void> _attendreIndexation(int id) async {
    for (var attempt = 0; attempt < 240 && mounted; attempt++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      if (!mounted) return;
      try {
        final detail = await _jsonRequest('GET', '/imports/$id');
        final status = detail['statut']?.toString() ?? '';
        if (status == 'PRET' || status == 'ERREUR') {
          await _chargerImports(id);
          if (status == 'PRET') {
            _info('Le fichier est prêt pour les comparaisons humaines.');
          } else {
            _alerte(detail['erreur']?.toString() ?? 'Indexation impossible.');
          }
          return;
        }
      } catch (_) {}
    }
    if (mounted) await _chargerImports(id);
  }

  Future<void> _relancerImport(Map<String, dynamic> item) async {
    final id = _id(item['id']);
    if (id <= 0) return;
    try {
      await _jsonRequest('POST', '/imports/$id/relancer');
      _info('Import relancé.');
      await _attendreImport(id);
    } catch (error) {
      _alerte('$error');
    }
  }

  String _taille(int bytes) {
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} Go';
    }
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(0)} Mo';
    }
    return '${(bytes / 1024).ceil()} Ko';
  }

  void _info(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _alerte(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: const Color(0xFFB42318),
      duration: const Duration(seconds: 6),
    ));
  }

  @override
  Widget build(BuildContext context) {
    if (_chargement) return const Center(child: CircularProgressIndicator());
    if (_erreur != null && _imports.isEmpty) {
      return Center(
          child: _emptyState(
        icon: Icons.cloud_off_rounded,
        title: 'Import indisponible',
        message: _erreur!,
        action: OutlinedButton.icon(
            onPressed: _charger,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Réessayer')),
      ));
    }
    return LayoutBuilder(builder: (context, constraints) {
      final narrow = constraints.maxWidth < 980;
      return SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _intro(),
          const SizedBox(height: 16),
          if (narrow) ...[
            _uploadPanel(),
            const SizedBox(height: 14),
            _importsPanel(),
          ] else
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 5, child: _uploadPanel()),
              const SizedBox(width: 14),
              Expanded(flex: 4, child: _importsPanel()),
            ]),
          const SizedBox(height: 16),
          if (_importSelectionne?['statut'] == 'A_MAPPER') ...[
            const SizedBox(height: 16),
            _mappingPanel(),
          ],
          const SizedBox(height: 16),
          _hint(
            Icons.fact_check_outlined,
            "La validation se fait dans l'onglet Demandes : sélectionnez une demande puis cliquez sur « Valider la demande » pour afficher la comparaison.",
          ),
        ]),
      );
    });
  }

  Widget _intro() => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(
              colors: [Color(0xFF0F2A4A), Color(0xFF1D4ED8)]),
          boxShadow: [
            BoxShadow(
                color: _bleu.withAlpha(28),
                blurRadius: 18,
                offset: const Offset(0, 8))
          ],
        ),
        child: Row(children: [
          Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                  color: Colors.white.withAlpha(28),
                  borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.table_view_rounded,
                  color: Colors.white, size: 26)),
          const SizedBox(width: 14),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text('Archives de résultats',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w800)),
                SizedBox(height: 4),
                Text(
                    'Import national, colonnes variables et comparaison humaine avant génération.',
                    style: TextStyle(color: Color(0xFFDCE8FF), fontSize: 12.5)),
              ])),
          const Icon(Icons.verified_user_outlined, color: Colors.white70),
        ]),
      );

  Widget _uploadPanel() => _panel(
        icon: Icons.cloud_upload_outlined,
        title: 'Importer un fichier',
        subtitle: 'Le transfert se fait directement vers le stockage sécurisé.',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          DropdownButtonFormField<String>(
            value: _types.contains(_type) ? _type : null,
            decoration: _decoration('Type de document concerné'),
            isExpanded: true,
            items: _types
                .map((type) => DropdownMenuItem(
                    value: type,
                    child: Text(type, overflow: TextOverflow.ellipsis)))
                .toList(),
            onChanged: _envoi ? null : (value) => setState(() => _type = value),
          ),
          const SizedBox(height: 6),
          const Text(
              'Choisissez le titre scolaire correspondant aux résultats importés (ex. Diplôme d’État, relevé de côtes).',
              style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
          const SizedBox(height: 12),
          TextField(
              controller: _annee,
              enabled: !_envoi,
              decoration: _decoration('Année scolaire', hint: 'Ex. 2024-2025')),
          const SizedBox(height: 12),
          InkWell(
            onTap: _envoi ? null : _choisirFichier,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFCBD5E1))),
              child: Row(children: [
                const Icon(Icons.attach_file_rounded, color: _bleu),
                const SizedBox(width: 9),
                Expanded(
                    child: Text(
                        _cheminFichier == null
                            ? 'Sélectionner un classeur Excel (.xlsx) ou CSV'
                            : _cheminFichier!
                                .split(Platform.pathSeparator)
                                .last,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.w600, color: _encre))),
                const Icon(Icons.folder_open_rounded, color: Color(0xFF64748B)),
              ]),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
              'Les colonnes changent selon l’année : vous les associez après l’analyse.',
              style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
          if (_envoi) ...[
            const SizedBox(height: 16),
            LinearProgressIndicator(
                value: _progression == 0 ? null : _progression,
                minHeight: 7,
                borderRadius: BorderRadius.circular(9)),
            const SizedBox(height: 6),
            Text('Envoi ${(100 * _progression).round()} %',
                style: const TextStyle(fontSize: 12, color: _bleu)),
          ],
          if (_erreur != null) ...[
            const SizedBox(height: 10),
            Text(_erreur!,
                style: const TextStyle(color: Color(0xFFB42318), fontSize: 12)),
          ],
          const SizedBox(height: 16),
          SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _envoi ? null : _importer,
                icon: _envoi
                    ? const SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.upload_rounded),
                label:
                    Text(_envoi ? 'Import en cours…' : 'Envoyer et analyser'),
                style: FilledButton.styleFrom(
                    backgroundColor: _bleu,
                    padding: const EdgeInsets.symmetric(vertical: 14)),
              )),
        ]),
      );

  Widget _importsPanel() => _panel(
        icon: Icons.inventory_2_outlined,
        title: 'Fichiers importés',
        subtitle: '${_imports.length} import(s) dans les archives',
        trailing: IconButton(
            tooltip: 'Actualiser',
            onPressed: _charger,
            icon: const Icon(Icons.refresh_rounded, color: _bleu)),
        child: _imports.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(18),
                child: Text('Aucun fichier importé pour le moment.',
                    style: TextStyle(color: Color(0xFF64748B))))
            : Column(children: _imports.map(_importTile).toList()),
      );

  Widget _importTile(Map<String, dynamic> item) {
    final selected = '${_importSelectionne?['id']}' == '${item['id']}';
    final status = '${item['statut'] ?? ''}';
    final progress = const {'UPLOAD', 'A_TRAITER', 'TRAITEMENT', 'INDEXATION'}
        .contains(status);
    return InkWell(
      onTap: () => _chargerDetail(_id(item['id'])),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
            color: selected ? const Color(0xFFEFF6FF) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: selected
                    ? const Color(0xFF93C5FD)
                    : const Color(0xFFE2E8F0))),
        child: Row(children: [
          Icon(progress ? Icons.sync_rounded : Icons.description_outlined,
              color: progress ? const Color(0xFFD97706) : _bleu),
          const SizedBox(width: 9),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text('${item['nomFichier'] ?? 'Fichier'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: _encre,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5)),
                const SizedBox(height: 2),
                Text(
                    '${item['typeDocument'] ?? ''} • ${item['anneeScolaire'] ?? ''} • ${item['nombreLignes'] ?? 0} lignes',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Color(0xFF64748B), fontSize: 10.5)),
              ])),
          const SizedBox(width: 8),
          _statusChip(status),
          if (status == 'ERREUR')
            IconButton(
              tooltip: 'Relancer le traitement',
              onPressed: () => _relancerImport(item),
              icon: const Icon(Icons.restart_alt_rounded, color: _bleu),
            ),
        ]),
      ),
    );
  }

  Widget _mappingPanel() => _panel(
        icon: Icons.account_tree_outlined,
        title: 'Associer les colonnes',
        subtitle:
            '${_importSelectionne?['nomFichier'] ?? ''} • ${_headers.length} colonnes trouvées',
        child: _chargeDetail
            ? const Center(
                child: Padding(
                    padding: EdgeInsets.all(20),
                    child: CircularProgressIndicator()))
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Identité et comparaison',
                    style:
                        TextStyle(fontWeight: FontWeight.w800, color: _encre)),
                const SizedBox(height: 10),
                Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: _identite.entries
                        .map((entry) => SizedBox(
                              width: 250,
                              child: DropdownButtonFormField<String>(
                                value: _headers.contains(
                                            _mappageIdentite[entry.key]) &&
                                        _mappageIdentite[entry.key]!.isNotEmpty
                                    ? _mappageIdentite[entry.key]
                                    : null,
                                decoration: _decoration(entry.value),
                                isExpanded: true,
                                items: [
                                  const DropdownMenuItem<String>(
                                      value: '', child: Text('Non renseigné')),
                                  ..._headers.map((header) => DropdownMenuItem(
                                      value: header,
                                      child: Text(header,
                                          overflow: TextOverflow.ellipsis)))
                                ],
                                onChanged: (value) => setState(() =>
                                    _mappageIdentite[entry.key] = value ?? ''),
                              ),
                            ))
                        .toList()),
                const SizedBox(height: 18),
                Row(children: [
                  const Expanded(
                      child: Text('Champs à afficher sur le document',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, color: _encre))),
                  TextButton.icon(
                      onPressed: () => setState(() => _mappageResultats.add(
                          _MappingResultat(
                              label: TextEditingController(),
                              source: _headers.isEmpty ? '' : _headers.first))),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Ajouter un champ')),
                ]),
                if (_mappageResultats.isEmpty)
                  const Text(
                      'Aucun champ de résultat sélectionné. Ajoutez le pourcentage, la mention ou les cotes à afficher.',
                      style: TextStyle(color: Color(0xFF64748B), fontSize: 12)),
                ..._mappageResultats.asMap().entries.map((entry) => Padding(
                      padding: const EdgeInsets.only(bottom: 9),
                      child: Row(children: [
                        Expanded(
                            child: TextField(
                                controller: entry.value.label,
                                decoration:
                                    _decoration('Libellé du document'))),
                        const SizedBox(width: 10),
                        Expanded(
                            child: DropdownButtonFormField<String>(
                          value: _headers.contains(entry.value.source)
                              ? entry.value.source
                              : null,
                          decoration: _decoration('Colonne source'),
                          isExpanded: true,
                          items: _headers
                              .map((header) => DropdownMenuItem(
                                  value: header,
                                  child: Text(header,
                                      overflow: TextOverflow.ellipsis)))
                              .toList(),
                          onChanged: (value) =>
                              setState(() => entry.value.source = value ?? ''),
                        )),
                        IconButton(
                            tooltip: 'Retirer',
                            onPressed: () => setState(() {
                                  _mappageResultats
                                      .removeAt(entry.key)
                                      .label
                                      .dispose();
                                }),
                            icon: const Icon(Icons.close_rounded,
                                color: Color(0xFF64748B))),
                      ]),
                    )),
                if (_preview.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  const Text('Aperçu des premières lignes',
                      style: TextStyle(
                          fontWeight: FontWeight.w700, color: _encre)),
                  const SizedBox(height: 6),
                  ..._preview.take(3).map(
                        (row) => Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 5),
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(9)),
                            child: Text('${row['valeurs'] ?? {}}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 10.5, color: Color(0xFF475569)))),
                      ),
                ],
                const SizedBox(height: 14),
                Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.icon(
                      onPressed:
                          _sauvegardeMappage ? null : _enregistrerMappage,
                      icon: _sauvegardeMappage
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.save_outlined),
                      label: const Text('Enregistrer le mappage'),
                      style: FilledButton.styleFrom(backgroundColor: _bleu),
                    )),
              ]),
      );

  Widget _panel(
          {required IconData icon,
          required String title,
          required String subtitle,
          required Widget child,
          Widget? trailing}) =>
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: const Color(0xFFE2E8F0)),
            boxShadow: [
              BoxShadow(
                  color: const Color(0xFF0F172A).withAlpha(7),
                  blurRadius: 16,
                  offset: const Offset(0, 5))
            ]),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
                width: 37,
                height: 37,
                decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(11)),
                child: Icon(icon, color: _bleu, size: 20)),
            const SizedBox(width: 10),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: _encre)),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      style: const TextStyle(
                          fontSize: 11.5, color: Color(0xFF64748B))),
                ])),
            if (trailing != null) trailing,
          ]),
          const SizedBox(height: 14),
          child,
        ]),
      );

  InputDecoration _decoration(String label, {String? hint}) => InputDecoration(
        labelText: label,
        hintText: hint,
        isDense: true,
        filled: true,
        fillColor: const Color(0xFFFBFCFE),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: const BorderSide(color: _bleu, width: 1.5)),
      );

  Widget _statusChip(String status) {
    String label = status;
    if (status == 'PRET') {
      label = 'Prêt';
    }
    if (status == 'A_MAPPER') {
      label = 'À mapper';
    }
    if (status == 'A_TRAITER' ||
        status == 'TRAITEMENT' ||
        status == 'INDEXATION') {
      label = 'En cours';
    }
    if (status == 'ERREUR') {
      label = 'Erreur';
    }
    if (status == 'DOUBLON') {
      label = 'Doublon';
    }
    if (status == 'UPLOAD') {
      label = 'Upload';
    }
    final color = status == 'PRET'
        ? const Color(0xFF15803D)
        : status == 'ERREUR' || status == 'DOUBLON'
            ? const Color(0xFFB42318)
            : const Color(0xFFB45309);
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
            color: color.withAlpha(15),
            borderRadius: BorderRadius.circular(20)),
        child: Text(label,
            style: TextStyle(
                fontSize: 10, color: color, fontWeight: FontWeight.w800)));
  }

  Widget _hint(IconData icon, String message) => Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(11)),
      child: Row(children: [
        Icon(icon, size: 18, color: const Color(0xFF64748B)),
        const SizedBox(width: 8),
        Expanded(
            child: Text(message,
                style: const TextStyle(color: Color(0xFF475569), fontSize: 12)))
      ]));

  Widget _emptyState(
          {required IconData icon,
          required String title,
          required String message,
          Widget? action}) =>
      Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
          decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(13)),
          child: Column(children: [
            Icon(icon, color: const Color(0xFF94A3B8), size: 30),
            const SizedBox(height: 8),
            Text(title,
                style: const TextStyle(
                    color: _encre, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFF64748B), fontSize: 12)),
            if (action != null) ...[const SizedBox(height: 12), action],
          ]));
}

class _MappingResultat {
  _MappingResultat({required this.label, required this.source});
  final TextEditingController label;
  String source;
}
