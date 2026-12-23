// Sisi bendahara: grup online di Firestore.
//
// Data utama tetap di HP bendahara. Yang dikirim ke server:
// - laporan/{kode}: ringkasan JSON (saldo, status iuran, avatar, transaksi terbaru).
// - Anggota menulis sendiri laporan/{kode}/anggota/{uid} saat gabung, dan
//   laporan/{kode}/bayar/{id} saat menekan "Aku sudah bayar".
// Bendahara menarik keduanya: permintaan gabung dan pengajuan bayar tinggal
// diterima atau ditolak.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/online/firebase_rest.dart';
import '../../anggota/data/anggota_repository.dart';
import '../../arisan/domain/kocok_live.dart';
import '../../iuran/domain/periode.dart';
import '../../pengaturan/data/pengaturan_repository.dart';
import '../../transaksi/data/transaksi_repository.dart';
import '../domain/pengajuan.dart';
import '../domain/ringkasan_online.dart';

class GrupOnlineRepository {
  GrupOnlineRepository(this._fb, this._pengaturan, this._anggota, this._transaksi);
  final FirebaseRest _fb;
  final PengaturanRepository _pengaturan;
  final AnggotaRepository _anggota;
  final TransaksiRepository _transaksi;

  static const kunciKode = 'online_kode';
  static const kunciTerakhir = 'online_terakhir';

  /// Cara bayar yang dilihat anggota: teks rekening/e-wallet dan gambar QRIS (base64).
  static const kunciBayarInfo = 'bayar_info';
  static const kunciBayarQris = 'bayar_qris';

  /// Admin kedua: uid akun anggota yang boleh ikut konfirmasi bayar, dan namanya.
  static const kunciAdmin2 = 'admin2_uid';
  static const kunciAdmin2Nama = 'admin2_nama';

  Stream<String?> pantauKode() => _pengaturan.pantau(kunciKode);
  Stream<String?> pantauTerakhir() => _pengaturan.pantau(kunciTerakhir);
  Future<String?> kode() => _pengaturan.baca(kunciKode);

  /// Unggah ringkasan terbaru. Kode grup baru hanya dibuat kalau [buatBaru]
  /// (tombol "Aktifkan grup online"); sinkron otomatis tidak boleh
  /// menghidupkan lagi grup yang sudah dimatikan.
  Future<String> unggah(Map<String, Object?> ringkasan, DateTime sekarang, {bool buatBaru = false}) async {
    final ada = await _pengaturan.baca(kunciKode);
    if (ada == null && !buatBaru) throw const GrupOnlineMati();
    final masuk = await _fb.masuk();
    final kode = ada ?? buatKodeLaporan();
    // Hanya tiga kolom ini yang ditimpa, supaya kolom "live" (kocok arisan) tidak hilang.
    await _fb.tulis('laporan/$kode', {
      'pemilik': masuk.uid,
      'isi': jsonRingkasan(ringkasan),
      'diperbarui': sekarang,
    }, hanya: true);
    await _pengaturan.simpan(kunciKode, kode);
    await _pengaturan.simpan(kunciTerakhir, sekarang.toIso8601String());
    // Grup baru: kirim juga cara bayar & admin kedua yang sudah diisi sebelumnya.
    if (ada == null) await _kirimTambahan(kode);
    return kode;
  }

  Future<void> _kirimTambahan(String kode) async {
    final qris = await _pengaturan.baca(kunciBayarQris) ?? '';
    await _fb.ubah('laporan/$kode', {
      'bayarInfo': await _pengaturan.baca(kunciBayarInfo) ?? '',
      'bayarQris': qris,
      'adaQris': qris.isNotEmpty,
      'admin2': await _pengaturan.baca(kunciAdmin2) ?? '',
    });
  }

