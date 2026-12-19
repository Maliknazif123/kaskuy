// Klien kecil untuk Firebase lewat REST API (tanpa plugin native).
//
// - Masuk anonim: setiap HP punya satu akun anonim. Token penyegar disimpan
//   di tabel pengaturan supaya akunnya tetap sama setelah aplikasi ditutup.
// - Firestore: baca, tulis, hapus, daftar, dan kueri sederhana.
//
// Paket Firebase yang dipakai: Spark (gratis). Tidak ada Cloud Functions atau
// Storage karena keduanya butuh paket berbayar.

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart' show parseHttpDate;

import '../../features/pengaturan/data/pengaturan_repository.dart';
import 'firebase_konfigurasi.dart';

class GagalOnline implements Exception {
  GagalOnline(this.pesan, {this.kode});
  final String pesan;

  /// Kode HTTP, misalnya 404 kalau dokumen tidak ada.
  final int? kode;
  @override
  String toString() => pesan;
}

/// Satu dokumen Firestore: id dan isinya dalam bentuk Map Dart biasa.
class Dokumen {
  const Dokumen(this.id, this.data);
  final String id;
  final Map<String, Object?> data;
}

class FirebaseRest {
  FirebaseRest(this._pengaturan, this._http);
  final PengaturanRepository _pengaturan;
  final http.Client _http;

  static const kunciUid = 'online_uid';
  static const kunciRefresh = 'online_refresh';
  static const _akar = 'https://firestore.googleapis.com/v1/projects/$firebaseProjectId/databases/(default)/documents';

  String? _token;
  DateTime? _tokenSampai;
  Duration? _selisihJam;

  /// Perkiraan jam server (UTC), dari header Date jawaban server terakhir.
  /// Dipakai kocok live supaya roda di semua HP mulai berputar bersamaan.
  DateTime jamServer() => DateTime.now().toUtc().add(_selisihJam ?? Duration.zero);

  void _catatJam(http.Response r) {
    final teks = r.headers['date'];
    if (teks == null) return;
    try {
      final sampel = parseHttpDate(teks).difference(DateTime.now().toUtc());
      final lama = _selisihJam;
      // Header Date dibulatkan ke bawah per detik, jadi sampel terbesar paling dekat ke jam asli.
      _selisihJam = lama == null || (sampel - lama).abs() > const Duration(seconds: 3) || sampel > lama ? sampel : lama;
    } catch (_) {}
  }

  Future<String?> uidTersimpan() => _pengaturan.baca(kunciUid);

  Map<String, dynamic> _json(http.Response r) {
    _catatJam(r);
    final isi = r.body.isEmpty ? <String, dynamic>{} : jsonDecode(r.body);
    final peta = isi is Map<String, dynamic> ? isi : <String, dynamic>{'hasil': isi};
    if (r.statusCode >= 300) {
      final error = peta['error'];
      final pesan = (error is Map ? error['message'] : null) ?? 'HTTP ${r.statusCode}';
      throw GagalOnline('Server menolak: $pesan', kode: r.statusCode);
    }
    return peta;
  }

  Future<T> _jaga<T>(Future<T> Function() kerja) async {
    try {
      return await kerja();
    } on GagalOnline {
      rethrow;
    } catch (_) {
      throw GagalOnline('Tidak bisa terhubung. Cek koneksi internet lalu coba lagi.');
    }
  }

