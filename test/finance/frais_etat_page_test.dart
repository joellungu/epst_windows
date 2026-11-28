import 'dart:convert';

import 'package:epst_windows_app/pages/finance/cle_admin_session.dart';
import 'package:epst_windows_app/pages/finance/frais_etat_page.dart';
import 'package:epst_windows_app/pages/finance/frais_etat_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

// Clés factices : aucun secret réel dans les tests.
const String cleRecette = 'cle-recette-factice';
const String cleProduction = 'cle-production-factice';

/// Faux serveur SmartKelasi en mémoire : vérifie l'en-tête X-Admin-Key et
/// enregistre toutes les requêtes reçues.
class FauxServeur {
  FauxServeur({required this.cleAttendue, List<Map<String, dynamic>>? frais})
      : frais = frais ?? [];

  final String cleAttendue;
  final List<Map<String, dynamic>> frais;
  final List<http.Request> requetes = [];

  http.Response _json(Object? corps, [int statut = 200]) => http.Response.bytes(
        utf8.encode(jsonEncode(corps)),
        statut,
        headers: {'content-type': 'application/json;charset=UTF-8'},
      );

  Future<http.Response> traiter(http.Request req) async {
    requetes.add(req);
    if (req.headers['X-Admin-Key'] != cleAttendue) {
      return _json({'code': 'ADMIN_REQUIS', 'error': 'clé requise'}, 403);
    }
    final segments = req.url.pathSegments;
    final cle = segments.length > 1 ? segments[1] : null;
    Map<String, dynamic>? existant;
    for (final f in frais) {
      if (f['cle'] == cle) existant = f;
    }
    switch (req.method) {
      case 'GET':
        return _json(frais);
      case 'POST':
        final corps = jsonDecode(req.body) as Map<String, dynamic>;
        final nouveau = {
          'devise': null,
          'actif': true,
          ...corps,
          'version': 1,
          'updatedAt': '2026-11-28T10:00:00Z',
        };
        frais.add(nouveau);
        return _json(nouveau, 201);
      case 'PUT':
        if (existant == null) return _json({'code': 'FRAIS_ETAT_INTROUVABLE'}, 404);
        existant.addAll(jsonDecode(req.body) as Map<String, dynamic>);
        existant['version'] = (existant['version'] as int) + 1;
        return _json(existant);
      case 'DELETE':
        if (existant == null) return _json({'code': 'FRAIS_ETAT_INTROUVABLE'}, 404);
        existant['actif'] = false;
        existant['version'] = (existant['version'] as int) + 1;
        return _json(existant);
    }
    return _json({}, 405);
  }

  List<http.Request> ecritures() =>
      requetes.where((r) => r.method != 'GET').toList();
}

Map<String, dynamic> unFrais(String cle, String libelle,
        {String mode = 'POURCENTAGE',
        num valeur = 2.5,
        String? devise,
        bool actif = true}) =>
    {
      'cle': cle,
      'libelle': libelle,
      'mode': mode,
      'valeur': valeur,
      'devise': devise,
      'actif': actif,
      'version': 1,
      'updatedAt': '2026-11-28T10:00:00Z',
    };

