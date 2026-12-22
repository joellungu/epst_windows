import 'dart:async';

import 'package:educ_app_admin/pages/admin/admin_controller.dart';
import 'package:educ_app_admin/pages/controllers/plainte_controller.dart';
import 'package:educ_app_admin/pages/demande_diplome/demande_diplome_controller.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'main.dart';
import 'pages/annonces/annonce_controller.dart';
import 'pages/cours/cours_categorie_controller.dart';
import 'pages/cours/cours_controller.dart';
import 'pages/demande_documents/demande_documents_controller.dart';
import 'pages/ecoles/ecole_controller.dart';
import 'pages/login.dart';
import 'package:flutter/services.dart';
import 'pages/ministre/ministre_controller.dart';
import 'pages/mutuelle/mutuelle_controller.dart';
import 'pages/parametre/parametre_controller.dart';
import 'pages/secretariat/secretariat_controller.dart';

class Splash extends StatelessWidget {
  Splash() {
    //
    Get.put(CoursController());
    //
    Get.put(AdminController());
    //
    Get.put(MutuelleController());
    //
    Get.put(MinistreController());
    //
    Get.put(ParametreController());
    //
    Get.put(EcoleController());
    //
    Get.put(AnnonceController());
    //
    Get.put(SecretariatController());
    //
    Get.put(CoursCategorieController());
    //
    Get.put(DemandeDocumentsController());
    //
    Get.put(DemandeDiplomesController());
    //
    Get.put(PlainteController());
    //
    load();
    //
    Timer(Duration(seconds: 5), () {
      Get.off(Login());
    });
  }
  //
  Future<void> load() async {
    try {
      final a = await rootBundle.loadString("assets/antenne.txt");
      liste_antennes.clear();
      for (final ligne in a.split('\n')) {
        final parts = ligne.trim().split(';');
        if (parts.length >= 4) {
          liste_antennes.add({
            "antenne": parts[1],
            "code": parts[2],
            "province": parts[3],
          });
        }
      }
    } catch (e) {
      // Ne jamais bloquer le demarrage si l'asset est absent ou illisible.
      debugPrint("Chargement de assets/antenne.txt impossible : $e");
    }
  }

  //
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Container(
          height: 300,
          width: 300,
          alignment: Alignment.center,
          child: Image.asset(
            "assets/logo_min_edu_nc.png",
            fit: BoxFit.fill,
          ),
        ),
      ),
    );
  }
}
