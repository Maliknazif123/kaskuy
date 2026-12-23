// Sinkron otomatis untuk bendahara.
//
// - Setiap ada perubahan (bayar, catat, anggota baru) ringkasan diunggah ulang
//   beberapa detik kemudian, jadi anggota selalu lihat data terbaru.
// - Saat aplikasi dibuka atau kembali dari latar belakang, anggota baru dan
//   pengajuan bayar ditarik dari server.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/online/firebase_rest.dart';
import '../../../core/providers.dart';
import '../../cadangan/data/cadangan_online.dart';
import '../../anggota/data/anggota_repository.dart';
import '../../arisan/data/arisan_repository.dart';
import '../../arisan/domain/jadwal.dart';
import '../../iuran/domain/periode.dart';
import '../../pengaturan/data/pengaturan_repository.dart';
import '../../transaksi/data/transaksi_repository.dart';
import '../domain/pengajuan.dart';
import '../domain/ringkasan_online.dart';
import 'grup_online_repository.dart';

class StatusSinkron {
  const StatusSinkron({this.sibuk = false, this.menunggu = const [], this.permintaan = const [], this.galat});
  final bool sibuk;
  final List<Pengajuan> menunggu;

  /// Yang minta gabung dan belum disetujui.
  final List<PermintaanGabung> permintaan;
  final String? galat;

  /// Semua yang perlu dicek bendahara.
  int get jumlah => menunggu.length + permintaan.length;

  StatusSinkron salin({
    bool? sibuk,
    List<Pengajuan>? menunggu,
    List<PermintaanGabung>? permintaan,
    String? galat,
    bool hapusGalat = false,
  }) => StatusSinkron(
    sibuk: sibuk ?? this.sibuk,
    menunggu: menunggu ?? this.menunggu,
    permintaan: permintaan ?? this.permintaan,
    galat: hapusGalat ? null : (galat ?? this.galat),
  );
}

class SinkronGrup extends Notifier<StatusSinkron> {
  Timer? _tunda;

  @override
  StatusSinkron build() {
    // Data berubah → unggah ulang (ditunda sebentar supaya tidak berkali-kali).
    void jadwalkan(Object? _, Object? _) => _jadwalUnggah();
    ref.listen(transaksiProvider, jadwalkan);
    ref.listen(anggotaProvider, jadwalkan);
    ref.listen(grupProvider, jadwalkan);
    ref.listen(undianProvider, jadwalkan);
    ref.listen(jadwalKocokProvider, jadwalkan);
    ref.onDispose(() => _tunda?.cancel());
    return const StatusSinkron();
  }

  Future<String?> _kode() => ref.read(grupOnlineRepositoryProvider).kode();

  Future<void> _jadwalUnggah() async {
    if (await _kode() == null) return;
    _tunda?.cancel();
    _tunda = Timer(const Duration(seconds: 3), () => unggah().then((_) {}, onError: (_) {}));
  }

  /// Matikan grup online. Unggahan yang masih dijadwalkan dibatalkan dulu,
  /// supaya grup tidak otomatis hidup lagi.
  Future<void> matikan() async {
    _tunda?.cancel();
    _tunda = null;
    await ref.read(grupOnlineRepositoryProvider).matikan();
  }

  /// Unggah ringkasan sekarang. Melempar GagalOnline kalau gagal.
  /// [buatBaru] hanya dari tombol "Aktifkan grup online".
  Future<String> unggah({bool buatBaru = false}) async {
    final grup = ref.read(grupProvider).value;
    if (grup == null) throw StateError('Grup belum diisi');
    final sekarang = ref.read(jamProvider)();
    final ringkasan = buatRingkasanOnline(
      grup: grup,
      anggota: await ref.read(anggotaRepositoryProvider).pantauSemua().first,
      semua: await ref.read(transaksiRepositoryProvider).pantauSemua().first,
      sekarang: sekarang,
      undian: await ref.read(arisanRepositoryProvider).pantauSemua().first,
      jadwalKocok: int.tryParse(await ref.read(pengaturanRepositoryProvider).baca(kunciJadwalKocok) ?? ''),
    );
    final kode = await ref.read(grupOnlineRepositoryProvider).unggah(ringkasan, sekarang, buatBaru: buatBaru);
    await _cadanganOtomatis(sekarang);
    return kode;
  }

