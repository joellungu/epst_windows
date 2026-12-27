import 'package:educ_app_admin/utils/connexion.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'cle_admin_session.dart';
import 'frais_etat.dart';
import 'frais_etat_service.dart';

/// Serveur SmartKelasi de recette (données de formation).
const String urlServeurRecette =
    'https://smartkelasi-recette-c129066044ea.herokuapp.com/';

/// Adresse du serveur pour un environnement ; la production est celle déjà
/// utilisée par le reste de l'application (`Connexion.lien2`).
String urlServeur(EnvironnementFinance env) =>
    env.estProduction ? Connexion.lien2 : urlServeurRecette;

const String _rappelProduction =
    'Le frais est visible par toutes les écoles réelles dès qu\'elles ouvrent '
    'leur Finance, et son acceptation par une école est un engagement.';

/// Page « Frais de l'État » : liste, création, modification, désactivation et
/// réactivation des frais publiés par SmartKelasi, en recette ou en
/// production. Réservée à l'administrateur (voir `accueil.dart`) ; la vraie
/// protection est la clé d'administration vérifiée par le serveur.
class FraisEtatPage extends StatefulWidget {
  const FraisEtatPage({Key? key, this.session, this.fabriqueService})
      : super(key: key);

  /// Mémoire des clés ([CleAdminSession.instance] par défaut).
  final CleAdminSession? session;

  /// Fabrique du service d'appel (remplaçable dans les tests).
  final FraisEtatService Function(EnvironnementFinance env, String cle)?
      fabriqueService;

  @override
  State<FraisEtatPage> createState() => _FraisEtatPageState();
}

/// Résultat d'un envoi depuis le formulaire.
class _Soumission {
  const _Soumission._({this.frais, this.erreur, this.annule = false});
  const _Soumission.reussi(FraisEtat frais) : this._(frais: frais);
  const _Soumission.echec(String message) : this._(erreur: message);
  const _Soumission.annule() : this._(annule: true);

  final FraisEtat? frais;
  final String? erreur;
  final bool annule;
}

/// L'utilisateur a renoncé à saisir la clé d'administration.
class _CleNonFournie implements Exception {
  const _CleNonFournie();
}

class _FraisEtatPageState extends State<FraisEtatPage> {
  final TextEditingController _recherche = TextEditingController();

  EnvironnementFinance _env = EnvironnementFinance.recette;
  List<FraisEtat>? _frais;
  String? _erreur;
  bool _chargement = false;
  bool _cleManquante = false;
  bool _occupe = false;

  /// La fenêtre de saisie de la clé est ouverte (pas de barre de progression).
  bool _attenteCle = false;
  String _filtre = '';

  /// Incrémenté à chaque chargement / changement d'environnement : une réponse
  /// tardive d'un autre environnement n'est jamais affichée.
  int _generation = 0;

  CleAdminSession get _session => widget.session ?? CleAdminSession.instance;