void main() {
  late FauxServeur recette;
  late FauxServeur production;
  late CleAdminSession session;
  final urlsAppelees = <String>[];

  Widget page() {
    return MaterialApp(
      home: Scaffold(
        body: FraisEtatPage(
          session: session,
          fabriqueService: (env, cle) {
            final serveur = env.estProduction ? production : recette;
            return FraisEtatService(
              baseUrl: 'https://${env.name}.test/',
              cleAdmin: cle,
              client: MockClient((req) {
                urlsAppelees.add(req.url.toString());
                return serveur.traiter(req);
              }),
            );
          },
        ),
      ),
    );
  }

  void grandeFenetre(WidgetTester tester) {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  setUp(() {
    urlsAppelees.clear();
    session = CleAdminSession();
    recette = FauxServeur(cleAttendue: cleRecette, frais: [
      unFrais('TEST-TRANSACTIONS', 'Frais d\'essai transactions'),
      unFrais('TEST-FIXE', 'Montant d\'essai',
          mode: 'FIXE', valeur: 500, devise: 'CDF', actif: false),
    ]);
    production = FauxServeur(cleAttendue: cleProduction, frais: [
      unFrais('PROD-1', 'Frais réel de production', valeur: 1.5),
    ]);
  });

  testWidgets('sans clé : demande la clé (champ masqué), puis liste les frais',
      (tester) async {
    grandeFenetre(tester);
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();

    expect(find.text('Clé d\'administration — Recette'), findsOneWidget);
    final champ = tester.widget<TextField>(find.byType(TextField));
    expect(champ.obscureText, isTrue);
    expect(recette.requetes, isEmpty, reason: 'aucun appel sans clé');

    await tester.enterText(find.byType(TextField), cleRecette);
    await tester.tap(find.text('Valider'));
    await tester.pumpAndSettle();

    expect(find.text('Frais d\'essai transactions'), findsOneWidget);
    expect(find.text('TEST-TRANSACTIONS'), findsOneWidget);
    expect(find.text('2,5 %'), findsOneWidget);
    expect(find.text('500 CDF'), findsOneWidget);
    expect(find.text('Actif'), findsOneWidget);
    expect(find.text('Inactif'), findsOneWidget);
    // La clé n'est affichée nulle part.
    expect(find.textContaining(cleRecette), findsNothing);
    expect(session.cle(EnvironnementFinance.recette), cleRecette);
    expect(urlsAppelees.single, 'https://recette.test/fraisetat');
  });

  testWidgets('l\'environnement par défaut est la recette', (tester) async {
    grandeFenetre(tester);
    session.memoriser(EnvironnementFinance.recette, cleRecette);
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('bandeau-recette')), findsOneWidget);
    expect(find.textContaining('RECETTE'), findsWidgets);
    expect(production.requetes, isEmpty);
    expect(find.text('Frais réel de production'), findsNothing);
  });

  testWidgets('une clé refusée (403) est redemandée puis le chargement reprend',
      (tester) async {
    grandeFenetre(tester);
    session.memoriser(EnvironnementFinance.recette, 'mauvaise-cle');
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();

    expect(find.textContaining('refusée par le serveur'), findsOneWidget);
    expect(session.aUneCle(EnvironnementFinance.recette), isFalse,
        reason: 'la clé refusée est oubliée');

    await tester.enterText(find.byType(TextField), cleRecette);
    await tester.tap(find.text('Valider'));
    await tester.pumpAndSettle();

    expect(find.text('Frais d\'essai transactions'), findsOneWidget);
    expect(session.cle(EnvironnementFinance.recette), cleRecette);
  });

  testWidgets('annuler la saisie de la clé laisse une page claire',
      (tester) async {
    grandeFenetre(tester);
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();

    expect(find.text('Clé d\'administration requise'), findsOneWidget);
    expect(find.text('Saisir la clé'), findsOneWidget);
    expect(recette.requetes, isEmpty);
  });

  testWidgets('hors ligne : message clair et bouton Réessayer', (tester) async {
    grandeFenetre(tester);
    session.memoriser(EnvironnementFinance.recette, cleRecette);
    var coupe = true;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: FraisEtatPage(
          session: session,
          fabriqueService: (env, cle) => FraisEtatService(
            baseUrl: 'https://recette.test/',
            cleAdmin: cle,
            client: MockClient((req) {
              if (coupe) throw http.ClientException('hors ligne');
              return recette.traiter(req);
            }),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Impossible de charger les frais'), findsOneWidget);
    expect(find.textContaining('connexion Internet'), findsOneWidget);

    coupe = false;
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.text('Frais d\'essai transactions'), findsOneWidget);
  });

  testWidgets('création en recette : validation puis POST', (tester) async {
    grandeFenetre(tester);
    session.memoriser(EnvironnementFinance.recette, cleRecette);
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Nouveau frais'));
    await tester.pumpAndSettle();
    expect(find.text('Nouveau frais'), findsWidgets);

    // Soumission à vide : les erreurs de validation s'affichent, aucun POST.
    await tester.tap(find.text('Créer'));
    await tester.pumpAndSettle();
    expect(find.text('La clé est obligatoire.'), findsOneWidget);
    expect(find.text('Le libellé est obligatoire.'), findsOneWidget);
    expect(find.text('La valeur est obligatoire.'), findsOneWidget);
    expect(recette.ecritures(), isEmpty);

    await tester.enterText(
        find.byKey(const ValueKey('champ-cle')), 'TEST-NOUVEAU');
    await tester.enterText(
        find.byKey(const ValueKey('champ-libelle')), 'Frais d\'essai créé');
    await tester.enterText(find.widgetWithText(TextFormField, 'Valeur'), '120');
    await tester.pumpAndSettle();
    expect(find.text('Un pourcentage ne peut pas dépasser 100.'),
        findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Valeur'), '3,5');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Créer'));
    await tester.pumpAndSettle();

    final posts = recette.ecritures();
    expect(posts, hasLength(1));
    expect(posts.single.method, 'POST');
    expect(jsonDecode(posts.single.body), {
      'cle': 'TEST-NOUVEAU',
      'libelle': 'Frais d\'essai créé',
      'mode': 'POURCENTAGE',
      'valeur': 3.5,
      'actif': true,
    });
    expect(find.text('Frais d\'essai créé'), findsWidgets);
    expect(find.text('3,5 %'), findsOneWidget);
  });

  testWidgets('modification : clé en lecture seule, seul le champ changé part',
      (tester) async {
    grandeFenetre(tester);
    session.memoriser(EnvironnementFinance.recette, cleRecette);
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();

    await tester.tap(find.descendant(
      of: find.byKey(const ValueKey('frais-TEST-TRANSACTIONS')),
      matching: find.byTooltip('Modifier'),
    ));
    await tester.pumpAndSettle();

    final cle = tester.widget<TextField>(find.descendant(
        of: find.byKey(const ValueKey('champ-cle')),
        matching: find.byType(TextField)));
    expect(cle.readOnly, isTrue);

    // Rien n'a changé : pas d'appel.
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(find.text('Aucune modification à enregistrer.'), findsOneWidget);
    expect(recette.ecritures(), isEmpty);

    await tester.enterText(find.widgetWithText(TextFormField, 'Valeur'), '4');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();

    final puts = recette.ecritures();
    expect(puts, hasLength(1));
    expect(puts.single.method, 'PUT');
    expect(puts.single.url.path, '/fraisetat/TEST-TRANSACTIONS');
    expect(jsonDecode(puts.single.body), {'valeur': 4.0});
    expect(find.text('4 %'), findsOneWidget);
  });

  testWidgets('désactiver puis réactiver demandent une confirmation',
      (tester) async {
    grandeFenetre(tester);
    session.memoriser(EnvironnementFinance.recette, cleRecette);
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();

    final ligneActive = find.byKey(const ValueKey('frais-TEST-TRANSACTIONS'));
    await tester.tap(find.descendant(
        of: ligneActive, matching: find.byTooltip('Désactiver')));
    await tester.pumpAndSettle();
    expect(find.text('Désactiver ce frais ?'), findsOneWidget);

    // Annuler : aucune écriture.
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(recette.ecritures(), isEmpty);

    await tester.tap(find.descendant(
        of: ligneActive, matching: find.byTooltip('Désactiver')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmer'));
    await tester.pumpAndSettle();
    expect(recette.ecritures().single.method, 'DELETE');
    expect(recette.frais.first['actif'], isFalse);

    // Réactivation du frais inactif.
    final ligneInactive = find.byKey(const ValueKey('frais-TEST-FIXE'));
    await tester.tap(find.descendant(
        of: ligneInactive, matching: find.byTooltip('Réactiver')));
    await tester.pumpAndSettle();
    expect(find.text('Réactiver ce frais ?'), findsOneWidget);
    await tester.tap(find.text('Confirmer'));
    await tester.pumpAndSettle();
    final derniere = recette.ecritures().last;
    expect(derniere.method, 'PUT');
    expect(derniere.url.path, '/fraisetat/TEST-FIXE');
    expect(jsonDecode(derniere.body), {'actif': true});
  });

  testWidgets('production : clé propre à l\'environnement, bandeau rouge',
      (tester) async {
    grandeFenetre(tester);
    session.memoriser(EnvironnementFinance.recette, cleRecette);
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('environnement-production')));
    await tester.pumpAndSettle();

    // La clé de recette n'est pas réutilisée pour la production.
    expect(find.text('Clé d\'administration — Production'), findsOneWidget);
    expect(production.requetes, isEmpty);
    // Les frais de recette ne restent pas affichés sous l'étiquette Production.
    expect(find.text('Frais d\'essai transactions'), findsNothing);

    await tester.enterText(find.byType(TextField), cleProduction);
    await tester.tap(find.text('Valider'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('bandeau-production')), findsOneWidget);
    expect(find.textContaining('PRODUCTION —'), findsOneWidget);
    expect(find.text('Frais réel de production'), findsOneWidget);
    expect(find.text('1,5 %'), findsOneWidget);
  });

  testWidgets(
      'production : toute écriture exige une confirmation explicite '
      'avec le rappel', (tester) async {
    grandeFenetre(tester);
    session.memoriser(EnvironnementFinance.recette, cleRecette);
    session.memoriser(EnvironnementFinance.production, cleProduction);
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('environnement-production')));
    await tester.pumpAndSettle();
    expect(find.text('Frais réel de production'), findsOneWidget);

    await tester.tap(find.byTooltip('Désactiver'));
    await tester.pumpAndSettle();

    expect(find.text('Écriture en PRODUCTION'), findsOneWidget);
    expect(find.textContaining('visible par toutes les écoles réelles'),
        findsOneWidget);
    expect(find.textContaining('est un engagement'), findsOneWidget);

    // Tant que la case n'est pas cochée, le bouton est inactif.
    final bouton = find.widgetWithText(FilledButton, 'Confirmer en production');
    expect(tester.widget<FilledButton>(bouton).onPressed, isNull);

    // Annuler : rien n'est écrit.
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(production.ecritures(), isEmpty);

    // Confirmer explicitement : l'écriture part.
    await tester.tap(find.byTooltip('Désactiver'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirmation-production')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(bouton).onPressed, isNotNull);
    await tester.tap(bouton);
    await tester.pumpAndSettle();

    expect(production.ecritures().single.method, 'DELETE');
    expect(production.frais.single['actif'], isFalse);
    // Jamais d'écriture sur la recette depuis la production.
    expect(recette.ecritures(), isEmpty);
  });

  testWidgets('création en production : confirmation avant le POST',
      (tester) async {
    grandeFenetre(tester);
    session.memoriser(EnvironnementFinance.recette, cleRecette);
    session.memoriser(EnvironnementFinance.production, cleProduction);
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('environnement-production')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Nouveau frais'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('champ-cle')), 'ESSAI');
    await tester.enterText(
        find.byKey(const ValueKey('champ-libelle')), 'Libellé');
    await tester.enterText(find.widgetWithText(TextFormField, 'Valeur'), '1');
    await tester.tap(find.text('Créer'));
    // Le bouton affiche une roue pendant la confirmation : pas de pumpAndSettle.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Écriture en PRODUCTION'), findsOneWidget);
    expect(production.ecritures(), isEmpty);

    // Annuler la confirmation laisse le formulaire ouvert, sans écriture.
    await tester.tap(find.text('Annuler').last);
    await tester.pumpAndSettle();
    expect(find.text('Nouveau frais'), findsWidgets);
    expect(production.ecritures(), isEmpty);
  });


  testWidgets('une erreur du serveur (409) reste affichée dans le formulaire',
      (tester) async {
    grandeFenetre(tester);
    session.memoriser(EnvironnementFinance.recette, cleRecette);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: FraisEtatPage(
          session: session,
          fabriqueService: (env, cle) => FraisEtatService(
            baseUrl: 'https://recette.test/',
            cleAdmin: cle,
            client: MockClient((req) async {
              if (req.method == 'POST') {
                return http.Response.bytes(
                  utf8.encode(jsonEncode(
                      {'code': 'FRAIS_ETAT_EXISTANT', 'error': 'existe'})),
                  409,
                  headers: {'content-type': 'application/json;charset=UTF-8'},
                );
              }
              return recette.traiter(req);
            }),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Nouveau frais'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('champ-cle')), 'TEST-TRANSACTIONS');
    await tester.enterText(
        find.byKey(const ValueKey('champ-libelle')), 'Libellé conservé');
    await tester.enterText(find.widgetWithText(TextFormField, 'Valeur'), '1');
    await tester.tap(find.text('Créer'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('erreur-formulaire')), findsOneWidget);
    expect(find.textContaining('existe déjà'), findsOneWidget);
    // Le formulaire reste ouvert avec la saisie intacte.
    expect(find.text('Libellé conservé'), findsOneWidget);
  });
}