  /// Backup online paling sering sekali per [jedaCadanganOnline]. Gagal pun tidak apa-apa.
  Future<void> _cadanganOtomatis(DateTime sekarang) async {
    try {
      final terakhir = DateTime.tryParse(await ref.read(pengaturanRepositoryProvider).baca(kunciCadanganOnline) ?? '');
      if (terakhir != null && sekarang.difference(terakhir) < jedaCadanganOnline) return;
      await cadanganSekarang();
    } catch (_) {}
  }

  /// Kirim backup online sekarang juga.
  Future<void> cadanganSekarang() => unggahCadanganOnline(
    ref.read(firebaseRestProvider),
    ref.read(pengaturanRepositoryProvider),
    ref.read(dbAktifProvider),
    ref.read(jamProvider)(),
  );

  /// Tarik anggota baru & pengajuan bayar. Aman dipanggil kapan saja.
  Future<void> segarkan() async {
    if (await _kode() == null || state.sibuk) return;
    state = state.salin(sibuk: true, hapusGalat: true);
    try {
      final grup = ref.read(grupProvider).value;
      final repo = ref.read(grupOnlineRepositoryProvider);
      if (grup != null) {
        final hasil = await repo.tarikAnggota(lokal: await ref.read(anggotaRepositoryProvider).pantauSemua().first);
        state = state.salin(permintaan: hasil.permintaan);
        if (hasil.berubah) await unggah();
        // Pembayaran yang sudah diterima admin kedua: catat di HP ini.
        await repo.catatDariAdmin2(
          anggota: await ref.read(anggotaRepositoryProvider).pantauSemua().first,
          jenis: grup.periode,
          sekarang: ref.read(jamProvider)(),
        );
      }
      state = state.salin(sibuk: false, menunggu: await repo.pengajuanMenunggu());
    } catch (e) {
      state = state.salin(sibuk: false, galat: '$e');
    }
  }

  Future<void> terimaGabung(PermintaanGabung p) async {
    final grup = ref.read(grupProvider).value!;
    await ref
        .read(grupOnlineRepositoryProvider)
        .terimaGabung(p, sejakBaru: kunciPeriode(ref.read(jamProvider)(), grup.periode));
    _buangPermintaan(p);
    await unggah();
  }

  Future<void> tolakGabung(PermintaanGabung p) async {
    await ref.read(grupOnlineRepositoryProvider).tolakGabung(p);
    _buangPermintaan(p);
  }

  void _buangPermintaan(PermintaanGabung p) =>
      state = state.salin(permintaan: [...state.permintaan]..removeWhere((x) => x.akun.uid == p.akun.uid));

  Future<void> terima(Pengajuan p) async {
    final grup = ref.read(grupProvider).value!;
    final anggota = (await ref.read(anggotaRepositoryProvider).pantauSemua().first).where((a) => a.id == p.anggotaId);
    if (anggota.isEmpty) throw StateError('Anggota sudah dihapus dari daftar');
    await ref
        .read(grupOnlineRepositoryProvider)
        .terima(p, anggota: anggota.first, jenis: grup.periode, sekarang: ref.read(jamProvider)());
    state = state.salin(menunggu: [...state.menunggu]..removeWhere((x) => x.id == p.id));
  }

  Future<void> tolak(Pengajuan p, String alasan) async {
    await ref.read(grupOnlineRepositoryProvider).tolak(p, alasan);
    state = state.salin(menunggu: [...state.menunggu]..removeWhere((x) => x.id == p.id));
  }
}

final sinkronGrupProvider = NotifierProvider<SinkronGrup, StatusSinkron>(SinkronGrup.new);
