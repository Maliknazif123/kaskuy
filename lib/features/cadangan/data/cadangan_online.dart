// Backup online untuk grup yang sudah online.
//
// HP bendahara menyimpan salinan data grup (dikompres) di
// laporan/{kode}/cadangan/utama, yang hanya bisa dibaca pemilik grup.
// Kalau HP hilang/ganti, bendahara memasukkan "kode pemulihan" di HP baru:
// isinya kode grup + token akun, jadi HP baru jadi pemilik yang sama dan
// datanya bisa ditarik lagi.

import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/database/app_database.dart';
import '../../../core/online/firebase_rest.dart';
import '../../pengaturan/data/pengaturan_repository.dart';
import 'cadangan_repository.dart';

const kunciCadanganOnline = 'cadangan_online_terakhir';
const kunciPemulihanDisimpan = 'pemulihan_disimpan';

/// Jeda minimal antar backup online otomatis.
const jedaCadanganOnline = Duration(minutes: 30);

const _awalanPemulihan = 'KASKUY-PULIH';

String _jalur(String kode) => 'laporan/$kode/cadangan/utama';

/// Data grup → teks base64 (JSON yang di-gzip).
String kemasCadangan(Map<String, Object?> isiGrup) =>
    base64Encode(GZipEncoder().encode(utf8.encode(jsonEncode(isiGrup)))!);

Map<String, dynamic> bukaCadangan(String teks) =>
    jsonDecode(utf8.decode(GZipDecoder().decodeBytes(base64Decode(teks)))) as Map<String, dynamic>;

/// Kirim backup data grup ke server. Mengembalikan false kalau grup belum online.
Future<bool> unggahCadanganOnline(FirebaseRest fb, PengaturanRepository pengaturan, AppDatabase db, DateTime sekarang) async {
  final kode = await pengaturan.baca('online_kode');
  if (kode == null) return false;
  final isi = kemasCadangan(await CadanganRepository.isiGrup(db));
  if (isi.length > 880000) throw GagalOnline('Data terlalu besar untuk backup online. Pakai backup file ya.');
  await fb.tulis(_jalur(kode), {'isi': isi, 'dibuat': sekarang});
  await pengaturan.simpan(kunciCadanganOnline, sekarang.toIso8601String());
  return true;
}

/// Kode pemulihan untuk disimpan bendahara (misalnya dikirim ke WA sendiri).
Future<String?> buatKodePemulihan(FirebaseRest fb, PengaturanRepository pengaturan, String slot) async {
  final kode = await pengaturan.baca('online_kode');
  final refresh = await fb.refreshTersimpan();
  if (kode == null || refresh == null) return null;
  return '$_awalanPemulihan.$slot.$kode.$refresh';
}

/// Pesan siap kirim yang berisi kode pemulihan.
String pesanPemulihan(String namaGrup, String kodePemulihan) =>
    'Kode pemulihan Kaskuy untuk grup "$namaGrup". JANGAN dibagikan ke orang lain.\n\n'
    'Kalau HP hilang atau ganti: install Kaskuy, buka "Pindah HP? Pulihkan data", lalu tempel kode ini:\n\n'
    '$kodePemulihan';

/// Isi kode pemulihan. Null kalau formatnya salah.
({String slot, String kode, String refresh})? bacaKodePemulihan(String teks) {
  final cocok = RegExp(r'KASKUY-PULIH\.([a-z0-9]+)\.([a-z0-9]+)\.([A-Za-z0-9_\-]+)').firstMatch(teks);
  if (cocok == null) return null;
  return (slot: cocok.group(1)!, kode: cocok.group(2)!, refresh: cocok.group(3)!);
}

/// Pulihkan data grup dari server ke [db] memakai kode pemulihan.
/// Data di [db] akan DIGANTI.
Future<void> pulihkanDariOnline({
  required AppDatabase db,
  required http.Client klien,
  required String refresh,
  required String kode,
}) async {
  final pengaturan = PengaturanRepository(db);
  final fb = FirebaseRest(pengaturan, klien);
  await fb.masukDenganRefresh(refresh);
  final d = await fb.ambil(_jalur(kode));
  final isi = d?.data['isi'];
  if (isi is! String) throw GagalOnline('Backup online untuk grup ini belum ada.');
  await CadanganRepository.pulihkanGrup(db, bukaCadangan(isi));
}

final cadanganOnlineTerakhirProvider = StreamProvider<DateTime?>(
  (ref) => ref.watch(pengaturanRepositoryProvider).pantau(kunciCadanganOnline).map((t) => DateTime.tryParse(t ?? '')),
);

final pemulihanDisimpanProvider = StreamProvider<bool>(
  (ref) => ref.watch(pengaturanRepositoryProvider).pantau(kunciPemulihanDisimpan).map((t) => t != null),
);