  /// Token masuk yang masih berlaku, membuat akun anonim baru kalau belum ada.
  Future<({String token, String uid})> masuk() => _jaga(() async {
    final uid = await _pengaturan.baca(kunciUid);
    if (_token != null && uid != null && DateTime.now().isBefore(_tokenSampai!)) {
      return (token: _token!, uid: uid);
    }
    final refresh = await _pengaturan.baca(kunciRefresh);
    if (refresh != null && uid != null) {
      final isi = _json(
        await _http.post(
          Uri.parse('https://securetoken.googleapis.com/v1/token?key=$firebaseApiKey'),
          headers: {'Content-Type': 'application/x-www-form-urlencoded'},
          body: {'grant_type': 'refresh_token', 'refresh_token': refresh},
        ),
      );
      await _pengaturan.simpan(kunciRefresh, isi['refresh_token'] as String);
      _token = isi['id_token'] as String;
      _tokenSampai = DateTime.now().add(const Duration(minutes: 50));
      return (token: _token!, uid: isi['user_id'] as String);
    }
    final isi = _json(
      await _http.post(
        Uri.parse('https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=$firebaseApiKey'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'returnSecureToken': true}),
      ),
    );
    await _pengaturan.simpan(kunciRefresh, isi['refreshToken'] as String);
    await _pengaturan.simpan(kunciUid, isi['localId'] as String);
    _token = isi['idToken'] as String;
    _tokenSampai = DateTime.now().add(const Duration(minutes: 50));
    return (token: _token!, uid: isi['localId'] as String);
  });

  Future<String?> refreshTersimpan() => _pengaturan.baca(kunciRefresh);

  /// Masuk ke akun lama dengan token penyegar (dari kode pemulihan),
  /// supaya HP baru jadi pemilik grup yang sama.
  Future<String> masukDenganRefresh(String refresh) => _jaga(() async {
    final isi = _json(
      await _http.post(
        Uri.parse('https://securetoken.googleapis.com/v1/token?key=$firebaseApiKey'),
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: {'grant_type': 'refresh_token', 'refresh_token': refresh},
      ),
    );
    final uid = isi['user_id'] as String;
    await _pengaturan.simpan(kunciRefresh, isi['refresh_token'] as String);
    await _pengaturan.simpan(kunciUid, uid);
    _token = isi['id_token'] as String;
    _tokenSampai = DateTime.now().add(const Duration(minutes: 50));
    return uid;
  });

  Future<Map<String, String>> _kepala({bool login = true}) async => {
    'Content-Type': 'application/json',
    if (login) 'Authorization': 'Bearer ${(await masuk()).token}',
  };

  Uri _uri(String jalur, [Map<String, String>? query]) =>
      Uri.parse('$_akar/$jalur').replace(queryParameters: {'key': firebaseApiKey, ...?query});

  /// Baca satu dokumen. Null kalau tidak ada.
  Future<Dokumen?> ambil(String jalur, {bool login = true}) => _jaga(() async {
    final r = await _http.get(_uri(jalur), headers: await _kepala(login: login));
    if (r.statusCode == 404) return null;
    return dariFirestore(_json(r));
  });

  /// Baca sebagian kolom satu dokumen saja (hemat kuota). Null kalau tidak ada.
  Future<Dokumen?> ambilKolom(String jalur, List<String> kolom, {bool login = true}) => _jaga(() async {
    final uri = Uri.parse('$_akar/$jalur').replace(queryParameters: {'key': firebaseApiKey, 'mask.fieldPaths': kolom});
    final r = await _http.get(uri, headers: await _kepala(login: login));
    if (r.statusCode == 404) return null;
    return dariFirestore(_json(r));
  });

  /// Tulis (buat atau timpa) satu dokumen.
  ///
  /// [hanya] membatasi kolom yang ditimpa; kolom lain di server tetap.
  Future<void> tulis(String jalur, Map<String, Object?> data, {bool hanya = false}) => _jaga(() async {
    final uri = hanya
        ? Uri.parse('$_akar/$jalur').replace(
            queryParameters: {'key': firebaseApiKey, 'updateMask.fieldPaths': data.keys.toList()},
          )
        : _uri(jalur);
    _json(await _http.patch(uri, headers: await _kepala(), body: jsonEncode({'fields': keFields(data)})));
  });

  /// Ubah sebagian kolom saja.
  Future<void> ubah(String jalur, Map<String, Object?> data) => _jaga(() async {
    final uri = Uri.parse('$_akar/$jalur').replace(
      queryParameters: {
        'key': firebaseApiKey,
        'updateMask.fieldPaths': data.keys.toList(),
        'currentDocument.exists': 'true',
      },
    );
    _json(await _http.patch(uri, headers: await _kepala(), body: jsonEncode({'fields': keFields(data)})));
  });

  /// Buat dokumen baru dengan id otomatis. Mengembalikan id-nya.
  Future<String> tambah(String koleksi, Map<String, Object?> data) => _jaga(() async {
    final isi = _json(await _http.post(_uri(koleksi), headers: await _kepala(), body: jsonEncode({'fields': keFields(data)})));
    return (isi['name'] as String).split('/').last;
  });

  Future<void> hapus(String jalur) => _jaga(() async {
    final r = await _http.delete(_uri(jalur), headers: await _kepala());
    if (r.statusCode != 404) _json(r);
  });

  /// Semua dokumen dalam satu koleksi (maksimal 300).
  Future<List<Dokumen>> daftar(String koleksi) => _jaga(() async {
    final isi = _json(await _http.get(_uri(koleksi, {'pageSize': '300'}), headers: await _kepala()));
    return [for (final d in (isi['documents'] as List? ?? const [])) dariFirestore(d as Map<String, dynamic>)];
  });

  /// Kueri satu koleksi di bawah [induk] dengan syarat kolom == nilai.
  Future<List<Dokumen>> cari(String induk, String koleksi, String kolom, Object nilai) => _jaga(() async {
    final r = await _http.post(
      Uri.parse('$_akar/$induk:runQuery').replace(queryParameters: {'key': firebaseApiKey}),
      headers: await _kepala(),
      body: jsonEncode({
        'structuredQuery': {
          'from': [
            {'collectionId': koleksi},
          ],
          'where': {
            'fieldFilter': {
              'field': {'fieldPath': kolom},
              'op': 'EQUAL',
              'value': keNilai(nilai),
            },
          },
          'limit': 300,
        },
      }),
    );
    final isi = _json(r)['hasil'] as List? ?? const [];
    return [
      for (final baris in isi)
        if ((baris as Map)['document'] != null) dariFirestore(baris['document'] as Map<String, dynamic>),
    ];
  });
}

