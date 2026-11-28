import 'dart:async';
import 'dart:convert';

import 'package:epst_windows_app/pages/finance/cle_admin_session.dart';
import 'package:epst_windows_app/pages/finance/frais_etat.dart';
import 'package:epst_windows_app/pages/finance/frais_etat_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

// Clé factice, uniquement pour ces tests (ce n'est pas un secret réel).
const String cleTest = 'cle-factice-pour-les-tests';
const String base = 'https://serveur-factice.test/';

http.Response json(Object? corps, [int statut = 200]) => http.Response.bytes(
      utf8.encode(jsonEncode(corps)),
      statut,
      headers: {'content-type': 'application/json;charset=UTF-8'},
    );

Map<String, dynamic> unFrais({
  String cle = 'TEST-1',
  String libelle = 'Frais d\'essai',
  String mode = 'POURCENTAGE',
  Object valeur = 2.5,
  String? devise,
  bool actif = true,
  int version = 1,
}) =>
    {
      'cle': cle,
      'libelle': libelle,
      'mode': mode,
      'valeur': valeur,
      'devise': devise,
      'actif': actif,
      'version': version,
      'updatedAt': '2026-11-28T10:15:30Z',
    };

FraisEtatService service(MockClient client,
        {String url = base, String cle = cleTest, Duration? delai}) =>
    FraisEtatService(
      baseUrl: url,
      cleAdmin: cle,
      client: client,
      delai: delai ?? const Duration(seconds: 5),
    );

Future<FraisEtatException> erreurDe(Future<Object?> Function() appel) async {
  try {
    await appel();
  } on FraisEtatException catch (e) {
    return e;
  }
  fail('Une FraisEtatException était attendue');
}

