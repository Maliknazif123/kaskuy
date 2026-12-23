// Sisi anggota: gabung ke grup bendahara, lihat ringkasan, kirim konfirmasi bayar.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/online/firebase_rest.dart';
import '../../arisan/domain/kocok_live.dart';
import '../../grup_online/domain/pengajuan.dart';
import '../../pengaturan/data/pengaturan_repository.dart';
import '../domain/ringkasan_grup.dart';

class GabungRepository {
  GabungRepository(this._fb, this._pengaturan);
  final FirebaseRest _fb;
  final PengaturanRepository _pengaturan;

  static const kunciPeran = 'peran';
  static const kunciKode = 'gabung_kode';
  static const kunciCache = 'gabung_cache';

  Stream<String?> pantauPeran() => _pengaturan.pantau(kunciPeran);
  Stream<String?> pantauKode() => _pengaturan.pantau(kunciKode);
  Future<String?> kode() => _pengaturan.baca(kunciKode);
  Future<String?> uid() => _fb.uidTersimpan();

  /// Ringkasan terakhir yang tersimpan di HP (supaya tetap tampil saat offline).
  Future<RingkasanGrup?> cache() async {
    final teks = await _pengaturan.baca(kunciCache);
    return teks == null ? null : RingkasanGrup.dariJson(teks);
  }

  /// Baca ringkasan grup dari server. Tidak perlu login.
  Future<RingkasanGrup> ambilGrup(String kode, {bool simpan = false}) async {
    final d = await _fb.ambil('laporan/$kode', login: false);
    final isi = d?.data['isi'];
    if (isi is! String || isi.isEmpty) throw GagalOnline('Grup tidak ditemukan. Cek lagi kodenya atau minta link baru.', kode: 404);
    if (simpan) await _pengaturan.simpan(kunciCache, isi);
    return RingkasanGrup.dariJson(isi);
  }

  /// Ringkasan sekaligus siaran kocok arisan live, cara bayar, dan admin kedua.
  /// Gambar QRIS tidak ikut (diambil terpisah dengan [ambilQris]) supaya hemat kuota.
  Future<InfoGrupOnline> ambilGrupDanLive(String kode) async {
    final d = await _fb.ambilKolom('laporan/$kode', ['isi', 'live', 'bayarInfo', 'adaQris', 'admin2'], login: false);
    final isi = d?.data['isi'];
    if (isi is! String || isi.isEmpty) throw GagalOnline('Grup tidak ditemukan. Cek lagi kodenya atau minta link baru.', kode: 404);
    await _pengaturan.simpan(kunciCache, isi);
    return InfoGrupOnline(
      ringkasan: RingkasanGrup.dariJson(isi),
      live: KocokLive.dariJson(d?.data['live']),
      bayarInfo: d?.data['bayarInfo'] as String? ?? '',
      adaQris: d?.data['adaQris'] == true,
      admin2: d?.data['admin2'] as String? ?? '',
    );
  }

  /// Gambar QRIS bendahara (base64). Kosong kalau belum diisi.
  Future<String> ambilQris(String kode) async {
    final d = await _fb.ambilKolom('laporan/$kode', ['bayarQris'], login: false);
    return d?.data['bayarQris'] as String? ?? '';
  }

  // ---- Admin kedua ----

  /// Pengajuan yang menunggu dicek (hanya bisa dibaca admin kedua & bendahara).
  /// Bayaran admin kedua sendiri tidak ikut: itu dicek bendahara.
  Future<List<Pengajuan>> pengajuanMenunggu(String kode) async {
    final saya = (await _fb.masuk()).uid;
    return [
      for (final d in await _fb.cari('laporan/$kode', 'bayar', 'status', StatusPengajuan.menunggu.name))
        ?Pengajuan.dariData(d.id, d.data),
    ]
      ..removeWhere((p) => p.uid == saya)
      ..sort((a, b) => a.dibuat.compareTo(b.dibuat));
  }

  /// Admin kedua menerima: HP bendahara yang nanti mencatat iurannya.
  Future<void> setujuiSebagaiAdmin(String kode, String id, {required String oleh}) =>
      _fb.ubah('laporan/$kode/bayar/$id', {'status': StatusPengajuan.disetujui.name, 'bukti': '', 'oleh': oleh});

