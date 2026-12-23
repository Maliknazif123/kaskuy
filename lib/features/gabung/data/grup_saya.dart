// Data grup yang dilihat anggota: ringkasan, akunnya sendiri, dan pengajuan bayarnya.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../arisan/domain/kocok_live.dart';
import '../../grup_online/domain/pengajuan.dart';
import '../domain/ringkasan_grup.dart';
import 'gabung_repository.dart';

class DataGrupSaya {
  const DataGrupSaya({
    required this.kode,
    required this.ringkasan,
    required this.akun,
    required this.pengajuan,
    this.offline = false,
    this.live,
    this.bayarInfo = '',
    this.adaQris = false,
    this.admin2 = '',
  });
  final String kode;
  final RingkasanGrup ringkasan;
  final AkunAnggota? akun;
  final List<Pengajuan> pengajuan;

  /// True kalau gagal terhubung dan yang tampil adalah data tersimpan.
  final bool offline;

  /// Siaran kocok arisan live terakhir (bisa sudah selesai/basi).
  final KocokLive? live;

  /// Cara bayar dari bendahara (rekening/e-wallet) dan apakah ada gambar QRIS.
  final String bayarInfo;
  final bool adaQris;

  /// uid admin kedua grup ini.
  final String admin2;

  /// Aku admin kedua: boleh ikut konfirmasi pembayaran.
  bool get sayaAdmin2 => admin2.isNotEmpty && akun != null && akun!.uid == admin2;

  DataGrupSaya salin({KocokLive? live}) => DataGrupSaya(
    kode: kode,
    ringkasan: ringkasan,
    akun: akun,
    pengajuan: pengajuan,
    offline: offline,
    live: live,
    bayarInfo: bayarInfo,
    adaQris: adaQris,
    admin2: admin2,
  );

  /// Null selama permintaan gabung belum disetujui bendahara.
  AnggotaRingkas? get saya {
    final a = ringkasan.cariAnggota(akun?.anggotaId);
    return a != null && a.gabung ? a : null;
  }

  /// Periode yang belum lunas dan belum diajukan (bisa dipilih saat "Aku sudah bayar").
  List<int> get periodeBisaDiajukan {
    final s = saya;
    if (s == null) return const [];
    final diajukan = {
      for (final p in pengajuan)
        if (p.status == StatusPengajuan.menunggu || p.status == StatusPengajuan.disetujui) p.periode,
    };
    return [
      for (var i = 0; i < s.iuran.length && i < ringkasan.kunciPeriode.length; i++)
        if (s.iuran[i] == false && !diajukan.contains(ringkasan.kunciPeriode[i])) i,
    ];
  }
}

class GrupSaya extends AsyncNotifier<DataGrupSaya?> {
  @override
  Future<DataGrupSaya?> build() async {
    final repo = ref.read(gabungRepositoryProvider);
    final kode = await repo.kode();
    if (kode == null) return null;
    try {
      final info = await repo.ambilGrupDanLive(kode);
      final akun = await repo.akunSaya(kode);
      final pengajuan = await repo.pengajuanSaya(kode);
      return DataGrupSaya(
        kode: kode,
        ringkasan: info.ringkasan,
        akun: akun,
        pengajuan: pengajuan,
        live: info.live,
        bayarInfo: info.bayarInfo,
        adaQris: info.adaQris,
        admin2: info.admin2,
      );
    } catch (e) {
      final cache = await repo.cache();
      if (cache == null) rethrow;
      return DataGrupSaya(kode: kode, ringkasan: cache, akun: null, pengajuan: const [], offline: true);
    }
  }

  Future<void> segarkan() async {
    state = await AsyncValue.guard(build);
  }

  /// Cek siaran live saja (murah: satu kolom). Dipanggil berkala di beranda anggota.
  Future<void> cekLive() async {
    final data = state.value;
    if (data == null || data.offline) return;
    try {
      final live = await ref.read(gabungRepositoryProvider).ambilLive(data.kode);
      final lama = data.live;
      if (live?.sesi == lama?.sesi && live?.ronde == lama?.ronde && live?.status == lama?.status) return;
      state = AsyncData(data.salin(live: live));
    } catch (_) {}
  }
}

final grupSayaProvider = AsyncNotifierProvider<GrupSaya, DataGrupSaya?>(GrupSaya.new);
