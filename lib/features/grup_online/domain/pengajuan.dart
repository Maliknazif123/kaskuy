// Pengajuan bayar dari anggota ("Aku sudah bayar") yang menunggu konfirmasi bendahara.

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

  static Pengajuan dariData(String id, Map<String, Object?> d) => Pengajuan(
    id: id,
    uid: d['uid'] as String? ?? '',
    anggotaId: d['anggotaId'] as int? ?? 0,
    periode: d['periode'] as String? ?? '',
    nominal: d['nominal'] as int? ?? 0,
    catatan: d['catatan'] as String? ?? '',
    bukti: d['bukti'] as String? ?? '',
    status: StatusPengajuan.dariNama(d['status']),
    dibuat: d['dibuat'] as DateTime? ?? DateTime.fromMillisecondsSinceEpoch(0),
    alasan: d['alasan'] as String? ?? '',
    oleh: d['oleh'] as String? ?? '',
  );
}

/// Data anggota yang gabung lewat aplikasi (dokumen laporan/{kode}/anggota/{uid}).
class AkunAnggota {
  const AkunAnggota({required this.uid, required this.anggotaId, required this.nama, required this.avatar});
  final String uid;

  /// Null kalau dia mendaftar dengan nama baru dan belum dimasukkan bendahara.
  final int? anggotaId;
  final String nama;
  final String? avatar;

  static AkunAnggota dariData(String uid, Map<String, Object?> d) => AkunAnggota(
    uid: uid,
    anggotaId: d['anggotaId'] as int?,
    nama: (d['nama'] as String? ?? '').trim(),
    avatar: d['avatar'] as String?,
  );
}
