// Pengajuan bayar dari anggota ("Aku sudah bayar") yang menunggu konfirmasi bendahara.
//
// Data ini ditulis HP orang lain, jadi tipenya diperiksa dulu: satu data rusak
// tidak boleh menggagalkan sinkron seluruh grup.

import 'dart:convert';

import '../../../core/database/app_database.dart';

final _polaPeriode = RegExp(r'^\d{4}-(0[1-9]|1[0-2])(-(0[1-9]|[12]\d|3[01]))?$');

String _teks(Object? v) => v is String ? v : '';

/// Foto base64 yang bisa dibuka, atau kosong kalau rusak.
String _foto(Object? v) {
  final t = _teks(v);
  try {
    base64Decode(t);
    return t;
  } on FormatException {
    return '';
  }
}

enum StatusPengajuan {
  menunggu('Menunggu konfirmasi'),

  /// Diterima admin kedua; HP bendahara yang nanti mencatatnya lalu jadi [diterima].
  disetujui('Diterima'),
  diterima('Diterima'),
  ditolak('Ditolak');

  const StatusPengajuan(this.label);
  final String label;

  /// Sudah diterima (oleh bendahara atau admin kedua).
  bool get lolos => this == diterima || this == disetujui;

  static StatusPengajuan dariNama(Object? n) =>
      StatusPengajuan.values.firstWhere((s) => s.name == n, orElse: () => StatusPengajuan.menunggu);
}

class Pengajuan {
  const Pengajuan({
    required this.id,
    required this.uid,
    required this.anggotaId,
    required this.periode,
    required this.nominal,
    required this.catatan,
    required this.bukti,
    required this.status,
    required this.dibuat,
    this.alasan = '',
    this.oleh = '',
  });

  final String id;
  final String uid;
  final int anggotaId;
  final String periode;
  final int nominal;
  final String catatan;

  /// Foto bukti transfer dalam base64 (JPEG kecil). Kosong kalau tanpa foto.
  final String bukti;
  final StatusPengajuan status;
  final DateTime dibuat;
  final String alasan;

  /// Nama admin kedua yang menerima/menolak. Kosong kalau bendahara sendiri.
  final String oleh;

  /// Dikirim dari akun yang sudah disetujui bendahara untuk anggota ini.
  bool dariAkun(String? akun) => akun == uid;

  /// Null kalau datanya rusak (tipe salah, periode ngawur, nominal tidak masuk akal).
  static Pengajuan? dariData(String id, Map<String, Object?> d) {
    final anggotaId = d['anggotaId'], periode = d['periode'], nominal = d['nominal'], dibuat = d['dibuat'];
    if (anggotaId is! int || nominal is! int || nominal <= 0) return null;
    if (periode is! String || !_polaPeriode.hasMatch(periode)) return null;
    return Pengajuan(
      id: id,
      uid: _teks(d['uid']),
      anggotaId: anggotaId,
      periode: periode,
      nominal: nominal,
      catatan: _teks(d['catatan']),
      bukti: _foto(d['bukti']),
      status: StatusPengajuan.dariNama(d['status']),
      dibuat: dibuat is DateTime ? dibuat : DateTime.fromMillisecondsSinceEpoch(0),
      alasan: _teks(d['alasan']),
      oleh: _teks(d['oleh']),
    );
  }
}

/// Data anggota yang gabung lewat aplikasi (dokumen laporan/{kode}/anggota/{uid}).
class AkunAnggota {
  const AkunAnggota({required this.uid, required this.anggotaId, required this.nama, required this.avatar});
  final String uid;

  /// Null kalau dia mendaftar dengan nama baru dan belum dimasukkan bendahara.
  final int? anggotaId;
  final String nama;
  final String? avatar;

  /// Null kalau datanya rusak.
  static AkunAnggota? dariData(String uid, Map<String, Object?> d) {
    final anggotaId = d['anggotaId'], avatar = d['avatar'];
    if (anggotaId is! int? || avatar is! String?) return null;
    return AkunAnggota(uid: uid, anggotaId: anggotaId, nama: _teks(d['nama']).trim(), avatar: avatar);
  }
}

/// Akun yang minta masuk grup dan belum disetujui bendahara.
class PermintaanGabung {
  const PermintaanGabung({required this.akun, this.untuk});
  final AkunAnggota akun;

  /// Anggota di daftar yang dia akui sebagai dirinya. Null kalau mendaftar nama baru.
  final AnggotaData? untuk;

  String get nama => untuk?.nama ?? akun.nama;
}
