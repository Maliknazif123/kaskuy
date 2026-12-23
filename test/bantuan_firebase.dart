// Server Firestore palsu untuk tes: menyimpan dokumen di Map dan menjawab REST API.

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kasin/core/online/firebase_rest.dart';

class FirestorePalsu {
  final dokumen = <String, Map<String, Object?>>{};
  final permintaan = <http.Request>[];
  var _id = 0;
  String uid = 'u1';

  Map<String, Object?> _doc(String jalur) => {
    'name': 'projects/p/databases/(default)/documents/$jalur',
    'fields': keFields(dokumen[jalur]!),
  };

  late final klien = MockClient((req) async {
    permintaan.add(req);
    final host = req.url.host;
    if (host == 'identitytoolkit.googleapis.com') {
      return http.Response(jsonEncode({'idToken': 't-$uid', 'refreshToken': 'r-$uid', 'localId': uid}), 200);
    }
    if (host == 'securetoken.googleapis.com') {
      return http.Response(jsonEncode({'id_token': 't-$uid', 'refresh_token': 'r-$uid', 'user_id': uid}), 200);
    }
    final jalur = Uri.decodeComponent(req.url.path).split('/documents/').last;
    if (jalur.endsWith(':runQuery')) {
      final induk = jalur.replaceAll(':runQuery', '');
      final q = (jsonDecode(req.body) as Map)['structuredQuery'] as Map;
      final koleksi = ((q['from'] as List).first as Map)['collectionId'];
      final f = (q['where'] as Map)['fieldFilter'] as Map;
      final kolom = (f['field'] as Map)['fieldPath'];
      final nilai = bacaNilai((f['value'] as Map).cast<String, dynamic>());
      final hasil = [
        for (final e in dokumen.entries)
          if (e.key.startsWith('$induk/$koleksi/') && e.key.split('/').length == '$induk/$koleksi/x'.split('/').length && e.value[kolom] == nilai)
            {'document': _doc(e.key)},
      ];
      return http.Response(jsonEncode(hasil), 200);
    }
    switch (req.method) {
      case 'GET':
        if (dokumen.containsKey(jalur)) return http.Response(jsonEncode(_doc(jalur)), 200);
        final anak = [
          for (final k in dokumen.keys)
            if (k.startsWith('$jalur/') && k.split('/').length == jalur.split('/').length + 1) _doc(k),
        ].take(300).toList();
        if (anak.isNotEmpty || jalur.split('/').length.isOdd) return http.Response(jsonEncode({'documents': anak}), 200);
        return http.Response(jsonEncode({'error': {'message': 'NOT_FOUND'}}), 404);
      case 'PATCH':
        final fields = ((jsonDecode(req.body) as Map)['fields'] as Map).cast<String, dynamic>();
        final data = {for (final e in fields.entries) e.key: bacaNilai((e.value as Map).cast<String, dynamic>())};
        if (req.url.queryParametersAll.containsKey('updateMask.fieldPaths')) {
          dokumen[jalur] = {...?dokumen[jalur], ...data};
        } else {
          dokumen[jalur] = data;
        }
        return http.Response(jsonEncode(_doc(jalur)), 200);
      case 'POST':
        final fields = ((jsonDecode(req.body) as Map)['fields'] as Map).cast<String, dynamic>();
        final id = 'd${++_id}';
        dokumen['$jalur/$id'] = {for (final e in fields.entries) e.key: bacaNilai((e.value as Map).cast<String, dynamic>())};
        return http.Response(jsonEncode(_doc('$jalur/$id')), 200);
      case 'DELETE':
        dokumen.remove(jalur);
        return http.Response('{}', 200);
    }
    return http.Response('{}', 400);
  });
}