  /// Simpan cara bayar (teks rekening & QRIS). Langsung dikirim kalau grup online aktif.
  Future<void> simpanCaraBayar({required String info, required String qris}) async {
    await _pengaturan.simpan(kunciBayarInfo, info.trim());
    if (qris.isEmpty) {
      await _pengaturan.hapus(kunciBayarQris);
    } else {
      await _pengaturan.simpan(kunciBayarQris, qris);
    }
    final kode = await _pengaturan.baca(kunciKode);
    if (kode != null) await _kirimTambahan(kode);
  }

  /// Jadikan akun anggota [uid] admin kedua (null = hapus admin kedua).
  Future<void> aturAdmin2(String? uid, {String nama = ''}) async {
    if (uid == null) {
      await _pengaturan.hapus(kunciAdmin2);
      await _pengaturan.hapus(kunciAdmin2Nama);
    } else {
      await _pengaturan.simpan(kunciAdmin2, uid);
      await _pengaturan.simpan(kunciAdmin2Nama, nama);
    }
    final kode = await _pengaturan.baca(kunciKode);
    if (kode != null) await _fb.ubah('laporan/$kode', {'admin2': uid ?? ''});
  }

  /// Siarkan keadaan kocok arisan live ke HP anggota.
  Future<void> siarkanLive(KocokLive live) async {
    final kode = await _pengaturan.baca(kunciKode);
    if (kode == null) return;
    await _fb.ubah('laporan/$kode', {'live': live.keJson()});
  }

  /// Jam server (UTC) untuk menentukan kapan roda mulai berputar.
  DateTime jamServer() => _fb.jamServer();

  /// Tarik akun anggota yang gabung, lalu cocokkan dengan daftar anggota di HP.
  ///
  /// Kolom anggotaId di server ditulis sendiri oleh yang gabung, jadi cuma
  /// permintaan: akun baru terhubung setelah bendahara menyetujui ([terimaGabung]).
  /// `berubah` true kalau ringkasan perlu diunggah ulang.
  Future<({bool berubah, List<PermintaanGabung> permintaan})> tarikAnggota({required List<AnggotaData> lokal}) async {
    final kode = await _pengaturan.baca(kunciKode);
    if (kode == null) return (berubah: false, permintaan: const <PermintaanGabung>[]);
    final akun = [for (final d in await _fb.daftar('laporan/$kode/anggota')) ?AkunAnggota.dariData(d.id, d.data)];
    final perId = {for (final a in lokal) a.id: a};
    final perAkun = {for (final a in lokal) if (a.akun != null) a.akun!: a};
    final klaim = {for (final k in akun) k.uid: k.anggotaId};
    final permintaan = <PermintaanGabung>[];
    var berubah = false;
    for (final k in akun) {
      final milik = perAkun[k.uid];
      if (milik != null && (k.anggotaId == null || k.anggotaId == milik.id)) {
        if (k.anggotaId == null) await _fb.ubah('laporan/$kode/anggota/${k.uid}', {'anggotaId': milik.id});
        if (k.avatar != null && milik.avatar != k.avatar) {
          await _anggota.ubahAvatar(milik.id, k.avatar);
          berubah = true;
        }
        continue;
      }
      final a = perId[k.anggotaId];
      // Nama ini sudah dipegang akun lain yang masih gabung: jangan sampai
      // orang yang cuma tahu kode grup bisa menyamar jadi anggota itu.
      if (a?.akun != null && klaim[a!.akun] == a.id) {
        await _fb.hapus('laporan/$kode/anggota/${k.uid}');
        continue;
      }
      if (a == null && k.nama.isEmpty) continue;
      permintaan.add(PermintaanGabung(akun: k, untuk: a));
    }
    // Akun yang sudah keluar grup: lepas tandanya.
    for (final a in lokal) {
      if (a.akun != null && !klaim.containsKey(a.akun)) {
        if (a.akun == await _pengaturan.baca(kunciAdmin2)) await aturAdmin2(null);
        await _anggota.hubungkanAkun(a.id, null);
        berubah = true;
      }
    }
    return (berubah: berubah, permintaan: permintaan);
  }