  FraisEtatService _creerService(EnvironnementFinance env, String cle) {
    final fabrique = widget.fabriqueService;
    if (fabrique != null) return fabrique(env, cle);
    return FraisEtatService(baseUrl: urlServeur(env), cleAdmin: cle);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _charger();
    });
  }

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------
  // Accès au serveur
  // ---------------------------------------------------------------------

  /// Exécute [operation] avec la clé de [env] : la demande si elle manque, la
  /// redemande une fois si le serveur la refuse (l'opération refusée n'a alors
  /// pas été appliquée, la rejouer est sans risque).
  Future<T> _appeler<T>(
    EnvironnementFinance env,
    Future<T> Function(FraisEtatService service) operation,
  ) async {
    var cle = _session.cle(env);
    var refusee = false;
    for (var tentative = 0; tentative < 2; tentative++) {
      if (cle == null) {
        if (!mounted) throw const _CleNonFournie();
        cle = await _demanderCle(env, refusee: refusee);
        if (cle == null) throw const _CleNonFournie();
        _session.memoriser(env, cle);
      }
      final service = _creerService(env, cle);
      try {
        return await operation(service);
      } on FraisEtatException catch (e) {
        if (!e.cleAFournir) rethrow;
        _session.oublier(env);
        if (tentative == 1) rethrow;
        cle = null;
        refusee = e.type == FraisEtatErreurType.cleRefusee;
      } finally {
        service.close();
      }
    }
    throw const _CleNonFournie();
  }

  Future<void> _charger() async {
    final env = _env;
    final generation = ++_generation;
    setState(() {
      _chargement = true;
      _erreur = null;
      _cleManquante = false;
    });
    try {
      final liste = await _appeler(env, (s) => s.lister());
      if (!mounted || generation != _generation) return;
      setState(() {
        _frais = liste;
        _chargement = false;
      });
    } on _CleNonFournie {
      if (!mounted || generation != _generation) return;
      setState(() {
        _chargement = false;
        _cleManquante = true;
      });
    } on FraisEtatException catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _chargement = false;
        _erreur = e.message;
      });
    }
  }

  void _changerEnvironnement(EnvironnementFinance env) {
    if (env == _env || _occupe) return;
    setState(() {
      _env = env;
      _frais = null;
      _erreur = null;
      _cleManquante = false;
    });
    _charger();
  }

  void _oublierCle() {
    _session.oublier(_env);
    _generation++;
    setState(() {
      _frais = null;
      _erreur = null;
      _chargement = false;
      _cleManquante = true;
    });
  }

  Future<_Soumission> _executerEcriture(
    EnvironnementFinance env,
    Future<FraisEtat> Function(FraisEtatService service) operation,
  ) async {
    try {
      return _Soumission.reussi(await _appeler(env, operation));
    } on _CleNonFournie {
      return const _Soumission.annule();
    } on FraisEtatException catch (e) {
      return _Soumission.echec(e.message);
    }
  }

  // ---------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------

  Future<String?> _demanderCle(EnvironnementFinance env,
      {bool refusee = false}) async {
    setState(() => _attenteCle = true);
    final cle = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DialogueCle(env: env, refusee: refusee),
    );
    if (mounted) setState(() => _attenteCle = false);
    return cle;
  }

  Future<bool> _confirmerProduction({
    required String action,
    List<String> details = const [],
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _DialogueConfirmationProduction(action: action, details: details),
    );
    return ok == true;
  }

  Future<bool> _confirmerSimple(String titre, String message) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(titre),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Confirmer'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  void _message(String texte, {bool erreur = false}) {
    if (!mounted) return;
    final messager = ScaffoldMessenger.of(context);
    messager.clearSnackBars();
    messager.showSnackBar(SnackBar(
      content: Text(texte),
      backgroundColor: erreur ? Colors.red.shade700 : null,
      duration: Duration(seconds: erreur ? 8 : 4),
    ));
  }

  Future<void> _creer() async {
    if (_occupe) return;
    final env = _env;
    final cree = await showDialog<FraisEtat>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DialogueFrais(
        env: env,
        soumettre: (saisie) => _soumettreCreation(env, saisie),
      ),
    );
    if (cree == null || !mounted) return;
    _message('Frais « ${cree.libelle} » créé (${env.libelle}).');
    _charger();
  }

  Future<_Soumission> _soumettreCreation(
      EnvironnementFinance env, FraisEtatSaisie saisie) async {
    if (env.estProduction) {
      final ok = await _confirmerProduction(
        action: 'Créer le frais « ${saisie.libelle} » (${saisie.cle})',
        details: [
          'Taux : ${formaterTaux(saisie.mode.codeServeur, saisie.valeur, saisie.devise)}',
          saisie.actif ? 'Actif dès la création.' : 'Inactif à la création.',
        ],
      );
      if (!ok) return const _Soumission.annule();
    }
    return _executerEcriture(env, (s) => s.creer(saisie));
  }

  Future<void> _modifier(FraisEtat frais) async {
    if (_occupe) return;
    final env = _env;
    final modifie = await showDialog<FraisEtat>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DialogueFrais(
        env: env,
        existant: frais,
        soumettre: (saisie) => _soumettreModification(env, frais, saisie),
      ),
    );
    if (modifie == null || !mounted) return;
    _message('Frais « ${modifie.libelle} » modifié (${env.libelle}).');
    _charger();
  }

  Future<_Soumission> _soumettreModification(EnvironnementFinance env,
      FraisEtat frais, FraisEtatSaisie saisie) async {
    final changements = saisie.changementsPar(frais);
    if (changements.isEmpty) {
      return const _Soumission.echec('Aucune modification à enregistrer.');
    }
    if (env.estProduction) {
      final ok = await _confirmerProduction(
        action: 'Modifier le frais « ${frais.libelle} » (${frais.cle})',
        details: saisie.resumeChangements(frais),
      );
      if (!ok) return const _Soumission.annule();
    }
    return _executerEcriture(env, (s) => s.modifier(frais.cle, changements));
  }

  Future<void> _basculer(FraisEtat frais, {required bool activer}) async {
    if (_occupe) return;
    final env = _env;
    final verbe = activer ? 'Réactiver' : 'Désactiver';
    final bool confirme;
    if (env.estProduction) {
      confirme = await _confirmerProduction(
        action: '$verbe le frais « ${frais.libelle} » (${frais.cle})',
        details: ['Taux : ${frais.tauxLisible}'],
      );
    } else {
      confirme = await _confirmerSimple(
        '$verbe ce frais ?',
        activer
            ? '« ${frais.libelle} » (${frais.cle}) redeviendra actif.'
            : '« ${frais.libelle} » (${frais.cle}) sera désactivé. Le frais '
                'n\'est pas supprimé : il reste dans la liste et pourra être '
                'réactivé.',
      );
    }
    if (!confirme || !mounted) return;

    setState(() => _occupe = true);
    final resultat = await _executerEcriture(
      env,
      (s) => activer ? s.reactiver(frais.cle) : s.desactiver(frais.cle),
    );
    if (!mounted) return;
    setState(() => _occupe = false);
    if (resultat.frais != null) {
      _message(activer
          ? 'Frais « ${frais.libelle} » réactivé (${env.libelle}).'
          : 'Frais « ${frais.libelle} » désactivé (${env.libelle}).');
      _charger();
    } else if (resultat.erreur != null) {
      _message(resultat.erreur!, erreur: true);
    }
  }

  // ---------------------------------------------------------------------
  // Interface
  // ---------------------------------------------------------------------

  List<FraisEtat> _visibles() {
    final terme = _filtre.trim().toLowerCase();
    final liste = (_frais ?? const <FraisEtat>[]).where((f) {
      if (terme.isEmpty) return true;
      return f.libelle.toLowerCase().contains(terme) ||
          f.cle.toLowerCase().contains(terme);
    }).toList();
    liste.sort((a, b) {
      if (a.actif != b.actif) return a.actif ? -1 : 1;
      return a.libelle.toLowerCase().compareTo(b.libelle.toLowerCase());
    });
    return liste;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _entete(),
          const SizedBox(height: 12),
          _bandeauEnvironnement(),
          const SizedBox(height: 8),
          SizedBox(
            height: 4,
            child: ((_chargement || _occupe) && !_attenteCle)
                ? const LinearProgressIndicator()
                : null,
          ),
          const SizedBox(height: 4),
          Expanded(
            child: AbsorbPointer(absorbing: _occupe, child: _corps()),
          ),
        ],
      ),
    );
  }

  Widget _entete() {
    return Wrap(
      spacing: 16,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Text(
          'Frais de l\'État',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        _selecteurEnvironnement(),
        IconButton(
          tooltip: 'Actualiser la liste',
          onPressed: (_chargement || _occupe) ? null : _charger,
          icon: const Icon(Icons.refresh),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.blue.shade700,
            foregroundColor: Colors.white,
          ),
          onPressed: (_frais != null && !_occupe) ? _creer : null,
          icon: const Icon(Icons.add),
          label: const Text('Nouveau frais'),
        ),
        if (_session.aUneCle(_env))
          TextButton.icon(
            onPressed: _occupe ? null : _oublierCle,
            icon: const Icon(Icons.lock_outline),
            label: const Text('Oublier la clé'),
          ),
      ],
    );
  }

  Widget _selecteurEnvironnement() {
    Widget puce(EnvironnementFinance env) {
      final choisi = _env == env;
      final couleur = env.estProduction ? Colors.red : Colors.green;
      return ChoiceChip(
        key: ValueKey('environnement-${env.name}'),
        label: Text(env.libelle),
        selected: choisi,
        showCheckmark: false,
        selectedColor: couleur.shade600,
        labelStyle: TextStyle(
          fontWeight: FontWeight.bold,
          color: choisi ? Colors.white : null,
        ),
        onSelected: _occupe ? null : (_) => _changerEnvironnement(env),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('Environnement : '),
        const SizedBox(width: 6),
        puce(EnvironnementFinance.recette),
        const SizedBox(width: 8),
        puce(EnvironnementFinance.production),
      ],
    );
  }

  Widget _bandeauEnvironnement() {
    final prod = _env.estProduction;
    final couleur = prod ? Colors.red : Colors.green;
    return Container(
      key: ValueKey('bandeau-${_env.name}'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: couleur.shade50,
        border: Border.all(color: couleur.shade300),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(
            prod ? Icons.warning_amber_rounded : Icons.science_outlined,
            color: couleur.shade700,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              prod
                  ? 'PRODUCTION — données réelles des écoles. Toute écriture '
                      'est visible par les écoles réelles.'
                  : 'RECETTE — données de formation. Aucune école réelle '
                      'n\'est concernée.',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: couleur.shade800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _corps() {
    if (_cleManquante) {
      return _EtatCentre(
        icone: Icons.vpn_key_outlined,
        titre: 'Clé d\'administration requise',
        texte: 'Saisissez la clé d\'administration de l\'environnement '
            '« ${_env.libelle} » pour afficher les frais. Elle reste en '
            'mémoire pendant cette session seulement.',
        libelleAction: 'Saisir la clé',
        onAction: _charger,
      );
    }
    if (_erreur != null) {
      return _EtatCentre(
        icone: Icons.cloud_off_outlined,
        titre: 'Impossible de charger les frais',
        texte: _erreur!,
        libelleAction: 'Réessayer',
        onAction: _charger,
      );
    }
    final frais = _frais;
    if (frais == null) {
      // Pas de roue de chargement derrière la fenêtre de saisie de la clé.
      return _attenteCle
          ? const SizedBox.shrink()
          : const Center(child: CircularProgressIndicator());
    }
    if (frais.isEmpty) {
      return _EtatCentre(
        icone: Icons.receipt_long_outlined,
        titre: 'Aucun frais enregistré',
        texte: 'Aucun frais n\'existe encore sur le serveur '
            '« ${_env.libelle} ».',
        libelleAction: 'Créer un frais',
        onAction: _creer,
      );
    }
    final visibles = _visibles();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            SizedBox(
              width: 320,
              child: TextField(
                controller: _recherche,
                onChanged: (v) => setState(() => _filtre = v),
                decoration: const InputDecoration(
                  isDense: true,
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Rechercher un libellé ou une clé',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text('${visibles.length} frais sur ${frais.length}'),
          ],
        ),
        const SizedBox(height: 8),
        const _EnteteListe(),
        const Divider(height: 1),
        Expanded(
          child: visibles.isEmpty
              ? const Center(child: Text('Aucun frais ne correspond.'))
              : ListView.separated(
                  itemCount: visibles.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) => _LigneFrais(
                    frais: visibles[i],
                    onModifier: () => _modifier(visibles[i]),
                    onBasculer: () =>
                        _basculer(visibles[i], activer: !visibles[i].actif),
                  ),
                ),
        ),
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text(
            'Un frais n\'est jamais supprimé : la désactivation est '
            'réversible.',
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------
// Liste
// -----------------------------------------------------------------------

const double _largeurTaux = 130;
const double _largeurStatut = 90;
const double _largeurVersion = 70;
const double _largeurDate = 140;
const double _largeurActions = 96;

class _EnteteListe extends StatelessWidget {
  const _EnteteListe();

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontWeight: FontWeight.bold, fontSize: 12);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(
        children: const [
          Expanded(child: Text('Libellé / clé', style: style)),
          SizedBox(width: _largeurTaux, child: Text('Taux', style: style)),
          SizedBox(width: _largeurStatut, child: Text('État', style: style)),
          SizedBox(
              width: _largeurVersion, child: Text('Version', style: style)),
          SizedBox(
              width: _largeurDate, child: Text('Mis à jour', style: style)),
          SizedBox(width: _largeurActions),
        ],
      ),
    );
  }
}

class _LigneFrais extends StatelessWidget {
  const _LigneFrais({
    required this.frais,
    required this.onModifier,
    required this.onBasculer,
  });

  final FraisEtat frais;
  final VoidCallback onModifier;
  final VoidCallback onBasculer;

  @override
  Widget build(BuildContext context) {
    final grise = frais.actif ? null : Colors.black45;
    return Padding(
      key: ValueKey('frais-${frais.cle}'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  frais.libelle,
                  style: TextStyle(fontWeight: FontWeight.w600, color: grise),
                ),
                Text(
                  frais.cle,
                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                ),
              ],
            ),
          ),
          SizedBox(
            width: _largeurTaux,
            child: Text(
              frais.tauxLisible,
              style: TextStyle(fontWeight: FontWeight.bold, color: grise),
            ),
          ),
          SizedBox(
            width: _largeurStatut,
            child: Align(
              alignment: Alignment.centerLeft,
              child: _PuceEtat(actif: frais.actif),
            ),
          ),
          SizedBox(width: _largeurVersion, child: Text('v${frais.version}')),
          SizedBox(
            width: _largeurDate,
            child: Text(formaterDate(frais.updatedAt),
                style: const TextStyle(fontSize: 12)),
          ),
          SizedBox(
            width: _largeurActions,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Modifier',
                  onPressed: onModifier,
                  icon: const Icon(Icons.edit_outlined, size: 20),
                ),
                IconButton(
                  tooltip: frais.actif ? 'Désactiver' : 'Réactiver',
                  onPressed: onBasculer,
                  icon: Icon(
                    frais.actif
                        ? Icons.pause_circle_outline
                        : Icons.play_circle_outline,
                    size: 20,
                    color:
                        frais.actif ? Colors.orange.shade800 : Colors.green,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PuceEtat extends StatelessWidget {
  const _PuceEtat({required this.actif});

  final bool actif;

  @override
  Widget build(BuildContext context) {
    final couleur = actif ? Colors.green : Colors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: couleur.shade100,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        actif ? 'Actif' : 'Inactif',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: couleur.shade800,
        ),
      ),
    );
  }
}

class _EtatCentre extends StatelessWidget {
  const _EtatCentre({
    required this.icone,
    required this.titre,
    required this.texte,
    required this.libelleAction,
    required this.onAction,
  });

  final IconData icone;
  final String titre;
  final String texte;
  final String libelleAction;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icone, size: 48, color: Colors.black45),
            const SizedBox(height: 12),
            Text(titre,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(texte, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: onAction, child: Text(libelleAction)),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------
// Dialogues
// -----------------------------------------------------------------------

/// Saisie de la clé d'administration (champ masqué, jamais réaffichée).
class _DialogueCle extends StatefulWidget {
  const _DialogueCle({required this.env, required this.refusee});

  final EnvironnementFinance env;
  final bool refusee;

  @override
  State<_DialogueCle> createState() => _DialogueCleState();
}

class _DialogueCleState extends State<_DialogueCle> {
  final TextEditingController _controleur = TextEditingController();
  String? _erreur;

  @override
  void dispose() {
    _controleur.dispose();
    super.dispose();
  }

  void _valider() {
    final saisie = _controleur.text.trim();
    if (saisie.isEmpty) {
      setState(() => _erreur = 'Saisissez la clé d\'administration.');
      return;
    }
    if (!FraisEtatService.cleUtilisable(saisie)) {
      setState(() => _erreur = 'Cette clé contient des caractères non '
          'autorisés (espaces ou accents par exemple).');
      return;
    }
    Navigator.of(context).pop(saisie);
  }

  @override
  Widget build(BuildContext context) {
    final prod = widget.env.estProduction;
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.vpn_key_outlined,
              color: prod ? Colors.red.shade700 : Colors.green.shade700),
          const SizedBox(width: 8),
          Expanded(
            child: Text('Clé d\'administration — ${widget.env.libelle}'),
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.refusee) ...[
              Text(
                'La clé a été refusée par le serveur. Saisissez-la à '
                'nouveau.',
                style: TextStyle(
                    color: Colors.red.shade700, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
            ],
            const Text(
              'La clé reste en mémoire pendant cette session seulement : '
              'elle n\'est ni affichée, ni enregistrée.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _controleur,
              autofocus: true,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              enableIMEPersonalizedLearning: false,
              decoration: InputDecoration(
                labelText: 'Clé d\'administration',
                errorText: _erreur,
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) {
                if (_erreur != null) setState(() => _erreur = null);
              },
              onSubmitted: (_) => _valider(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(onPressed: _valider, child: const Text('Valider')),
      ],
    );
  }
}

/// Confirmation explicite d'une écriture en production.
class _DialogueConfirmationProduction extends StatefulWidget {
  const _DialogueConfirmationProduction({
    required this.action,
    required this.details,
  });

  final String action;
  final List<String> details;

  @override
  State<_DialogueConfirmationProduction> createState() =>
      _DialogueConfirmationProductionState();
}

class _DialogueConfirmationProductionState
    extends State<_DialogueConfirmationProduction> {
  bool _compris = false;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: Colors.red.shade700),
          const SizedBox(width: 8),
          const Expanded(child: Text('Écriture en PRODUCTION')),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.action,
                style: const TextStyle(fontWeight: FontWeight.bold)),
            for (final ligne in widget.details) Text(ligne),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                border: Border.all(color: Colors.red.shade300),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '$_rappelProduction\n\nCes données sont RÉELLES.',
                style: TextStyle(color: Colors.red.shade900),
              ),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              key: const ValueKey('confirmation-production'),
              value: _compris,
              onChanged: (v) => setState(() => _compris = v ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'J\'ai compris : j\'écris dans les données de production.',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
          onPressed: _compris ? () => Navigator.of(context).pop(true) : null,
          child: const Text('Confirmer en production'),
        ),
      ],
    );
  }
}

