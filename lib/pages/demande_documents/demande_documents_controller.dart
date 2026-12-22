import 'dart:convert';

import 'package:educ_app_admin/utils/requette.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;

class DemandeDocumentsController extends GetxController with StateMixin<List> {
  Requette requete = Requette();

  final List<String> _mobileSchoolsCache = [];
  List<String>? _ecolesCache;

  Future<List<Map<String, dynamic>>> fetchDemandes(String province) async {
    final trimmed = province.trim();
    final path = trimmed.isEmpty
        ? "documentscolaire/all/demandeencour"
        : "documentscolaire/all/demandeencour?"
            "${Uri(queryParameters: {'province': trimmed}).query}";
    final Response response = await requete.getEs(path);

    if (!response.isOk) {
      throw Exception("GET $path : HTTP ${response.statusCode}");
    }

    dynamic body = response.body;
    if (body is String) {
      body = jsonDecode(body);
    }
    if (body is List) {
      return body
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
    return [];
  }

  Future<void> getAllDemande(String province) async {
    change([], status: RxStatus.loading());
    try {
      final list = await fetchDemandes(province);
      change(list,
          status: list.isEmpty ? RxStatus.empty() : RxStatus.success());
    } catch (_) {
      change([], status: RxStatus.empty());
    }
  }

  Future<List<String>> fetchTypesDocuments() async {
    final Response response = await requete.getEs("documentscolaire/types");
    if (!response.isOk) {
      throw Exception(
          "GET documentscolaire/types : HTTP ${response.statusCode}");
    }
    dynamic body = response.body;
    if (body is String) {
      body = jsonDecode(body);
    }
    if (body is List) {
      return body
          .map((item) => item.toString().trim())
          .where((item) => item.isNotEmpty)
          .toList();
    }
    return [];
  }

  Future<List<String>> fetchMobileSchools() async {
    if (_mobileSchoolsCache.isNotEmpty) {
      return List<String>.from(_mobileSchoolsCache);
    }

    final raw = await rootBundle.loadString('assets/ecoles.txt');
    final seen = <String>{};
    final schools = <String>[];
    for (final line in const LineSplitter().convert(raw)) {
      final parts = line.split(',');
      if (parts.length < 2) continue;
      final name = parts[1].trim();
      if (name.isNotEmpty && seen.add(name.toLowerCase())) {
        schools.add(name);
      }
    }
    _mobileSchoolsCache
      ..clear()
      ..addAll(schools);
    return List<String>.from(_mobileSchoolsCache);
  }

  Future<List<String>> fetchWebSchools() async {
    final response = await http.get(
      Uri.parse(
        'https://smartkelasi-7109ee9b9b9b.herokuapp.com/ecoleinfosservice',
      ),
      headers: const {'Accept': 'application/json'},
    ).timeout(const Duration(seconds: 25));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      return [];
    }

    final dynamic body = jsonDecode(utf8.decode(response.bodyBytes));
    if (body is! List) {
      return [];
    }

    final seen = <String>{};
    final schools = <String>[];
    for (final item in body) {
      if (item is! Map) continue;
      final name = (item['nomEcole'] ?? item['nom'] ?? '').toString().trim();
      if (name.isNotEmpty && seen.add(name.toLowerCase())) {
        schools.add(name);
      }
    }
    return schools;
  }

  Future<List<String>> fetchEcoles() async {
    if (_ecolesCache != null) {
      return List<String>.from(_ecolesCache!);
    }

    final combined = <String>{};
    try {
      for (final school in await fetchMobileSchools()) {
        combined.add(school);
      }
    } catch (_) {
      // La liste mobile est indisponible : on continue avec les autres sources.
    }
    try {
      for (final school in await fetchWebSchools()) {
        combined.add(school);
      }
    } catch (_) {
      // Le serveur web des ecoles est indisponible : on continue.
    }

    final schools = combined
        .where((school) => school.trim().isNotEmpty)
        .toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    _ecolesCache = schools;
    return List<String>.from(schools);
  }

  Future<Map<String, dynamic>?> fetchDossier(dynamic id) async {
    final Response response =
        await requete.getEs("documentscolaire/dossier/$id");
    if (!response.isOk) {
      return null;
    }
    dynamic body = response.body;
    if (body is String) {
      body = jsonDecode(body);
    }
    if (body is Map) {
      return Map<String, dynamic>.from(body);
    }
    return null;
  }