  /// Setujui permintaan gabung: hubungkan ke anggota yang dipilih, atau tambahkan nama baru.
  Future<void> terimaGabung(PermintaanGabung p, {required String sejakBaru}) async {
    final kode = await _pengaturan.baca(kunciKode);
    if (kode == null) throw const GrupOnlineMati();
    final uid = p.akun.uid;
    for (final a in await _anggota.pantauSemua().first) {
      if (a.akun == uid) await _anggota.hubungkanAkun(a.id, null);
    }
    if (p.untuk case final a?) {
      await _anggota.hubungkanAkun(a.id, uid, avatar: p.akun.avatar);
      return;
    }
    final nama = p.akun.nama.length > 40 ? p.akun.nama.substring(0, 40) : p.akun.nama;
    final id = await _anggota.tambah(nama, sejak: sejakBaru, avatar: p.akun.avatar, akun: uid);
    await _fb.ubah('laporan/$kode/anggota/$uid', {'anggotaId': id});
  }

  Future<void> tolakGabung(PermintaanGabung p) async {
    final kode = await _pengaturan.baca(kunciKode);
    if (kode != null) await _fb.hapus('laporan/$kode/anggota/${p.akun.uid}');
  }

  Future<List<Pengajuan>> pengajuanMenunggu() async {
    final kode = await _pengaturan.baca(kunciKode);
    if (kode == null) return const [];
    final hasil = [
      for (final d in await _fb.cari('laporan/$kode', 'bayar', 'status', StatusPengajuan.menunggu.name))
        ?Pengajuan.dariData(d.id, d.data),
    ]..sort((a, b) => a.dibuat.compareTo(b.dibuat));
    return hasil;
  }

  /// Pengajuan yang sudah diterima admin kedua tapi belum dicatat di HP ini:
  /// catat iurannya, lalu tandai diterima. Mengembalikan jumlah yang dicatat.
  Future<int> catatDariAdmin2({required List<AnggotaData> anggota, required JenisPeriode jenis, required DateTime sekarang}) async {
    final kode = await _pengaturan.baca(kunciKode);
    if (kode == null) return 0;
    final perId = {for (final a in anggota) a.id: a};
    final admin2 = await _pengaturan.baca(kunciAdmin2);
    var n = 0;
    for (final d in await _fb.cari('laporan/$kode', 'bayar', 'status', StatusPengajuan.disetujui.name)) {
      final p = Pengajuan.dariData(d.id, d.data);
      if (p == null) continue;
      final a = perId[p.anggotaId];
      // Bayaran admin kedua sendiri, atau dari akun yang bukan pemegang nama itu:
      // kembalikan ke bendahara untuk dicek.
      if (p.uid == admin2 || (a != null && !p.dariAkun(a.akun))) {
        await _fb.ubah('laporan/$kode/bayar/${p.id}', {'status': StatusPengajuan.menunggu.name});
        continue;
      }
      if (a != null) {
        await _transaksi.bayarIuran(anggota: a, kunci: p.periode, jenis: jenis, nominal: p.nominal, sekarang: sekarang);
        n++;
      }
      await _fb.ubah('laporan/$kode/bayar/${p.id}', {'status': StatusPengajuan.diterima.name});
    }
    return n;
  }

  /// Terima pengajuan: catat iurannya di HP, lalu tandai diterima di server.
  /// Foto bukti dihapus dari server supaya kuota gratis tetap lega.
  Future<void> terima(Pengajuan p, {required AnggotaData anggota, required JenisPeriode jenis, required DateTime sekarang}) async {
    final kode = await _pengaturan.baca(kunciKode);
    await _transaksi.bayarIuran(anggota: anggota, kunci: p.periode, jenis: jenis, nominal: p.nominal, sekarang: sekarang);
    await _fb.ubah('laporan/$kode/bayar/${p.id}', {'status': StatusPengajuan.diterima.name, 'bukti': ''});
  }

