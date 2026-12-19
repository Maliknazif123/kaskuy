// Menjadwalkan ulang notifikasi pengingat setiap data grup berubah.
// Bendahara: siapa yang belum bayar, periode baru, jadwal kocok arisan.
// Anggota: iuranku yang belum tercatat, periode baru.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../anggota/data/anggota_repository.dart';
import '../../arisan/domain/jadwal.dart';
import '../../beranda/domain/statistik.dart';
import '../../gabung/data/grup_saya.dart';
import '../../grup_online/domain/pengajuan.dart';
import '../../iuran/domain/periode.dart';
import '../../pengaturan/data/pengaturan_repository.dart';
import '../../transaksi/data/transaksi_repository.dart';
import '../domain/rencana_pengingat.dart';
import 'notifikasi.dart';

/// Disimpan per grup: '0' = pengingat dimatikan.
const kunciPengingat = 'pengingat';

final pengingatAktifProvider = StreamProvider<bool>(
  (ref) => ref.watch(pengaturanRepositoryProvider).pantau(kunciPengingat).map((v) => v != '0'),
);

/// Nomor awal id notifikasi untuk grup yang sedang dibuka.
int _dasar(Ref ref) => (ref.read(slotAktifProvider).value ?? slotKas) == slotKas ? 100 : 200;

abstract class _PengingatDasar extends Notifier<void> {
  Future<void> _antrian = Future.value();
  String? _terakhir;
  static bool _izinDiminta = false;

  List<RencanaPengingat>? rencana();

  void jadwalkanUlang() {
    _antrian = _antrian.then((_) => _jalankan()).catchError((_) {});
  }

  Future<void> _jalankan() async {
    final notif = ref.read(notifikasiProvider);
    final dasar = _dasar(ref);
    final aktif = ref.read(pengingatAktifProvider);
    if (!aktif.hasValue) return;
    if (!aktif.value!) {
      _terakhir = null;
      await notif.batal(dasar);
      return;
    }
    final r = rencana();
    if (r == null) return;
    final kunci = '$dasar $r';
    if (kunci == _terakhir) return;
    _terakhir = kunci;
    // Minta izin sekali tiap aplikasi dibuka; Android sendiri berhenti bertanya kalau ditolak.
    if (r.isNotEmpty && !_izinDiminta) {
      _izinDiminta = true;
      await notif.mintaIzin();
    }
    await notif.jadwalkan(dasar, r);
  }
}

class PengingatBendahara extends _PengingatDasar {
  @override
  void build() {
    void ubah(Object? _, Object? _) => jadwalkanUlang();
    ref.listen(transaksiProvider, ubah, fireImmediately: true);
    ref.listen(anggotaProvider, ubah);
    ref.listen(grupProvider, ubah);
    ref.listen(jadwalKocokProvider, ubah);
    ref.listen(pengingatAktifProvider, ubah);
  }

  @override
  List<RencanaPengingat>? rencana() {
    final grup = ref.read(grupProvider).value;
    final anggota = ref.read(anggotaProvider).value;
    final semua = ref.read(transaksiProvider).value;
    if (grup == null || anggota == null || semua == null) return null;
    final sekarang = ref.read(jamProvider)();
    return rencanaBendahara(
      grup: grup.nama,
      jenis: grup.periode,
      belumBayar: belumBayar(anggota, semua, kunciPeriode(sekarang, grup.periode)).length,
      sekarang: sekarang,
      tanggalKocok: ref.read(jadwalKocokProvider).value,
    );
  }
}

class PengingatAnggota extends _PengingatDasar {
  @override
  void build() {
    void ubah(Object? _, Object? _) => jadwalkanUlang();
    ref.listen(grupSayaProvider, ubah, fireImmediately: true);
    ref.listen(pengingatAktifProvider, ubah);
  }

  @override
  List<RencanaPengingat>? rencana() {
    final data = ref.read(grupSayaProvider).value;
    final r = data?.ringkasan;
    if (data == null || r == null || data.offline || r.kunciPeriode.isEmpty) return null;
    final saya = data.saya;
    if (saya == null) return const [];
    final jenis = JenisPeriode.dariNama(r.periode);
    final ini = r.kunciPeriode.last;
    final sudah = (saya.iuran.isNotEmpty && saya.iuran.last != false) ||
        data.pengajuan.any((p) => p.periode == ini && p.status != StatusPengajuan.ditolak);
    return rencanaAnggota(
      grup: r.grup,
      satuan: jenis.satuan,
      iuran: r.iuran * saya.bagian ~/ 2,
      sudahBayar: sudah,
      sekarang: ref.read(jamProvider)(),
      awalPeriodeBerikut: awalPeriode(geserPeriode(ini, jenis, 1)),
    );
  }
}

final pengingatBendaharaProvider = NotifierProvider<PengingatBendahara, void>(PengingatBendahara.new);
final pengingatAnggotaProvider = NotifierProvider<PengingatAnggota, void>(PengingatAnggota.new);