void main() {
  group('lister', () {
    test('GET /fraisetat avec X-Admin-Key, y compris les frais inactifs',
        () async {
      late http.Request vue;
      final client = MockClient((req) async {
        vue = req;
        return json([
          unFrais(),
          unFrais(
              cle: 'TEST-2',
              mode: 'FIXE',
              valeur: 500,
              devise: 'CDF',
              actif: false,
              version: 4),
        ]);
      });
      final frais = await service(client).lister();

      expect(vue.method, 'GET');
      expect(vue.url.toString(), '${base}fraisetat');
      expect(vue.headers['X-Admin-Key'], cleTest);
      expect(vue.headers['Accept'], 'application/json');
      expect(frais, hasLength(2));
      expect(frais[0].tauxLisible, '2,5 %');
      expect(frais[1].actif, isFalse);
      expect(frais[1].tauxLisible, '500 CDF');
      expect(frais[1].version, 4);
    });

    test('accepte une adresse sans « / » final et ignore les espaces de la clé',
        () async {
      late http.Request vue;
      final client = MockClient((req) async {
        vue = req;
        return json([]);
      });
      final s = service(client,
          url: 'https://serveur-factice.test', cle: '  $cleTest\n');
      expect(await s.lister(), isEmpty);
      expect(vue.url.toString(), 'https://serveur-factice.test/fraisetat');
      expect(vue.headers['X-Admin-Key'], cleTest);
    });

    test('décode les accents du serveur (UTF-8)', () async {
      final client = MockClient(
          (_) async => json([unFrais(libelle: 'Frais d\'État — été')]));
      final frais = await service(client).lister();
      expect(frais.single.libelle, 'Frais d\'État — été');
    });

    test('réponse qui n\'est pas une liste → erreur serveur', () async {
      final client = MockClient((_) async => json({'a': 1}));
      final e = await erreurDe(() => service(client).lister());
      expect(e.type, FraisEtatErreurType.serveur);
    });

    test('liste contenant un frais illisible → erreur serveur', () async {
      final client = MockClient((_) async => json([
            {'libelle': 'sans clé'}
          ]));
      final e = await erreurDe(() => service(client).lister());
      expect(e.type, FraisEtatErreurType.serveur);
    });

    test('corps non JSON → erreur serveur', () async {
      final client = MockClient((_) async => http.Response('<html>', 200));
      final e = await erreurDe(() => service(client).lister());
      expect(e.type, FraisEtatErreurType.serveur);
    });
  });

  group('creer', () {
    test('POST /fraisetat avec le corps attendu → 201', () async {
      late http.Request vue;
      final client = MockClient((req) async {
        vue = req;
        return json(unFrais(), 201);
      });
      final saisie = FraisEtatSaisie.depuisTexte(
        cle: 'TEST-1',
        libelle: 'Frais d\'essai',
        mode: ModeFrais.pourcentage,
        valeur: '2,5',
      )!;
      final cree = await service(client).creer(saisie);

      expect(vue.method, 'POST');
      expect(vue.url.toString(), '${base}fraisetat');
      expect(vue.headers['X-Admin-Key'], cleTest);
      expect(vue.headers['Content-Type'], contains('application/json'));
      expect(jsonDecode(vue.body), {
        'cle': 'TEST-1',
        'libelle': 'Frais d\'essai',
        'mode': 'POURCENTAGE',
        'valeur': 2.5,
        'actif': true,
      });
      expect(cree.cle, 'TEST-1');
    });

    test('un montant fixe envoie la devise', () async {
      late http.Request vue;
      final client = MockClient((req) async {
        vue = req;
        return json(unFrais(mode: 'FIXE', valeur: 500, devise: 'CDF'), 201);
      });
      final saisie = FraisEtatSaisie.depuisTexte(
        cle: 'TEST-2',
        libelle: 'Montant',
        mode: ModeFrais.fixe,
        valeur: '500',
        devise: 'CDF',
        actif: false,
      )!;
      await service(client).creer(saisie);
      final corps = jsonDecode(vue.body) as Map;
      expect(corps['devise'], 'CDF');
      expect(corps['mode'], 'FIXE');
      expect(corps['actif'], false);
    });

    test('409 → clé déjà existante', () async {
      final client = MockClient((_) async =>
          json({'code': 'FRAIS_ETAT_EXISTANT', 'error': 'existe'}, 409));
      final saisie = FraisEtatSaisie.depuisTexte(
        cle: 'TEST-1',
        libelle: 'x',
        mode: ModeFrais.pourcentage,
        valeur: '1',
      )!;
      final e = await erreurDe(() => service(client).creer(saisie));
      expect(e.type, FraisEtatErreurType.existant);
      expect(e.statusCode, 409);
      expect(e.cleAFournir, isFalse);
    });
  });

  group('modifier / désactiver / réactiver', () {
    test('PUT /fraisetat/{cle} n\'envoie que les champs donnés', () async {
      late http.Request vue;
      final client = MockClient((req) async {
        vue = req;
        return json(unFrais(valeur: 3, version: 2));
      });
      final modifie = await service(client).modifier('TEST-1', {'valeur': 3.0});

      expect(vue.method, 'PUT');
      expect(vue.url.toString(), '${base}fraisetat/TEST-1');
      expect(vue.headers['X-Admin-Key'], cleTest);
      expect(jsonDecode(vue.body), {'valeur': 3.0});
      expect(modifie.version, 2);
    });

    test('la clé est encodée dans l\'adresse', () async {
      late http.Request vue;
      final client = MockClient((req) async {
        vue = req;
        return json(unFrais());
      });
      await service(client).modifier('a b/c', {'libelle': 'x'});
      expect(vue.url.toString(), '${base}fraisetat/a%20b%2Fc');
    });

    test('DELETE /fraisetat/{cle} désactive et renvoie le frais', () async {
      late http.Request vue;
      final client = MockClient((req) async {
        vue = req;
        return json(unFrais(actif: false, version: 3));
      });
      final desactive = await service(client).desactiver('TEST-1');

      expect(vue.method, 'DELETE');
      expect(vue.url.toString(), '${base}fraisetat/TEST-1');
      expect(vue.headers['X-Admin-Key'], cleTest);
      expect(vue.body, isEmpty);
      expect(desactive.actif, isFalse);
    });

    test('réactiver = PUT {actif: true}', () async {
      late http.Request vue;
      final client = MockClient((req) async {
        vue = req;
        return json(unFrais(actif: true, version: 4));
      });
      final active = await service(client).reactiver('TEST-1');

      expect(vue.method, 'PUT');
      expect(jsonDecode(vue.body), {'actif': true});
      expect(active.actif, isTrue);
    });

    test('404 → frais introuvable', () async {
      final client = MockClient((_) async =>
          json({'code': 'FRAIS_ETAT_INTROUVABLE', 'error': 'introuvable'}, 404));
      final e = await erreurDe(() => service(client).desactiver('NOPE'));
      expect(e.type, FraisEtatErreurType.introuvable);
    });
  });

  group('erreurs du serveur', () {
    test('403 ADMIN_REQUIS → clé refusée, à redemander', () async {
      final client = MockClient((_) async =>
          json({'code': 'ADMIN_REQUIS', 'error': 'clé requise'}, 403));
      final e = await erreurDe(() => service(client).lister());
      expect(e.type, FraisEtatErreurType.cleRefusee);
      expect(e.cleAFournir, isTrue);
      expect(e.statusCode, 403);
      expect(e.code, 'ADMIN_REQUIS');
    });

    test('401 SESSION_REQUISE (lecture sans jeton valide) → clé refusée',
        () async {
      final client = MockClient((_) async => json(
          {'code': 'SESSION_REQUISE', 'error': 'Session académique requise'},
          401));
      final e = await erreurDe(() => service(client).lister());
      expect(e.type, FraisEtatErreurType.cleRefusee);
      expect(e.cleAFournir, isTrue);
    });

    test('403 sans corps exploitable → clé refusée', () async {
      final client = MockClient((_) async => http.Response('', 403));
      final e = await erreurDe(() => service(client).desactiver('TEST-1'));
      expect(e.type, FraisEtatErreurType.cleRefusee);
    });

    test('403 ADMIN_DESACTIVE → serveur sans secret, pas de nouvelle saisie',
        () async {
      final client = MockClient((_) async =>
          json({'code': 'ADMIN_DESACTIVE', 'error': 'désactivé'}, 403));
      final e = await erreurDe(() => service(client).lister());
      expect(e.type, FraisEtatErreurType.adminDesactive);
      expect(e.cleAFournir, isFalse);
      expect(e.message, contains('désactivée'));
    });

    test('400 FRAIS_ETAT_INVALIDE → message du serveur affiché tel quel',
        () async {
      const message = 'Un pourcentage ne peut pas dépasser 100 (reçu : 150).';
      final client = MockClient((_) async =>
          json({'code': 'FRAIS_ETAT_INVALIDE', 'error': message}, 400));
      final e =
          await erreurDe(() => service(client).modifier('TEST-1', {'valeur': 150}));
      expect(e.type, FraisEtatErreurType.invalide);
      expect(e.message, message);
    });

    test('400 sans message → texte par défaut en français', () async {
      final client = MockClient((_) async => http.Response('', 400));
      final e = await erreurDe(() => service(client).lister());
      expect(e.type, FraisEtatErreurType.invalide);
      expect(e.message, isNotEmpty);
    });

    test('429 et 5xx → erreur serveur avec message lisible', () async {
      for (final statut in [429, 500, 503]) {
        final client = MockClient((_) async => http.Response('', statut));
        final e = await erreurDe(() => service(client).lister());
        expect(e.type, FraisEtatErreurType.serveur, reason: '$statut');
        expect(e.cleAFournir, isFalse);
        if (statut >= 500) expect(e.message, contains('$statut'));
      }
    });
  });

  group('hors ligne et sécurité de la clé', () {
    test('erreur réseau → message clair, sans le texte de l\'exception',
        () async {
      final client = MockClient((_) async => throw http.ClientException(
          'SocketException: Failed host lookup (X-Admin-Key: $cleTest)'));
      final e = await erreurDe(() => service(client).lister());
      expect(e.type, FraisEtatErreurType.reseau);
      expect(e.message, contains('connexion Internet'));
      expect(e.message, isNot(contains(cleTest)));
      expect(e.toString(), isNot(contains(cleTest)));
    });

    test('écriture interrompue → prévient que la demande a pu être reçue',
        () async {
      final client = MockClient((_) async => throw Exception('coupure'));
      final e = await erreurDe(() => service(client).desactiver('TEST-1'));
      expect(e.type, FraisEtatErreurType.reseau);
      expect(e.message, contains('actualisez la liste'));
    });

    test('délai dépassé → erreur réseau', () async {
      final jamais = Completer<http.Response>();
      final client = MockClient((_) => jamais.future);
      final e = await erreurDe(() => service(client,
              delai: const Duration(milliseconds: 20))
          .lister());
      expect(e.type, FraisEtatErreurType.reseau);
      expect(e.message, contains('trop de temps'));
    });

    test('clé vide : aucune requête n\'est envoyée', () async {
      var appels = 0;
      final client = MockClient((_) async {
        appels++;
        return json([]);
      });
      final e = await erreurDe(() => service(client, cle: '   ').lister());
      expect(e.type, FraisEtatErreurType.cleAbsente);
      expect(e.cleAFournir, isTrue);
      expect(appels, 0);
    });

    test('clé avec saut de ligne ou accent : aucune requête n\'est envoyée',
        () async {
      var appels = 0;
      final client = MockClient((_) async {
        appels++;
        return json([]);
      });
      for (final cle in ['abc\ndef', 'clé-accentuée', 'a\u0000b']) {
        final e = await erreurDe(() => service(client, cle: cle).lister());
        expect(e.type, FraisEtatErreurType.cleAbsente, reason: cle);
        expect(e.message, isNot(contains(cle)));
      }
      expect(appels, 0);
    });

    test('cleUtilisable', () {
      expect(FraisEtatService.cleUtilisable('abc-DEF_123.=+/'), isTrue);
      expect(FraisEtatService.cleUtilisable('  abc  '), isTrue);
      expect(FraisEtatService.cleUtilisable(''), isFalse);
      expect(FraisEtatService.cleUtilisable(null), isFalse);
      expect(FraisEtatService.cleUtilisable('a\nb'), isFalse);
      expect(FraisEtatService.cleUtilisable('é'), isFalse);
    });

    test('aucune erreur ne contient la clé', () async {
      final reponses = <int, http.Response>{
        400: json({'code': 'FRAIS_ETAT_INVALIDE', 'error': 'invalide'}, 400),
        401: json({'code': 'SESSION_REQUISE', 'error': 'session'}, 401),
        403: json({'code': 'ADMIN_REQUIS', 'error': 'clé'}, 403),
        404: json({'code': 'FRAIS_ETAT_INTROUVABLE', 'error': 'x'}, 404),
        409: json({'code': 'FRAIS_ETAT_EXISTANT', 'error': 'x'}, 409),
        500: http.Response('boom', 500),
      };
      for (final entree in reponses.entries) {
        final client = MockClient((_) async => entree.value);
        final e = await erreurDe(() => service(client).lister());
        expect('${e.message} ${e.toString()}', isNot(contains(cleTest)),
            reason: '${entree.key}');
      }
    });
  });

  group('CleAdminSession', () {
    test('garde une clé par environnement, en mémoire seulement', () {
      final session = CleAdminSession();
      expect(session.aUneCle(EnvironnementFinance.recette), isFalse);

      session.memoriser(EnvironnementFinance.recette, '  cle-recette \n');
      session.memoriser(EnvironnementFinance.production, 'cle-prod');

      expect(session.cle(EnvironnementFinance.recette), 'cle-recette');
      expect(session.cle(EnvironnementFinance.production), 'cle-prod');

      session.oublier(EnvironnementFinance.recette);
      expect(session.aUneCle(EnvironnementFinance.recette), isFalse);
      expect(session.aUneCle(EnvironnementFinance.production), isTrue);

      session.toutOublier();
      expect(session.aUneCle(EnvironnementFinance.production), isFalse);
    });

    test('toString n\'expose aucune clé', () {
      final session = CleAdminSession()
        ..memoriser(EnvironnementFinance.production, 'secret-tres-secret');
      expect(session.toString(), isNot(contains('secret-tres-secret')));
    });
  });

  test('EnvironnementFinance', () {
    expect(EnvironnementFinance.recette.libelle, 'Recette');
    expect(EnvironnementFinance.production.libelle, 'Production');
    expect(EnvironnementFinance.recette.estProduction, isFalse);
    expect(EnvironnementFinance.production.estProduction, isTrue);
  });
}
