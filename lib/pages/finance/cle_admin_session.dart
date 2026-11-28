import 'frais_etat_service.dart';

/// Garde en MÉMOIRE SEULEMENT les clés d'administration saisies pendant la
/// session de l'application (une clé par environnement : la recette et la
/// production n'ont pas le même secret).
///
/// Rien n'est écrit sur disque, rien n'est journalisé, et [toString] n'expose
/// aucune clé. Le projet ne possède pas de stockage sécurisé : on n'en ajoute
/// pas.
class CleAdminSession {
  final Map<EnvironnementFinance, String> _cles = {};

  /// Session partagée par l'application (vidée à la déconnexion).
  static final CleAdminSession instance = CleAdminSession();

  String? cle(EnvironnementFinance env) => _cles[env];

  bool aUneCle(EnvironnementFinance env) => _cles.containsKey(env);

  void memoriser(EnvironnementFinance env, String cle) {
    _cles[env] = cle.trim();
  }

  void oublier(EnvironnementFinance env) => _cles.remove(env);

  void toutOublier() => _cles.clear();

  @override
  String toString() => 'CleAdminSession(${_cles.length} clé(s) en mémoire)';
}
