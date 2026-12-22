import 'dart:async';

import 'package:educ_app_admin/pages/demande_documents/demande_documents_controller.dart';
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
  static const _navy = Color(0xFF0F2A4A);
  static const _blue = Color(0xFF1D4ED8);
  final TextEditingController _raison = TextEditingController();
  List<Map<String, dynamic>> _archives = [];
  List<Map<String, dynamic>> _candidats = [];
  final Set<String> _refuses = {};
  String? _archiveId;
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
  String get _acteur {
    for (final key in const ['nomComplet', 'nom', 'username', 'matricule']) {
      final value = widget.user[key]?.toString().trim() ?? '';
      if (value.isNotEmpty) return value;
    }
    return 'Administration';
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
    });
    try {
      final rows = await widget.controller.fetchCandidatsResultats(
        documentId: _documentId,
        importId: importId,
      );
      if (!mounted) return;
      setState(() => _candidats = rows);
    } catch (error) {
      if (mounted) setState(() => _erreur = '$error');
    } finally {
      if (mounted) setState(() => _chargementCandidats = false);
    }
  }

  Future<void> _decider(Map<String, dynamic> candidat, String action) async {
    if (action == 'APPROUVER') {
      final confirmer = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Confirmer la correspondance'),
          content: Text(
            'Le dossier présente ${_pourcentage(candidat['score'])} % de '
            'correspondance. Cette décision permettra de poursuivre la '
            'validation du document.',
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
      } else {
        setState(() => _refuses.add('${candidat['id']}'));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text(
                  'Correspondance refusée. Examinez les autres candidats.')),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$error'),
          backgroundColor: const Color(0xFFB42318),
          duration: const Duration(seconds: 6),
        ),
      );
    } finally {
      if (mounted) setState(() => _sauvegarde = false);
    }
  }

  double _valeur(dynamic value) =>
      value is num ? value.toDouble() : double.tryParse('$value') ?? 0;

  String _pourcentage(dynamic value) {
    final number = _valeur(value);
    return number.toStringAsFixed(number % 1 == 0 ? 0 : 1);
  }

  Color _couleurScore(double score) {
    if (score >= 90) return const Color(0xFF15803D);
    if (score >= 70) return const Color(0xFF0F766E);
    if (score >= 50) return const Color(0xFFB45309);
    return const Color(0xFFB42318);
  }

  String _niveau(double score) {
    if (score >= 90) return 'Très forte ressemblance';
    if (score >= 70) return 'Forte ressemblance';
    if (score >= 50) return 'Ressemblance moyenne';
    return 'Faible ressemblance';
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.of(context).size;
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 1050,
          maxHeight: screen.height * .9,
        ),
        child: SizedBox(
          width: 980,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _entete(),
                const SizedBox(height: 14),
                _resumeDemande(),
                const SizedBox(height: 14),
                if (_chargementArchives)
                  const Expanded(
                      child: Center(child: CircularProgressIndicator()))
                else if (_archives.isEmpty)
                  Expanded(child: _aucuneArchive())
                else ...[
                  _choixArchive(),
                  const SizedBox(height: 12),
                  Expanded(child: _listeCandidats()),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _entete() => Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(Icons.manage_search_rounded, color: _blue),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Vérification du résultat avant validation',
                  style: TextStyle(
                    color: _navy,
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Comparez les candidats et confirmez la correspondance en pourcentage.',
                  style:
                      TextStyle(color: Colors.blueGrey.shade700, fontSize: 12),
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
      );

  Widget _resumeDemande() {
    final nom = [
      widget.document['nom'],
      widget.document['postnom'],
      widget.document['prenom'],
    ].where((value) => value != null && '$value'.trim().isNotEmpty).join(' ');
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Wrap(
        spacing: 18,
        runSpacing: 6,
        children: [
          _resume('Demande', '#$_documentId'),
          _resume('Élève', nom.isEmpty ? 'Nom non renseigné' : nom),
          _resume('Date de naissance',
              '${widget.document['dateNaissance'] ?? '—'}'),
          _resume('Établissement', '${widget.document['ecole'] ?? '—'}'),
          _resume('Année', _annee.isEmpty ? '—' : _annee),
        ],
      ),
    );
  }

  Widget _resume(String label, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label,
              style: const TextStyle(color: Color(0xFF64748B), fontSize: 10)),
          const SizedBox(height: 2),
          Text(value,
              style: const TextStyle(
                  color: _navy, fontWeight: FontWeight.w700, fontSize: 12)),
        ],
      );

  Widget _choixArchive() => Row(
        children: [
          const Icon(Icons.archive_outlined, color: _blue, size: 19),
          const SizedBox(width: 8),
          const Text('Archive :',
              style: TextStyle(color: _navy, fontWeight: FontWeight.w700)),
          const SizedBox(width: 10),
          Expanded(
            child: DropdownButtonFormField<String>(
              value: _archives.any((item) => '${item['id']}' == _archiveId)
                  ? _archiveId
                  : null,
              isExpanded: true,
              decoration: InputDecoration(
                isDense: true,
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(9)),
              ),
              items: _archives
                  .map((item) => DropdownMenuItem<String>(
                        value: '${item['id']}',
                        child: Text(
                          '${item['nomFichier']} • ${item['nombreLignes'] ?? 0} lignes',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ))
                  .toList(),
              onChanged: _sauvegarde
                  ? null
                  : (value) {
                      setState(() => _archiveId = value);
                      unawaited(_chargerCandidats());
                    },
            ),
          ),
        ],
      );

  Widget _listeCandidats() {
    if (_erreur != null) {
      return _etat(
        Icons.cloud_off_outlined,
        'Comparaison impossible',
        _erreur!,
      );
    }
    if (_chargementCandidats) {
      return const Center(child: CircularProgressIndicator());
    }
    final rows = _candidats
        .where((item) => !_refuses.contains('${item['id']}'))
        .toList();
    if (rows.isEmpty) {
      return _etat(
        Icons.search_off_rounded,
        'Aucun candidat à afficher',
        'Aucune correspondance n’a été trouvée pour cette archive, ou tous les candidats ont été refusés. Vérifiez les colonnes associées dans l’onglet Résultats.',
      );
    }
    return ListView.separated(
      itemCount: rows.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) => _candidat(rows[index], index + 1),
    );
  }

  Widget _candidat(Map<String, dynamic> item, int rang) {
    final score = _valeur(item['score']);
    final couleur = _couleurScore(score);
    final facteurs = (item['comparaison'] as List? ?? const [])
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
    final output = item['champsDocument'] is Map
        ? Map<String, dynamic>.from(item['champsDocument'] as Map)
        : <String, dynamic>{};
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFDCE5F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F2A4A).withAlpha(8),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _scoreRing(score, couleur),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Candidat $rang • ligne ${item['numeroLigne'] ?? '—'}',
                      style: const TextStyle(
                          color: _navy,
                          fontSize: 15,
                          fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _niveau(score),
                      style: TextStyle(
                          color: couleur,
                          fontWeight: FontWeight.w700,
                          fontSize: 12),
                    ),
                    const SizedBox(height: 8),
                    Wrap(spacing: 7, runSpacing: 6, children: [
                      _tag(
                        item['memeEcole'] == true
                            ? 'Même établissement'
                            : item['memeEcole'] == false
                                ? 'Établissement différent'
                                : 'Établissement non comparé',
                        item['memeEcole'] == true,
                      ),
                      _tag('Année $_annee', true),
                    ]),
                  ],
                ),
              ),
            ],
          ),
          if (facteurs.isNotEmpty) ...[
            const SizedBox(height: 13),
            const Text(
              'Détail de la comparaison',
              style: TextStyle(
                  color: _navy, fontWeight: FontWeight.w800, fontSize: 12),
            ),
            const SizedBox(height: 8),
            ...facteurs.map(_facteur),
          ],
          if (output.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text(
              'Valeurs qui seront inscrites',
              style: TextStyle(
                  color: _navy, fontWeight: FontWeight.w800, fontSize: 12),
            ),
            const SizedBox(height: 5),
            Wrap(
              spacing: 7,
              runSpacing: 6,
              children: output.entries
                  .map((entry) => Chip(
                        visualDensity: VisualDensity.compact,
                        backgroundColor: const Color(0xFFF1F5F9),
                        label: Text(
                          '${entry.key} : ${entry.value}',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ))
                  .toList(),
            ),
          ],
          const SizedBox(height: 10),
          TextField(
            controller: _raison,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: 'Observation de validation (facultatif)',
              isDense: true,
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(9)),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed:
                    _sauvegarde ? null : () => _decider(item, 'APPROUVER'),
                icon: _sauvegarde
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.verified_outlined),
                label: const Text('Confirmer cette correspondance'),
                style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF15803D)),
              ),
              OutlinedButton.icon(
                onPressed: _sauvegarde ? null : () => _decider(item, 'REFUSER'),
                icon: const Icon(Icons.close_rounded),
                label: const Text('Refuser ce candidat'),
                style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFB42318)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _scoreRing(double score, Color color) => SizedBox(
        width: 86,
        height: 86,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CircularProgressIndicator(
              value: (score / 100).clamp(0, 1),
              strokeWidth: 7,
              backgroundColor: const Color(0xFFE2E8F0),
              color: color,
              strokeCap: StrokeCap.round,
            ),
            Center(
              child: Text(
                '${_pourcentage(score)} %',
                style: TextStyle(
                    color: color, fontWeight: FontWeight.w800, fontSize: 15),
              ),
            ),
          ],
        ),
      );

  Widget _facteur(Map<String, dynamic> row) {
    final value = _valeur(row['egalite']);
    final color = _couleurScore(value);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(
                width: 145,
                child: Text(
                  '${row['champ'] ?? 'Critère'}',
                  style: const TextStyle(
                      color: Color(0xFF475569),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700),
                ),
              ),
              Expanded(
                child: Text('${row['demande'] ?? '—'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: _navy)),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Icon(Icons.compare_arrows_rounded,
                    size: 17, color: Color(0xFF94A3B8)),
              ),
              Expanded(
                child: Text('${row['fichier'] ?? '—'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: _navy)),
              ),
              const SizedBox(width: 9),
              SizedBox(
                width: 45,
                child: Text(
                  '${_pourcentage(value)} %',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                      color: color, fontSize: 11, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(left: 145, right: 54),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: LinearProgressIndicator(
                minHeight: 4,
                value: (value / 100).clamp(0, 1),
                backgroundColor: const Color(0xFFE2E8F0),
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tag(String label, bool positive) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: positive ? const Color(0xFFECFDF3) : const Color(0xFFFFF7ED),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: positive ? const Color(0xFF15803D) : const Color(0xFFB45309),
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      );

  Widget _aucuneArchive() => _erreur != null
      ? _etat(Icons.cloud_off_outlined, 'Archives indisponibles', _erreur!)
      : _etat(
          Icons.archive_outlined,
          'Aucune archive prête',
          'Importez et associez les colonnes de résultats pour ${_type.isEmpty ? 'ce type de document' : '« $_type »'} en $_annee dans l’onglet Résultats, puis revenez valider cette demande.',
        );

  Widget _etat(IconData icon, String titre, String message) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 35, color: const Color(0xFF94A3B8)),
              const SizedBox(height: 9),
              Text(titre,
                  style: const TextStyle(
                      color: _navy, fontWeight: FontWeight.w800)),
              const SizedBox(height: 5),
              Text(message,
                  textAlign: TextAlign.center,
                  style:
                      const TextStyle(color: Color(0xFF64748B), fontSize: 12)),
              if (_erreur != null) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _chargerArchives,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Réessayer'),
                ),
              ],
            ],
          ),
        ),
      );
}
