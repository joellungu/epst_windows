import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'frais_etat.dart';

/// Serveur SmartKelasi visé : la recette (données de formation) ou la
/// production (données réelles des écoles).
enum EnvironnementFinance { recette, production }

extension EnvironnementFinanceX on EnvironnementFinance {
  String get libelle =>
      this == EnvironnementFinance.production ? 'Production' : 'Recette';

  bool get estProduction => this == EnvironnementFinance.production;
}

/// Nature d'une erreur, pour que l'interface réagisse correctement.
enum FraisEtatErreurType {
  /// Aucune clé d'administration fournie (ou clé inutilisable).
  cleAbsente,

  /// Clé refusée par le serveur (401/403 `ADMIN_REQUIS`) : à redemander.
  cleRefusee,

  /// Le serveur n'a pas de secret d'administration (403 `ADMIN_DESACTIVE`).
  adminDesactive,

  /// 400 `FRAIS_ETAT_INVALIDE` : le message du serveur est à afficher tel quel.
  invalide,

  /// 404 `FRAIS_ETAT_INTROUVABLE`.
  introuvable,

  /// 409 `FRAIS_ETAT_EXISTANT`.
  existant,

  /// Hors ligne, délai dépassé, connexion interrompue.
  reseau,

  /// Erreur serveur ou réponse inattendue.
  serveur,
}

/// Erreur d'appel au serveur. Le [message] est destiné à l'utilisateur, en
/// français, et ne contient JAMAIS la clé d'administration.
class FraisEtatException implements Exception {
  const FraisEtatException(
    this.type,
    this.message, {
    this.statusCode,
    this.code,
  });

  final FraisEtatErreurType type;
  final String message;
  final int? statusCode;

  /// Code applicatif du serveur (`ADMIN_REQUIS`, `FRAIS_ETAT_INVALIDE`...).
  final String? code;

  /// Vrai si la clé d'administration doit être (re)saisie.
  bool get cleAFournir =>
      type == FraisEtatErreurType.cleAbsente ||
      type == FraisEtatErreurType.cleRefusee;

  @override
  String toString() => 'FraisEtatException(${type.name}: $message)';
}

/// Appels à `/fraisetat` d'un serveur SmartKelasi, authentifiés par l'en-tête
/// `X-Admin-Key`.
///
/// La clé est gardée dans ce seul objet (jamais journalisée ni renvoyée dans
/// un message d'erreur). Créer un service par couple (environnement, clé).
class FraisEtatService {
  FraisEtatService({
    required String baseUrl,
    required String cleAdmin,
    http.Client? client,
    this.delai = const Duration(seconds: 20),
  })  : _base = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/',
        _cle = cleAdmin.trim(),
        _client = client ?? http.Client(),
        _clientPossede = client == null;

  static const String _chemin = 'fraisetat';

  final String _base;
  final String _cle;
  final http.Client _client;
  final bool _clientPossede;

  /// Délai maximal d'attente d'une réponse.
  final Duration delai;

  /// Une clé est utilisable en en-tête HTTP si elle ne contient que des
  /// caractères ASCII imprimables (ni saut de ligne, ni accent).
  static bool cleUtilisable(String? cle) {
    final c = (cle ?? '').trim();
    return c.isNotEmpty && RegExp(r'^[\x20-\x7E]+$').hasMatch(c);
  }

  /// Libère le client HTTP s'il a été créé par ce service.
  void close() {
    if (_clientPossede) _client.close();
  }