  Future<Map<String, dynamic>?> envoyerDecision({
    required dynamic id,
    required int status,
    required String raison,
    required String admin,
    required String matricule,
  }) async {
    final Response response =
        await requete.putEs("documentscolaire/decision/$id", {
      "status": status,
      "raison": raison,
      "admin": admin,
      "matricule": matricule,
    });
    if (!response.isOk) {
      return null;
    }
    dynamic body = response.body;
    if (body is String) {
      body = jsonDecode(body);
    }
    if (body is Map) {
      return Map<String, dynamic>.from(body);
    }
    return <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> fetchTarifsDocuments() async {
    const path = "documentscolaire/tarifs";
    final Response response = await requete.getEs(path);
    if (!response.isOk) {
      throw Exception(_httpError("GET", path, response));
    }
    dynamic body = response.body;
    if (body is String) {
      body = jsonDecode(body);
    }
    if (body is List) {
      return body
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
    return [];
  }

  Future<bool> enregistrerTarifsDocuments(
      List<Map<String, dynamic>> tarifs) async {
    const path = "documentscolaire/tarifs";
    final Response response = await requete.putEs(path, tarifs);
    if (!response.isOk) {
      throw Exception(_httpError("PUT", path, response));
    }
    return response.isOk;
  }

  String _httpError(String method, String path, Response response) {
    final status = response.statusCode ?? 0;
    final rawDetail = response.body?.toString().trim() ?? '';
    final detail = rawDetail.isEmpty
        ? ''
        : ' — ${rawDetail.length > 240 ? '${rawDetail.substring(0, 240)}…' : rawDetail}';
    return '$method $path : HTTP $status$detail';
  }

  Future<List<Map<String, dynamic>>> fetchHistoriqueGlobal() async {
    final Response response =
        await requete.getEs("documentscolaire/historique/all");
    if (!response.isOk) {
      throw Exception(
          "GET documentscolaire/historique/all : HTTP ${response.statusCode}");
    }
    dynamic body = response.body;
    if (body is String) {
      body = jsonDecode(body);
    }
    if (body is List) {
      return body
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> fetchImportsResultats({
    required String typeDocument,
    required String annee,
  }) async {
    final query = Uri(queryParameters: {
      'typeDocument': typeDocument,
      'annee': annee,
    }).query;
    final path = 'documentscolaire/resultats/imports?$query';
    final Response response = await requete.getEs(path);
    if (!response.isOk) throw Exception(_httpError('GET', path, response));
    dynamic body = response.body;
    if (body is String) body = jsonDecode(body);
    if (body is List) {
      return body
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> fetchCandidatsResultats({
    required dynamic documentId,
    required dynamic importId,
  }) async {
    final path = 'documentscolaire/resultats/demandes/$documentId/candidats'
        '?importId=$importId';
    final Response response = await requete.getEs(path);
    if (!response.isOk) throw Exception(_httpError('GET', path, response));
    dynamic body = response.body;
    if (body is String) body = jsonDecode(body);
    if (body is List) {
      return body
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
    return [];
  }

  Future<Map<String, dynamic>?> fetchValidationResultat(
      dynamic documentId) async {
    final path = 'documentscolaire/resultats/demandes/$documentId/validation';
    final Response response = await requete.getEs(path);
    if (response.statusCode == 204) return null;
    if (!response.isOk) throw Exception(_httpError('GET', path, response));
    dynamic body = response.body;
    if (body is String && body.trim().isNotEmpty) body = jsonDecode(body);
    return body is Map ? Map<String, dynamic>.from(body) : null;
  }

  Future<Map<String, dynamic>> enregistrerValidationResultat({
    required dynamic documentId,
    required dynamic importId,
    required dynamic ligneId,
    required String action,
    required String acteur,
    String raison = '',
  }) async {
    final path = 'documentscolaire/resultats/demandes/$documentId/validation';
    final Response response = await requete.postEs(path, {
      'importId': importId,
      'ligneId': ligneId,
      'action': action,
      'acteur': acteur,
      'raison': raison,
    });
    if (!response.isOk) throw Exception(_httpError('POST', path, response));
    dynamic body = response.body;
    if (body is String && body.trim().isNotEmpty) body = jsonDecode(body);
    return body is Map ? Map<String, dynamic>.from(body) : <String, dynamic>{};
  }

  // Compatibilite avec les anciens ecrans (DetailsDiplome).
  Future<bool> setUpdate(String raison, int status, int id) async {
    final result = await envoyerDecision(
      id: id,
      status: status,
      raison: raison,
      admin: "",
      matricule: "",
    );
    return result != null;
  }
}