  Future<void> tolak(Pengajuan p, String alasan) async {
    final kode = await _pengaturan.baca(kunciKode);
    await _fb.ubah('laporan/$kode/bayar/${p.id}', {
      'status': StatusPengajuan.ditolak.name,
      'alasan': alasan.trim(),
      'bukti': '',
    });
  }

  /// Keluarkan akun anggota dari grup online (data anggotanya di HP tetap ada).
  Future<void> putuskan(AnggotaData a) async {
    final kode = await _pengaturan.baca(kunciKode);
    if (a.akun != null && a.akun == await _pengaturan.baca(kunciAdmin2)) await aturAdmin2(null);
    if (kode != null && a.akun != null) await _fb.hapus('laporan/$kode/anggota/${a.akun}');
    await _anggota.hubungkanAkun(a.id, null);
  }

  /// Matikan grup online: hapus semua data di server. Link lama tidak bisa dibuka.
  ///
  /// Dokumen grupnya dikosongkan, bukan dihapus: kalau dihapus, orang yang masih
  /// punya kodenya bisa membuat ulang grup itu dan memasang QRIS miliknya.
  Future<void> matikan() async {
    final kode = await _pengaturan.baca(kunciKode);
    if (kode != null) {
      for (final koleksi in ['anggota', 'bayar']) {
        // Server memberi paling banyak 300 dokumen sekali minta, jadi ulangi sampai habis.
        while (true) {
          final sisa = await _fb.daftar('laporan/$kode/$koleksi');
          if (sisa.isEmpty) break;
          for (final d in sisa) {
            await _fb.hapus('laporan/$kode/$koleksi/${d.id}');
          }
        }
      }
      // Backup online cuma satu dokumen (koleksinya tidak boleh di-list).
      await _fb.hapus('laporan/$kode/cadangan/utama');
      final masuk = await _fb.masuk();
      await _fb.tulis('laporan/$kode', {'pemilik': masuk.uid, 'isi': ''});
    }
    for (final a in await _anggota.pantauSemua().first) {
      if (a.akun != null) await _anggota.hubungkanAkun(a.id, null);
    }
    await _pengaturan.hapus(kunciKode);
    await _pengaturan.hapus(kunciTerakhir);
    await _pengaturan.hapus(kunciAdmin2);
    await _pengaturan.hapus(kunciAdmin2Nama);
  }
}

final grupOnlineRepositoryProvider = Provider(
  (ref) => GrupOnlineRepository(
    ref.watch(firebaseRestProvider),
    ref.watch(pengaturanRepositoryProvider),
    ref.watch(anggotaRepositoryProvider),
    ref.watch(transaksiRepositoryProvider),
  ),
);

final admin2Provider = StreamProvider<String?>(
  (ref) => ref.watch(pengaturanRepositoryProvider).pantau(GrupOnlineRepository.kunciAdmin2Nama),
);
final caraBayarProvider = StreamProvider<String?>(
  (ref) => ref.watch(pengaturanRepositoryProvider).pantau(GrupOnlineRepository.kunciBayarInfo),
);
final qrisProvider = StreamProvider<String?>(
  (ref) => ref.watch(pengaturanRepositoryProvider).pantau(GrupOnlineRepository.kunciBayarQris),
);

final kodeGrupProvider = StreamProvider<String?>((ref) => ref.watch(grupOnlineRepositoryProvider).pantauKode());
final terakhirUnggahProvider = StreamProvider<String?>((ref) => ref.watch(grupOnlineRepositoryProvider).pantauTerakhir());

/// Grup online sedang dimatikan, jadi tidak ada yang diunggah.
class GrupOnlineMati implements Exception {
  const GrupOnlineMati();
  @override
  String toString() => 'Grup online sedang dimatikan';
}
