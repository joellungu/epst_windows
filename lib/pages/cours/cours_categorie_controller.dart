import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:educ_app_admin/utils/connexion.dart';
import 'package:educ_app_admin/utils/requette.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;

class CoursCategorieController extends GetxController with StateMixin<List> {
  RxList listeDeClasse = [].obs;
  Requette requette = Requette();

  getAllClasse(String idClasse, String typeFormation) async {
    //categorie = categorie.toLowerCase();
    //Response rep = await requette.getE("coure/all");
    change([], status: RxStatus.loading());
    //
    print("idClasse: $idClasse, typeFormation: $typeFormation");
    http.Response rep = await http.get(
      Uri.parse(
        "${Connexion.lien}cours/allcours?idClasse=$idClasse&typeFormation=$typeFormation",
      ),
      headers: {
        "Accept": "*/*",
        "Content-Type": "application/json; charset=utf-8"
      },
    );

    if (rep.statusCode == 200 || rep.statusCode == 201) {
      listeDeClasse.value = jsonDecode(rep.body);
      //print(listeDeClasse);
      print("rep: ${rep.body}");
      print("rep: ${rep.statusCode}");
      change(listeDeClasse, status: RxStatus.success());
    } else {
      print("rep: ${rep.body}");
      print("rep: ${rep.statusCode}");
      change([], status: RxStatus.empty());
    }
  }

  Future<String> addCours(Map c) async {
    //Response rep = await requette.postE("coure/ajouter", jsonEncode(classe));
    print("Envois...");
    http.Response rep = await http.post(
        Uri.parse(
          "${Connexion.lien}cours",
        ),
        body: jsonEncode(c),
        headers: {
          "Accept": "application/json",
          "Content-Type": "application/json"
        });
    //charset=utf-8
    if (rep.statusCode == 200 || rep.statusCode == 201) {
      //listeDeClasse.value = jsonDecode(rep.body);
      //change(listeDeClasse, status: RxStatus.success());
      //Get.back();
      return rep.body;
      //Get.snackbar("Ajouter", "Nouvelle classe ajouté");
    } else {
      //change(listeDeClasse, status: RxStatus.empty());
      //Get.back();
      print("Problème Code: ${rep.statusCode}");
      print("Problème Code: ${rep.statusCode}");
      Get.snackbar("Problème", "Code: ${rep.statusCode}");
      print("body: ${rep.body}");
      return "0";
    }
  }

//
  Future<void> deleteCours(
    Map cours, {
    required String idClasse,
    required String typeFormation,
  }) async {
    final idCours = cours['id'];
    if (idCours == null) {
      Get.snackbar(
        "Échec",
        "Impossible de supprimer ce cours : son identifiant est manquant.",
        backgroundColor: Colors.red,
      );
      return;
    }

    http.Response rep;
    try {
      final uri = Uri.parse("${Connexion.lien}cours").replace(
        queryParameters: {"id": idCours.toString()},
      );
      rep = await http.delete(
        uri,
        headers: {
          "Accept": "*/*",
          "Content-Type": "application/json; charset=utf-8"
        },
      );
    } catch (e) {
      Get.snackbar(
        "Échec de la suppression",
        "La requête n'a pas abouti : $e",
        backgroundColor: Colors.red,
      );
      return;
    }

    final deleted = rep.statusCode == 200 ||
        rep.statusCode == 201 ||
        rep.statusCode == 204;
    if (deleted) {
      Get.snackbar(
        "Succès",
        "Le cours a été supprimé",
        backgroundColor: Colors.green,
      );
    } else {
      final details = rep.body.trim();
      Get.snackbar(
        "Échec de la suppression",
        details.isEmpty
            ? "Le serveur a refusé la suppression (code ${rep.statusCode})."
            : details,
        backgroundColor: Colors.red,
      );
    }

    try {
      // Utilise le contexte de l'écran : la réponse du cours ne contient pas
      // nécessairement les champs utilisés ici pour filtrer la bibliothèque.
      await getAllClasse(idClasse, typeFormation);
    } catch (e) {
      Get.snackbar(
        "Actualisation impossible",
        deleted
            ? "Le cours est supprimé, mais la bibliothèque n'a pas pu être actualisée."
            : "La bibliothèque n'a pas pu être actualisée après le refus du serveur.",
        backgroundColor: Colors.red,
      );
    }
  }
}