  /// `GET /fraisetat` : tous les frais, y compris les inactifs.
  Future<List<FraisEtat>> lister() async {
    final reponse = await _envoyer('GET', _chemin);
    final corps = _decoder(reponse);
    if (corps is! List) throw _reponseInattendue(reponse.statusCode);
    try {
      return corps
          .map((e) => FraisEtat.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      throw _reponseInattendue(reponse.statusCode);
    }
  }

  /// `POST /fraisetat` : crée un frais (409 si la clé existe déjà).
  Future<FraisEtat> creer(FraisEtatSaisie saisie) async {
    final reponse = await _envoyer(
      'POST',
      _chemin,
      corps: saisie.versJsonCreation(),
      ecriture: true,
    );
    return _frais(reponse);
  }

  /// `PUT /fraisetat/{cle}` : seuls les [champs] envoyés changent.
  Future<FraisEtat> modifier(String cle, Map<String, dynamic> champs) async {
    final reponse = await _envoyer(
      'PUT',
      '$_chemin/${Uri.encodeComponent(cle)}',
      corps: champs,
      ecriture: true,
    );
    return _frais(reponse);
  }

  /// `DELETE /fraisetat/{cle}` : DÉSACTIVE le frais (jamais de suppression).
  Future<FraisEtat> desactiver(String cle) async {
    final reponse = await _envoyer(
      'DELETE',
      '$_chemin/${Uri.encodeComponent(cle)}',
      ecriture: true,
    );
    return _frais(reponse);
  }

  /// Réactive un frais désactivé (`PUT` avec `actif: true`).
  Future<FraisEtat> reactiver(String cle) => modifier(cle, {'actif': true});

  Future<http.Response> _envoyer(
    String methode,
    String chemin, {
    Map<String, dynamic>? corps,
    bool ecriture = false,
  }) async {
    if (_cle.isEmpty) {
      throw const FraisEtatException(
        FraisEtatErreurType.cleAbsente,
        'La clé d\'administration est requise.',
      );
    }
    if (!cleUtilisable(_cle)) {
      throw const FraisEtatException(
        FraisEtatErreurType.cleAbsente,
        'La clé d\'administration contient des caractères non autorisés '
        '(seuls les caractères ASCII imprimables sont acceptés).',
      );
    }
    final uri = Uri.parse('$_base$chemin');
    final entetes = <String, String>{
      'Accept': 'application/json',
      'X-Admin-Key': _cle,
      if (corps != null) 'Content-Type': 'application/json; charset=utf-8',
    };
    try {
      final envoi = () {
        switch (methode) {
          case 'POST':
            return _client.post(uri, headers: entetes, body: jsonEncode(corps));
          case 'PUT':
            return _client.put(uri, headers: entetes, body: jsonEncode(corps));
          case 'DELETE':
            return _client.delete(uri, headers: entetes);
          default:
            return _client.get(uri, headers: entetes);
        }
      }();
      return await envoi.timeout(delai);
    } on TimeoutException {
      throw FraisEtatException(
        FraisEtatErreurType.reseau,
        'Le serveur met trop de temps à répondre.${_suiteEcriture(ecriture)}',
      );
    } catch (_) {
      // Message volontairement fixe : on n'affiche jamais le texte de
      // l'exception d'origine (il pourrait contenir l'URL ou un en-tête).
      throw FraisEtatException(
        FraisEtatErreurType.reseau,
        'Impossible de joindre le serveur. Vérifiez votre connexion Internet '
        'puis réessayez.${_suiteEcriture(ecriture)}',
      );
    }
  }

  static String _suiteEcriture(bool ecriture) => ecriture
      ? ' La demande a peut-être été reçue : actualisez la liste avant de '
          'recommencer.'
      : '';

  dynamic _decoder(http.Response reponse) {
    if (reponse.statusCode < 200 || reponse.statusCode >= 300) {
      throw _erreurDepuisReponse(reponse);
    }
    if (reponse.bodyBytes.isEmpty) return null;
    try {
      return jsonDecode(utf8.decode(reponse.bodyBytes, allowMalformed: true));
    } on FormatException {
      throw _reponseInattendue(reponse.statusCode);
    }
  }

  FraisEtat _frais(http.Response reponse) {
    final corps = _decoder(reponse);
    if (corps is! Map) throw _reponseInattendue(reponse.statusCode);
    try {
      return FraisEtat.fromJson(Map<String, dynamic>.from(corps));
    } on FormatException {
      throw _reponseInattendue(reponse.statusCode);
    }
  }

  static FraisEtatException _reponseInattendue(int statusCode) =>
      FraisEtatException(
        FraisEtatErreurType.serveur,
        'Réponse inattendue du serveur (HTTP $statusCode).',
        statusCode: statusCode,
      );

  static FraisEtatException _erreurDepuisReponse(http.Response reponse) {
    final statut = reponse.statusCode;
    String? code;
    String? message;
    try {
      final corps =
          jsonDecode(utf8.decode(reponse.bodyBytes, allowMalformed: true));
      if (corps is Map) {
        code = corps['code']?.toString();
        message = (corps['error'] ?? corps['message'])?.toString().trim();
      }
    } catch (_) {
      // Corps absent ou non JSON : on s'appuie sur le statut HTTP.
    }
    if (message != null && message.isEmpty) message = null;

    FraisEtatException erreur(FraisEtatErreurType type, String texte) =>
        FraisEtatException(type, texte, statusCode: statut, code: code);

    if (statut == 403 && code == 'ADMIN_DESACTIVE') {
      return erreur(
        FraisEtatErreurType.adminDesactive,
        'L\'administration des frais est désactivée sur ce serveur (aucun '
        'secret d\'administration n\'y est configuré). Contactez le '
        'responsable du serveur.',
      );
    }
    if (statut == 401 || statut == 403) {
      return erreur(
        FraisEtatErreurType.cleRefusee,
        'Clé d\'administration refusée par le serveur.',
      );
    }
    if (statut == 400) {
      return erreur(
        FraisEtatErreurType.invalide,
        message ?? 'Les informations du frais sont invalides.',
      );
    }
    if (statut == 404) {
      return erreur(
        FraisEtatErreurType.introuvable,
        'Ce frais est introuvable sur le serveur. Actualisez la liste.',
      );
    }
    if (statut == 409) {
      return erreur(
        FraisEtatErreurType.existant,
        'Un frais avec cette clé existe déjà. Choisissez une autre clé.',
      );
    }
    if (statut == 429) {
      return erreur(
        FraisEtatErreurType.serveur,
        'Le serveur est saturé. Réessayez dans un instant.',
      );
    }
    if (statut >= 500) {
      return erreur(
        FraisEtatErreurType.serveur,
        'Le serveur a rencontré une erreur (HTTP $statut). Réessayez dans un '
        'instant.',
      );
    }
    return erreur(
      FraisEtatErreurType.serveur,
      'Réponse inattendue du serveur (HTTP $statut).',
    );
  }
}