/// Formulaire de création (clé libre) ou de modification (clé en lecture
/// seule) d'un frais. Reste ouvert, avec la saisie intacte, tant que l'envoi
/// n'a pas réussi.
class _DialogueFrais extends StatefulWidget {
  const _DialogueFrais({
    required this.env,
    required this.soumettre,
    this.existant,
  });

  final EnvironnementFinance env;
  final FraisEtat? existant;
  final Future<_Soumission> Function(FraisEtatSaisie saisie) soumettre;

  @override
  State<_DialogueFrais> createState() => _DialogueFraisState();
}

class _DialogueFraisState extends State<_DialogueFrais> {
  final GlobalKey<FormState> _formulaire = GlobalKey<FormState>();
  final GlobalKey<FormFieldState<String>> _champValeur =
      GlobalKey<FormFieldState<String>>();
  late final TextEditingController _cle;
  late final TextEditingController _libelle;
  late final TextEditingController _valeur;
  late final TextEditingController _devise;
  late ModeFrais _mode;
  bool _actif = true;
  bool _envoi = false;
  String? _erreur;

  bool get _edition => widget.existant != null;

  @override
  void initState() {
    super.initState();
    final f = widget.existant;
    _cle = TextEditingController(text: f?.cle ?? '');
    _libelle = TextEditingController(text: f?.libelle ?? '');
    _valeur = TextEditingController(
        text: f == null ? '' : formaterNombre(f.valeur, groupes: false));
    _devise = TextEditingController(text: f?.devise ?? '');
    _mode = f == null
        ? ModeFrais.pourcentage
        : (modeFraisDepuisCode(f.mode) ?? ModeFrais.fixe);
    _actif = f?.actif ?? true;
  }