Map<String, Object?> keNilai(Object? v) => switch (v) {
  null => {'nullValue': null},
  bool b => {'booleanValue': b},
  int i => {'integerValue': '$i'},
  double d => {'doubleValue': d},
  DateTime t => {'timestampValue': t.toUtc().toIso8601String()},
  String s => {'stringValue': s},
  _ => throw ArgumentError('Tipe tidak didukung: ${v.runtimeType}'),
};

Map<String, Object?> keFields(Map<String, Object?> data) => {for (final e in data.entries) e.key: keNilai(e.value)};

Object? bacaNilai(Map<String, dynamic> v) {
  if (v.containsKey('stringValue')) return v['stringValue'];
  if (v.containsKey('integerValue')) return int.parse('${v['integerValue']}');
  if (v.containsKey('doubleValue')) return (v['doubleValue'] as num).toDouble();
  if (v.containsKey('booleanValue')) return v['booleanValue'];
  if (v.containsKey('timestampValue')) return DateTime.parse(v['timestampValue'] as String);
  return null;
}

Dokumen dariFirestore(Map<String, dynamic> d) => Dokumen(
  (d['name'] as String).split('/').last,
  {
    for (final e in ((d['fields'] as Map<String, dynamic>?) ?? const {}).entries)
      e.key: bacaNilai(e.value as Map<String, dynamic>),
  },
);

final httpClientProvider = Provider<http.Client>((ref) {
  final c = http.Client();
  ref.onDispose(c.close);
  return c;
});

final firebaseRestProvider = Provider(
  (ref) => FirebaseRest(ref.watch(pengaturanRepositoryProvider), ref.watch(httpClientProvider)),
);