  Future<void> tolakSebagaiAdmin(String kode, String id, {required String alasan, required String oleh}) =>
      _fb.ubah('laporan/$kode/bayar/$id', {
        'status': StatusPengajuan.ditolak.name,
        'alasan': alasan.trim(),
        'bukti': '',
        'oleh': oleh,
      });

  /// Baca kolom live saja (dipakai polling saat menonton kocokan).
  Future<KocokLive?> ambilLive(String kode) async {
    final d = await _fb.ambilKolom('laporan/$kode', ['live'], login: false);
    return KocokLive.dariJson(d?.data['live']);
  }

  /// Jam server (UTC), supaya hitung mundur sama dengan HP bendahara.
  DateTime jamServer() => _fb.jamServer();

  Future<AkunAnggota?> akunSaya(String kode) async {
    final masuk = await _fb.masuk();
    final d = await _fb.ambil('laporan/$kode/anggota/${masuk.uid}');
    return d == null ? null : AkunAnggota.dariData(d.id, d.data);
  }

  /// Gabung sebagai anggota [anggotaId] (nama yang sudah ada di daftar), atau
  /// daftar dengan nama baru (anggotaId null) yang nanti otomatis ditambahkan
  /// oleh aplikasi bendahara.
  Future<void> gabung(String kode, {int? anggotaId, required String nama, required String avatar, required DateTime sekarang}) async {
    final masuk = await _fb.masuk();
    await _fb.tulis('laporan/$kode/anggota/${masuk.uid}', {
      'anggotaId': anggotaId,
      'nama': nama.trim(),
      'avatar': avatar,
      'diperbarui': sekarang,
    });
    await _pengaturan.simpan(kunciKode, kode);
    await _pengaturan.simpan(kunciPeran, 'anggota');
  }

  Future<void> ubahAvatar(String kode, String avatar, DateTime sekarang) async {
    final masuk = await _fb.masuk();
    await _fb.ubah('laporan/$kode/anggota/${masuk.uid}', {'avatar': avatar, 'diperbarui': sekarang});
  }

  Future<void> kirimBayar(
    String kode, {
    required int anggotaId,
    required String periode,
    required int nominal,
    required String catatan,
    required String bukti,
    required DateTime sekarang,
  }) async {
    final masuk = await _fb.masuk();
    await _fb.tambah('laporan/$kode/bayar', {
      'uid': masuk.uid,
      'anggotaId': anggotaId,
      'periode': periode,
      'nominal': nominal,
      'catatan': catatan.trim(),
      'bukti': bukti,
      'status': StatusPengajuan.menunggu.name,
      'alasan': '',
      'dibuat': sekarang,
    });
  }

  Future<List<Pengajuan>> pengajuanSaya(String kode) async {
    final masuk = await _fb.masuk();
    return [
      for (final d in await _fb.cari('laporan/$kode', 'bayar', 'uid', masuk.uid)) ?Pengajuan.dariData(d.id, d.data),
    ]..sort((a, b) => b.dibuat.compareTo(a.dibuat));
  }

  Future<void> batalkan(String kode, String id) => _fb.hapus('laporan/$kode/bayar/$id');

  /// Keluar dari grup. Akun anonim tetap ada supaya bisa gabung lagi.
  Future<void> keluar() async {
    final kode = await _pengaturan.baca(kunciKode);
    if (kode != null) {
      final masuk = await _fb.masuk();
      await _fb.hapus('laporan/$kode/anggota/${masuk.uid}');
    }
    await _pengaturan.hapus(kunciKode);
    await _pengaturan.hapus(kunciCache);
    await _pengaturan.hapus(kunciPeran);
  }
}

/// Isi dokumen grup yang dibaca anggota.
class InfoGrupOnline {
  const InfoGrupOnline({
    required this.ringkasan,
    this.live,
    this.bayarInfo = '',
    this.adaQris = false,
    this.admin2 = '',
  });
  final RingkasanGrup ringkasan;
  final KocokLive? live;
  final String bayarInfo;
  final bool adaQris;

  /// uid admin kedua. Kosong kalau tidak ada.
  final String admin2;
}

final gabungRepositoryProvider = Provider(
  (ref) => GabungRepository(ref.watch(firebaseRestProvider), ref.watch(pengaturanRepositoryProvider)),
);

final peranProvider = StreamProvider<String?>((ref) => ref.watch(gabungRepositoryProvider).pantauPeran());