  @override
  void dispose() {
    _cle.dispose();
    _libelle.dispose();
    _valeur.dispose();
    _devise.dispose();
    super.dispose();
  }

  Future<void> _enregistrer() async {
    if (_envoi) return;
    if (!(_formulaire.currentState?.validate() ?? false)) return;
    final saisie = FraisEtatSaisie.depuisTexte(
      cle: _cle.text,
      libelle: _libelle.text,
      mode: _mode,
      valeur: _valeur.text,
      devise: _devise.text,
      actif: _actif,
    );
    if (saisie == null) return;
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    final resultat = await widget.soumettre(saisie);
    if (!mounted) return;
    if (resultat.frais != null) {
      Navigator.of(context).pop(resultat.frais);
      return;
    }
    setState(() {
      _envoi = false;
      _erreur = resultat.erreur;
    });
  }

  @override
  Widget build(BuildContext context) {
    final prod = widget.env.estProduction;
    final existant = widget.existant;
    return AlertDialog(
      title: Text(
        _edition ? 'Modifier le frais' : 'Nouveau frais',
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Form(
            key: _formulaire,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: prod ? Colors.red.shade50 : Colors.green.shade50,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    prod
                        ? 'PRODUCTION — données réelles'
                        : 'RECETTE — données de formation',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: prod ? Colors.red.shade800 : Colors.green.shade800,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('champ-cle'),
                  controller: _cle,
                  readOnly: _edition,
                  enabled: !_envoi,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: 'Clé',
                    helperText: _edition
                        ? 'La clé ne peut pas être modifiée.'
                        : 'Identifiant technique, ex. FRAIS-EXEMPLE_1',
                    suffixIcon: _edition ? const Icon(Icons.lock_outline) : null,
                    border: const OutlineInputBorder(),
                  ),
                  validator: _edition ? null : ValidationFraisEtat.cle,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('champ-libelle'),
                  controller: _libelle,
                  enabled: !_envoi,
                  decoration: const InputDecoration(
                    labelText: 'Libellé',
                    border: OutlineInputBorder(),
                  ),
                  validator: ValidationFraisEtat.libelle,
                ),
                const SizedBox(height: 12),
                const Text('Mode de calcul'),
                const SizedBox(height: 4),
                SegmentedButton<ModeFrais>(
                  segments: const [
                    ButtonSegment(
                      value: ModeFrais.pourcentage,
                      label: Text('Pourcentage (%)'),
                    ),
                    ButtonSegment(
                      value: ModeFrais.fixe,
                      label: Text('Montant fixe'),
                    ),
                  ],
                  selected: {_mode},
                  onSelectionChanged: _envoi
                      ? null
                      : (choix) {
                          setState(() => _mode = choix.first);
                          if (_valeur.text.isNotEmpty) {
                            _champValeur.currentState?.validate();
                          }
                        },
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: _champValeur,
                        controller: _valeur,
                        enabled: !_envoi,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9.,\s]')),
                        ],
                        decoration: InputDecoration(
                          labelText: 'Valeur',
                          helperText: _mode == ModeFrais.pourcentage
                              ? '0 à 100, 4 décimales au plus'
                              : 'Montant, 4 décimales au plus',
                          suffixText: _mode == ModeFrais.pourcentage
                              ? '%'
                              : _devise.text.trim().toUpperCase(),
                          border: const OutlineInputBorder(),
                        ),
                        validator: (v) =>
                            ValidationFraisEtat.valeur(v, _mode),
                      ),
                    ),
                    if (_mode == ModeFrais.fixe) ...[
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 150,
                        child: TextFormField(
                          key: const ValueKey('champ-devise'),
                          controller: _devise,
                          enabled: !_envoi,
                          autocorrect: false,
                          textCapitalization: TextCapitalization.characters,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Devise',
                            helperText: 'ex. CDF',
                            border: OutlineInputBorder(),
                          ),
                          validator: (v) =>
                              ValidationFraisEtat.devise(v, _mode),
                        ),
                      ),
                    ],
                  ],
                ),
                if (!_edition)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _actif,
                    onChanged: _envoi ? null : (v) => setState(() => _actif = v),
                    title: const Text('Actif dès la création'),
                  ),
                if (existant != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Version actuelle : v${existant.version} — dernière mise '
                      'à jour : ${formaterDate(existant.updatedAt)}',
                      style: const TextStyle(
                          fontSize: 12, color: Colors.black54),
                    ),
                  ),
                if (_erreur != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    key: const ValueKey('erreur-formulaire'),
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      border: Border.all(color: Colors.red.shade300),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      _erreur!,
                      style: TextStyle(color: Colors.red.shade900),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _envoi ? null : () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _envoi ? null : _enregistrer,
          child: _envoi
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(_edition ? 'Enregistrer' : 'Créer'),
        ),
      ],
    );
  }
}
