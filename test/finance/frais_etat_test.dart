import 'package:epst_windows_app/pages/finance/frais_etat.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FraisEtat.fromJson', () {
    test('lit un frais en pourcentage', () {
      final f = FraisEtat.fromJson({
        'cle': 'TEST-1',
        'libelle': 'Frais d\'essai',
        'mode': 'POURCENTAGE',
        'valeur': 2.5,
        'devise': null,
        'actif': true,
        'version': 3,
        'updatedAt': '2026-11-28T10:15:30Z',
      });
      expect(f.cle, 'TEST-1');
      expect(f.estPourcentage, isTrue);
      expect(f.valeur, 2.5);
      expect(f.devise, isNull);
      expect(f.actif, isTrue);
      expect(f.version, 3);
      expect(f.updatedAt, DateTime.utc(2026, 11, 28, 10, 15, 30));
      expect(f.tauxLisible, '2,5 %');
    });

    test('lit un frais fixe, valeur et version sous forme de texte', () {
      final f = FraisEtat.fromJson({
        'cle': 'TEST-2',
        'libelle': 'Montant',
        'mode': 'fixe',
        'valeur': '500.0000',
        'devise': ' CDF ',
        'actif': 'false',
        'version': '1',
        'updatedAt': 1796000000000,
      });
      expect(f.mode, 'FIXE');
      expect(f.estPourcentage, isFalse);
      expect(f.valeur, 500);
      expect(f.devise, 'CDF');
      expect(f.actif, isFalse);
      expect(f.version, 1);
      expect(f.updatedAt, isNotNull);
      expect(f.tauxLisible, '500 CDF');
    });

    test('tolère une date absente ou illisible', () {
      final base = {
        'cle': 'A',
        'libelle': 'A',
        'mode': 'FIXE',
        'valeur': 1,
        'devise': 'USD',
        'actif': true,
        'version': 1,
      };
      expect(FraisEtat.fromJson(base).updatedAt, isNull);
      expect(FraisEtat.fromJson({...base, 'updatedAt': 'pas une date'}).updatedAt,
          isNull);
    });

    test('refuse un frais sans clé ou sans valeur numérique', () {
      expect(
        () => FraisEtat.fromJson({'libelle': 'x', 'mode': 'FIXE', 'valeur': 1}),
        throwsFormatException,
      );
      expect(
        () => FraisEtat.fromJson(
            {'cle': 'A', 'libelle': 'x', 'mode': 'FIXE', 'valeur': 'abc'}),
        throwsFormatException,
      );
    });
  });

  group('formatage', () {
    test('formaterNombre : virgule française, sans zéros inutiles', () {
      expect(formaterNombre(2.5), '2,5');
      expect(formaterNombre(500), '500');
      expect(formaterNombre(0), '0');
      expect(formaterNombre(0.0001), '0,0001');
      expect(formaterNombre(12.3400), '12,34');
      expect(formaterNombre(100), '100');
    });

    test('formaterNombre : milliers séparés par une espace insécable', () {
      expect(formaterNombre(1500), '1 500');
      expect(formaterNombre(1234567.5), '1 234 567,5');
      expect(formaterNombre(1500, groupes: false), '1500');
    });

    test('formaterTaux', () {
      expect(formaterTaux('POURCENTAGE', 2.5, null), '2,5 %');
      expect(formaterTaux('POURCENTAGE', 2.5, 'CDF'), '2,5 %');
      expect(formaterTaux('FIXE', 500, 'CDF'), '500 CDF');
      expect(formaterTaux('FIXE', 500, null), '500');
    });

    test('formaterDate', () {
      expect(formaterDate(null), '—');
      final d = DateTime(2026, 3, 5, 9, 7);
      expect(formaterDate(d), '05/03/2026 09:07');
    });
  });

  group('ValidationFraisEtat.cle', () {
    test('accepte les clés conformes', () {
      for (final cle in ['A', 'TEST-TRANSACTIONS', 'frais_1.v2', 'a' * 100]) {
        expect(ValidationFraisEtat.cle(cle), isNull, reason: cle);
      }
    });

    test('ignore les espaces autour', () {
      expect(ValidationFraisEtat.cle('  ABC  '), isNull);
    });

    test('refuse vide, trop longue, espace, accent ou signe interdit', () {
      expect(ValidationFraisEtat.cle(null), isNotNull);
      expect(ValidationFraisEtat.cle(''), 'La clé est obligatoire.');
      expect(ValidationFraisEtat.cle('   '), isNotNull);
      expect(ValidationFraisEtat.cle('a' * 101), contains('trop longue'));
      for (final cle in ['A B', 'frais é', 'a/b', 'a@b', 'a;b', 'a+b']) {
        expect(ValidationFraisEtat.cle(cle), isNotNull, reason: cle);
      }
    });
  });

  group('ValidationFraisEtat.libelle', () {
    test('obligatoire, 255 caractères au maximum', () {
      expect(ValidationFraisEtat.libelle(null), isNotNull);
      expect(ValidationFraisEtat.libelle('   '), isNotNull);
      expect(ValidationFraisEtat.libelle('Frais'), isNull);
      expect(ValidationFraisEtat.libelle('a' * 255), isNull);
      expect(ValidationFraisEtat.libelle('a' * 256), contains('trop long'));
    });
  });

  group('ValidationFraisEtat.valeur', () {
    const pct = ModeFrais.pourcentage;
    const fixe = ModeFrais.fixe;

    test('accepte point ou virgule, jusqu\'à 4 décimales', () {
      for (final v in ['0', '2', '2,5', '2.5', '0,0001', '99,9999', '100']) {
        expect(ValidationFraisEtat.valeur(v, pct), isNull, reason: v);
      }
      expect(ValidationFraisEtat.valeur('1 500,25', fixe), isNull);
    });

    test('refuse vide, négatif, non numérique', () {
      expect(ValidationFraisEtat.valeur('', pct), 'La valeur est obligatoire.');
      expect(ValidationFraisEtat.valeur(null, fixe), isNotNull);
      for (final v in ['-1', 'abc', '2,', ',5', '1,2,3', '1e3', '+5', '2%']) {
        expect(ValidationFraisEtat.valeur(v, fixe), isNotNull, reason: v);
      }
    });

    test('refuse plus de 4 décimales', () {
      expect(ValidationFraisEtat.valeur('1,23456', fixe),
          contains('4 décimales'));
      expect(ValidationFraisEtat.valeur('0,00001', pct), isNotNull);
    });

    test('un pourcentage ne dépasse pas 100, un montant fixe si', () {
      expect(ValidationFraisEtat.valeur('100,0001', pct),
          'Un pourcentage ne peut pas dépasser 100.');
      expect(ValidationFraisEtat.valeur('101', pct), isNotNull);
      expect(ValidationFraisEtat.valeur('101', fixe), isNull);
      expect(ValidationFraisEtat.valeur('250000', fixe), isNull);
    });

    test('refuse un nombre trop grand pour être transmis exactement', () {
      expect(ValidationFraisEtat.valeur('99999999999', fixe), isNull);
      expect(ValidationFraisEtat.valeur('100000000000', fixe),
          contains('trop grande'));
    });

    test('parserValeur', () {
      expect(ValidationFraisEtat.parserValeur('2,5'), 2.5);
      expect(ValidationFraisEtat.parserValeur(' 1 500 '), 1500);
      expect(ValidationFraisEtat.parserValeur('-1'), isNull);
      expect(ValidationFraisEtat.parserValeur(''), isNull);
    });
  });

  group('ValidationFraisEtat.devise', () {
    test('obligatoire pour FIXE, 10 caractères au maximum', () {
      expect(ValidationFraisEtat.devise('', ModeFrais.fixe), isNotNull);
      expect(ValidationFraisEtat.devise(null, ModeFrais.fixe), isNotNull);
      expect(ValidationFraisEtat.devise('CDF', ModeFrais.fixe), isNull);
      expect(ValidationFraisEtat.devise('a' * 10, ModeFrais.fixe), isNull);
      expect(ValidationFraisEtat.devise('a' * 11, ModeFrais.fixe),
          contains('trop longue'));
    });

    test('ignorée pour POURCENTAGE', () {
      expect(ValidationFraisEtat.devise('', ModeFrais.pourcentage), isNull);
      expect(ValidationFraisEtat.devise('a' * 50, ModeFrais.pourcentage),
          isNull);
    });
  });

  group('FraisEtatSaisie', () {
    test('depuisTexte construit une saisie normalisée', () {
      final s = FraisEtatSaisie.depuisTexte(
        cle: ' TEST-1 ',
        libelle: ' Essai ',
        mode: ModeFrais.fixe,
        valeur: '1 500,5',
        devise: ' cdf ',
      )!;
      expect(s.cle, 'TEST-1');
      expect(s.libelle, 'Essai');
      expect(s.valeur, 1500.5);
      expect(s.devise, 'CDF');
      expect(s.versJsonCreation(), {
        'cle': 'TEST-1',
        'libelle': 'Essai',
        'mode': 'FIXE',
        'valeur': 1500.5,
        'devise': 'CDF',
        'actif': true,
      });
    });

    test('depuisTexte : pourcentage sans devise', () {
      final s = FraisEtatSaisie.depuisTexte(
        cle: 'P',
        libelle: 'Pct',
        mode: ModeFrais.pourcentage,
        valeur: '2,5',
        devise: 'CDF',
        actif: false,
      )!;
      expect(s.devise, isNull);
      expect(s.versJsonCreation(), {
        'cle': 'P',
        'libelle': 'Pct',
        'mode': 'POURCENTAGE',
        'valeur': 2.5,
        'actif': false,
      });
    });

    test('depuisTexte renvoie null si un champ est invalide', () {
      expect(
        FraisEtatSaisie.depuisTexte(
            cle: 'a b', libelle: 'x', mode: ModeFrais.pourcentage, valeur: '1'),
        isNull,
      );
      expect(
        FraisEtatSaisie.depuisTexte(
            cle: 'A', libelle: '', mode: ModeFrais.pourcentage, valeur: '1'),
        isNull,
      );
      expect(
        FraisEtatSaisie.depuisTexte(
            cle: 'A', libelle: 'x', mode: ModeFrais.pourcentage, valeur: '101'),
        isNull,
      );
      expect(
        FraisEtatSaisie.depuisTexte(
            cle: 'A', libelle: 'x', mode: ModeFrais.fixe, valeur: '5'),
        isNull,
      );
    });

    const original = FraisEtat(
      cle: 'TEST-1',
      libelle: 'Essai',
      mode: 'FIXE',
      valeur: 500,
      devise: 'CDF',
      actif: true,
      version: 2,
    );

    FraisEtatSaisie saisie({
      String libelle = 'Essai',
      ModeFrais mode = ModeFrais.fixe,
      String valeur = '500',
      String devise = 'CDF',
    }) =>
        FraisEtatSaisie.depuisTexte(
          cle: 'TEST-1',
          libelle: libelle,
          mode: mode,
          valeur: valeur,
          devise: devise,
        )!;

    test('changementsPar : rien ne change', () {
      expect(saisie().changementsPar(original), isEmpty);
      expect(saisie().resumeChangements(original), isEmpty);
    });

    test('changementsPar : seuls les champs modifiés sont envoyés', () {
      expect(saisie(libelle: 'Nouveau').changementsPar(original),
          {'libelle': 'Nouveau'});
      expect(saisie(valeur: '750').changementsPar(original), {'valeur': 750.0});
      expect(saisie(devise: 'USD').changementsPar(original), {'devise': 'USD'});
    });

    test('changementsPar : changer de mode renvoie mode et valeur', () {
      final c = saisie(mode: ModeFrais.pourcentage, valeur: '3')
          .changementsPar(original);
      expect(c, {'mode': 'POURCENTAGE', 'valeur': 3.0});
      expect(c.containsKey('devise'), isFalse);
      expect(c.containsKey('actif'), isFalse);
    });

    test('resumeChangements décrit libellé et taux', () {
      final lignes =
          saisie(libelle: 'Autre', valeur: '750').resumeChangements(original);
      expect(lignes, [
        'Libellé : « Essai » → « Autre »',
        'Taux : 500 CDF → 750 CDF',
      ]);
    });
  });
}
