// Aplikasi versi anggota: lihat status iuran, kas dipakai buat apa, dan profil.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../perkenalan/ui/cara_pakai_page.dart';

import '../../../core/format/rupiah.dart';
import '../../../core/format/tanggal.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/avatar_anggota.dart';
import '../../../core/widgets/chip_status.dart';
import '../../../core/widgets/kartu_tebal.dart';
import '../../../core/widgets/kosong.dart';
import '../../../core/widgets/tombol_tema.dart';
import '../../arisan/domain/arisan.dart';
import '../../arisan/domain/jadwal.dart';
import '../../arisan/domain/kocok_live.dart';
import '../../arisan/ui/kocok_page.dart';
import '../../avatar/ui/editor_avatar_page.dart';
import '../../grup/ui/pilih_grup.dart';
import '../../grup_online/domain/pengajuan.dart';
import '../data/gabung_repository.dart';
import '../data/grup_saya.dart';
import '../domain/ringkasan_grup.dart';
import 'kirim_bayar_sheet.dart';
import 'konfirmasi_admin_page.dart';
import '../../pengaturan/data/pengaturan_repository.dart';
import '../../pengingat/data/pengingat_grup.dart';

class KerangkaAnggota extends ConsumerStatefulWidget {
  const KerangkaAnggota({super.key});

  @override
  ConsumerState<KerangkaAnggota> createState() => _KerangkaAnggotaState();
}

class _KerangkaAnggotaState extends ConsumerState<KerangkaAnggota> {
  int _halaman = 0;
  late final AppLifecycleListener _siklus;
  Timer? _cekLive;
  bool _diDepan = true;
  final _sesiDibuka = <int>{};

  @override
  void initState() {
    super.initState();
    _siklus = AppLifecycleListener(
      onResume: () {
        _diDepan = true;
        ref.read(grupSayaProvider.notifier).segarkan();
      },
      onPause: () => _diDepan = false,
    );
    // Cek siaran kocok arisan live tiap 20 detik selama beranda terbuka (satu kolom saja, hemat kuota).
    _cekLive = Timer.periodic(const Duration(seconds: 20), (_) {
      if (_diDepan && _halaman == 0 && (ModalRoute.of(context)?.isCurrent ?? false)) {
        ref.read(grupSayaProvider.notifier).cekLive();
      }
    });
  }

  @override
  void dispose() {
    _cekLive?.cancel();
    _siklus.dispose();
    super.dispose();
  }

  /// Buka layar tonton otomatis sekali per sesi kocok yang sedang live.
  void _bukaLiveOtomatis(DataGrupSaya? data) {
    final live = data?.live;
    if (data == null || live == null || _sesiDibuka.contains(live.sesi)) return;
    if (!liveBisaDitonton(live, ref.read(gabungRepositoryProvider).jamServer())) return;
    _sesiDibuka.add(live.sesi);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) bukaTontonKocok(context, data);
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(pengingatAnggotaProvider); // notifikasi pengingat bayar
    final async = ref.watch(grupSayaProvider);
    final data = async.value;
    _bukaLiveOtomatis(data);
    Widget isi;
    if (data == null) {
      isi = async.hasError
          ? _Gagal(pesan: '${async.error}', ulang: () => ref.read(grupSayaProvider.notifier).segarkan())
          : const Center(child: CircularProgressIndicator());
    } else {
      isi = IndexedStack(
        index: _halaman,
        children: [_BerandaAnggota(data: data), _KasAnggota(data: data), _ProfilAnggota(data: data)],
      );
    }
    final bisaBayar = data != null && !data.offline && data.saya != null && data.periodeBisaDiajukan.isNotEmpty;
    return Scaffold(
      body: SafeArea(child: isi),
      floatingActionButton: _halaman == 0 && bisaBayar
          ? FloatingActionButton.extended(
              onPressed: () => bukaKirimBayar(context, data),
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('Aku sudah bayar', style: TextStyle(fontFamily: fontTeks, fontWeight: FontWeight.w700)),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _halaman,
        onDestinationSelected: (i) => setState(() => _halaman = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Beranda'),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Kas',
          ),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Saya'),
        ],
      ),
    );
  }
}

/// Live masih berlangsung (menunggu putar atau sedang/baru saja berputar).
bool liveBisaDitonton(KocokLive live, DateTime jamServer) =>
    live.aktifPada(jamServer) && (live.status == StatusLive.tunggu || live.status == StatusLive.putar);

void bukaTontonKocok(BuildContext context, DataGrupSaya data) => Navigator.push(
  context,
  MaterialPageRoute<void>(
    builder: (_) => TontonKocokPage(kode: data.kode, live: data.live!, grup: data.ringkasan.grup, sayaId: data.saya?.id),
  ),
);

/// Banner di beranda anggota: kocok arisan live, atau pemenang arisan terbaru.
class _BannerArisan extends ConsumerWidget {
  const _BannerArisan({required this.data});
  final DataGrupSaya data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final live = data.live;
    if (live != null && liveBisaDitonton(live, ref.read(gabungRepositoryProvider).jamServer())) {
      return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: KartuTebal(
          warna: warnaOranye,
          onTap: () => bukaTontonKocok(context, data),
          child: const Row(
            children: [
              Icon(Icons.casino, color: warnaHitam, size: 34),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Kocok arisan LIVE!',
                      style: TextStyle(color: warnaHitam, fontFamily: fontJudul, fontWeight: FontWeight.w700, fontSize: 18),
                    ),
                    Text('Bendahara lagi siap kocok. Tonton bareng sekarang.', style: TextStyle(color: warnaHitam)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: warnaHitam),
            ],
          ),
        ),
      );
    }
    final kini = ref.read(jamProvider)();
    if (pengingatKocok(data.ringkasan.jadwalKocok, kini) case final pengingat?) {
      return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: KartuTebal(
          warna: warnaUngu,
          child: Row(
            children: [
              const Icon(Icons.event_available, color: warnaHitam, size: 32),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pengingat == PengingatKocok.hariIni ? 'Hari ini kocok arisan!' : 'Besok kocok arisan',
                      style: const TextStyle(color: warnaHitam, fontFamily: fontJudul, fontWeight: FontWeight.w700, fontSize: 18),
                    ),
                    const Text('Jangan lupa setor. Pas dikocok, kamu bisa nonton live di sini.', style: TextStyle(color: warnaHitam)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
    final daftar = data.ringkasan.pemenangArisan;
    if (daftar.isEmpty) return const SizedBox.shrink();
    final p = daftar.first;
    if (kini.difference(p.tanggal).inDays > 14) return const SizedBox.shrink();
    final sayaMenang = p.anggotaId == data.saya?.id;
    final orang = data.ringkasan.cariAnggota(p.anggotaId);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: KartuTebal(
        warna: warnaLime,
        child: Row(
          children: [
            if (orang != null)
              AvatarAnggota(nama: orang.nama, warna: Color(orang.warna), avatar: orang.avatar, ukuran: 46)
            else
              const Icon(Icons.celebration, color: warnaHitam, size: 34),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    sayaMenang ? 'Kamu menang arisan!' : '${p.nama} menang arisan!',
                    style: const TextStyle(color: warnaHitam, fontFamily: fontJudul, fontWeight: FontWeight.w700, fontSize: 18),
                  ),
                  Text(
                    'Putaran ${p.putaran} · ${rupiah(p.nominal)} · ${tanggalPendek(p.tanggal)}',
                    style: const TextStyle(color: warnaHitam),
                  ),
                ],
              ),
            ),
            const Icon(Icons.celebration, color: warnaHitam),
          ],
        ),
      ),
    );
  }
}

/// Daftar yang sudah dapat arisan di putaran terakhir, supaya anggota
/// (termasuk yang baru gabung) tahu siapa saja yang sudah dapat dan berapa.
class _SudahDapatArisan extends StatelessWidget {
  const _SudahDapatArisan({required this.ringkasan, required this.sayaId});
  final RingkasanGrup ringkasan;
  final int? sayaId;

  @override
  Widget build(BuildContext context) {
    final r = ringkasan;
    if (r.pemenangArisan.isEmpty) return const SizedBox.shrink();
    final putaran = r.pemenangArisan.map((p) => p.putaran).reduce((a, b) => a > b ? a : b);
    final daftar = [for (final p in r.pemenangArisan) if (p.putaran == putaran) p]
      ..sort((a, b) => a.tanggal.compareTo(b.tanggal));
    final jumlah = r.jumlahNomorArisan;
    String? catatan(PemenangArisan p) => catatanNomorBerubah(
      nominal: p.nominal,
      iuran: r.iuran,
      jumlahSekarang: jumlah,
      patungan: r.cariAnggota(p.anggotaId)?.bagian == 1,
    );
    final berubah = daftar.any((p) => catatan(p) != null);
    final teks = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(child: Text('Sudah dapat arisan', style: teks.titleLarge)),
            Text('Putaran $putaran · ${daftar.length}/$jumlah', style: TextStyle(color: context.gaya.redup)),
          ],
        ),
        const SizedBox(height: 8),
        KartuTebal(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              for (final (i, p) in daftar.indexed)
                ListTile(
                  leading: Builder(
                    builder: (_) {
                      final o = r.cariAnggota(p.anggotaId);
                      return o == null
                          ? CircleAvatar(child: Text('${i + 1}'))
                          : AvatarAnggota(nama: o.nama, warna: Color(o.warna), avatar: o.avatar, ukuran: 40);
                    },
                  ),
                  title: Text(p.anggotaId == sayaId ? '${p.nama} (kamu)' : p.nama),
                  subtitle: Text(
                    [tanggalPendek(p.tanggal), rupiah(p.nominal), ?catatan(p)].join(' · '),
                  ),
                  trailing: ChipStatus('#${i + 1}', latar: warnaHitam, warnaTeks: warnaLime),
                ),
            ],
          ),
        ),
        if (berubah) ...[
          const SizedBox(height: 6),
          Text(
            'Ada anggota baru, jadi nominal sekarang ${rupiah(r.iuran * jumlah)}. Yang sudah dapat tetap sesuai jumlah nomor waktu dikocok.',
            style: TextStyle(color: context.gaya.redup, fontSize: 12),
          ),
        ],
      ],
    );
  }
}

class _Gagal extends StatelessWidget {
  const _Gagal({required this.pesan, required this.ulang});
  final String pesan;
  final VoidCallback ulang;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off, size: 48),
          const SizedBox(height: 12),
          Text(pesan, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(onPressed: ulang, child: const Text('Coba lagi')),
        ],
      ),
    ),
  );
}

/// Bungkus halaman supaya bisa ditarik ke bawah untuk memuat ulang.
class _Muat extends ConsumerWidget {
  const _Muat({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context, WidgetRef ref) => RefreshIndicator(
    onRefresh: () => ref.read(grupSayaProvider.notifier).segarkan(),
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      children: children,
    ),
  );
}

String _jam(DateTime t) => '${tanggalPendek(t)}, ${t.hour.toString().padLeft(2, '0')}.${t.minute.toString().padLeft(2, '0')}';

class _BerandaAnggota extends StatelessWidget {
  const _BerandaAnggota({required this.data});
  final DataGrupSaya data;

  @override
  Widget build(BuildContext context) {
    final r = data.ringkasan;
    final saya = data.saya;
    final teks = Theme.of(context).textTheme;
    final iniKunci = r.kunciPeriode.isEmpty ? null : r.kunciPeriode.last;
    final menunggu = data.pengajuan.where((p) => p.status == StatusPengajuan.menunggu && p.periode == iniKunci);
    // Sudah diterima admin kedua tapi belum dicatat HP bendahara: anggap lunas.
    final disetujui = data.pengajuan.any((p) => p.status == StatusPengajuan.disetujui && p.periode == iniKunci);
    final lunas = disetujui || (saya != null && saya.iuran.isNotEmpty && saya.iuran.last == true);
    final tunggakan = saya == null ? 0 : saya.iuran.where((v) => v == false).length;

    final (judul, sub, warna) = switch (true) {
      _ when saya == null => (
        'Tunggu sebentar ya',
        'Bendahara perlu membuka aplikasinya dulu supaya namamu masuk daftar. Tarik ke bawah untuk cek lagi.',
        warnaKuning,
      ),
      _ when lunas => ('Kamu sudah lunas ${r.satuan} ini 🎉', 'Makasih udah tertib bayar kas!', warnaLime),
      _ when menunggu.isNotEmpty => ('Menunggu konfirmasi', 'Bendahara sedang cek pembayaranmu.', warnaLangit),
      _ => (
        'Iuran ${r.satuan} ini belum dibayar',
        '${rupiah(r.iuran)} per ${r.satuan}${tunggakan > 1 ? ' · total $tunggakan ${r.satuan} belum lunas' : ''}',
        warnaOranye,
      ),
    };

    return _Muat(
      children: [
        Row(
          children: [
            if (saya != null) ...[
              AvatarAnggota(nama: saya.nama, warna: Color(saya.warna), avatar: saya.avatar, ukuran: 48),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: JudulGrup(sapaan: 'Hai, ${saya?.nama ?? data.akun?.nama ?? 'anggota'}', nama: r.grup),
            ),
            const TombolTema(),
          ],
        ),
        if (data.offline) ...[
          const SizedBox(height: 10),
          const ChipStatus('OFFLINE · DATA TERAKHIR', latar: warnaKuning, warnaTeks: warnaHitam),
        ],
        _BannerArisan(data: data),
        if (data.sayaAdmin2) ...[
          const SizedBox(height: 16),
          KartuTebal(
            padding: EdgeInsets.zero,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              leading: const Icon(Icons.admin_panel_settings_outlined),
              title: const Text('Konfirmasi bayar', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Kamu admin kedua, bantu bendahara cek bukti bayar'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => KonfirmasiAdminPage(data: data))),
            ),
          ),
        ],
        const SizedBox(height: 16),
        KartuTebal(
          warna: warna,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(judul, style: teks.titleLarge?.copyWith(color: warnaHitam, fontFamily: fontJudul, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(sub, style: const TextStyle(color: warnaHitam)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        KartuTebal(
          warna: warnaUngu,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Saldo kas grup', style: TextStyle(color: warnaHitam)),
              Text(
                rupiah(r.saldo),
                style: teks.displaySmall?.copyWith(color: warnaHitam, fontFamily: fontJudul, fontWeight: FontWeight.w700),
              ),
              if (r.target > 0) ...[
                Text('${r.persenTarget}% dari target ${r.namaTarget} ${rupiah(r.target)}', style: const TextStyle(color: warnaHitam)),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: r.persenTarget / 100,
                    minHeight: 12,
                    color: warnaHitam,
                    backgroundColor: Colors.white,
                  ),
                ),
              ],
            ],
          ),
        ),
        _SudahDapatArisan(ringkasan: r, sayaId: saya?.id),
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(child: Text('Iuran ${r.satuan} ini', style: teks.titleLarge)),
            Text(
              '${r.anggota.where((a) => a.iuran.isNotEmpty && a.iuran.last == true).length}/${r.anggota.where((a) => a.iuran.isNotEmpty && a.iuran.last != null).length} lunas',
              style: TextStyle(color: context.gaya.redup),
            ),
          ],
        ),
        const SizedBox(height: 8),
        KartuTebal(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [for (final a in r.anggota) _BarisAnggota(anggota: a, saya: a.id == saya?.id, ringkasan: r)]),
        ),
        const SizedBox(height: 10),
        Text('Diperbarui bendahara ${_jam(r.diperbarui)}', style: TextStyle(color: context.gaya.redup, fontSize: 12)),
      ],
    );
  }
}

class _BarisAnggota extends StatelessWidget {
  const _BarisAnggota({required this.anggota, required this.saya, required this.ringkasan});
  final AnggotaRingkas anggota;
  final bool saya;
  final RingkasanGrup ringkasan;

  @override
  Widget build(BuildContext context) {
    final status = anggota.iuran.isEmpty ? null : anggota.iuran.last;
    return ListTile(
      leading: AvatarAnggota(nama: anggota.nama, warna: Color(anggota.warna), avatar: anggota.avatar),
      title: Text(saya ? '${anggota.nama} (kamu)' : anggota.nama, style: TextStyle(fontWeight: saya ? FontWeight.w700 : null)),
      subtitle: Row(
        children: [
          for (final (i, v) in anggota.iuran.indexed)
            Padding(
              padding: const EdgeInsets.only(right: 4, top: 4),
              child: Tooltip(
                message: ringkasan.labelPeriode.length > i ? ringkasan.labelPeriode[i] : '',
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: v == true ? warnaLime : Colors.transparent,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: v == null ? context.gaya.redup : context.gaya.garis, width: 1.5),
                  ),
                ),
              ),
            ),
        ],
      ),
      trailing: switch (status) {
        true => const ChipStatus('LUNAS', latar: warnaLime, warnaTeks: warnaHitam),
        false => ChipStatus('BELUM', latar: context.gaya.belum, warnaTeks: warnaHitam),
        null => const SizedBox.shrink(),
      },
    );
  }
}

class _KasAnggota extends StatelessWidget {
  const _KasAnggota({required this.data});
  final DataGrupSaya data;

  @override
  Widget build(BuildContext context) {
    final r = data.ringkasan;
    final teks = Theme.of(context).textTheme;
    return _Muat(
      children: [
        Text('Uang kas dipakai buat apa?', style: teks.headlineSmall),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: KartuTebal(
                warna: warnaLangit,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Masuk bulan ini', style: TextStyle(color: warnaHitam, fontSize: 13)),
                    Text(rupiah(r.masukBulanIni), style: teks.titleLarge?.copyWith(color: warnaHitam, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: KartuTebal(
                warna: warnaPink,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Keluar bulan ini', style: TextStyle(color: warnaHitam, fontSize: 13)),
                    Text(rupiah(r.keluarBulanIni), style: teks.titleLarge?.copyWith(color: warnaHitam, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Text('Transaksi terbaru', style: teks.titleLarge),
        const SizedBox(height: 8),
        if (r.transaksi.isEmpty)
          const Kosong(ikon: Icons.receipt_long_outlined, pesan: 'Belum ada transaksi. Catatan kas akan muncul di sini.')
        else
          KartuTebal(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                for (final t in r.transaksi)
                  ListTile(
                    leading: CircleAvatar(
                      backgroundColor: t.masuk ? warnaLime : warnaOranye,
                      foregroundColor: warnaHitam,
                      child: Icon(t.masuk ? Icons.south_west : Icons.north_east, size: 20),
                    ),
                    title: Text(t.catatan.isEmpty ? (t.masuk ? 'Pemasukan' : 'Pengeluaran') : t.catatan),
                    subtitle: Text(tanggalPendek(t.tanggal)),
                    trailing: Text(
                      '${t.masuk ? '+' : '−'}${rupiah(t.nominal)}',
                      style: TextStyle(fontWeight: FontWeight.w700, color: t.masuk ? context.warnaMasuk : context.warnaKeluar),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ProfilAnggota extends ConsumerWidget {
  const _ProfilAnggota({required this.data});
  final DataGrupSaya data;

  Future<void> _ubahAvatar(BuildContext context, WidgetRef ref) async {
    final kode = await bukaEditorAvatar(context, awal: data.akun?.avatar ?? data.saya?.avatar);
    if (kode == null || !context.mounted) return;
    try {
      await ref.read(gabungRepositoryProvider).ubahAvatar(data.kode, kode, ref.read(jamProvider)());
      await ref.read(grupSayaProvider.notifier).segarkan();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Avatar tersimpan. Teman-teman lihat setelah bendahara membuka aplikasinya.')),
        );
      }
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _keluar(BuildContext context, WidgetRef ref) async {
    final yakin = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Keluar dari grup?'),
        content: const Text('Kamu bisa gabung lagi kapan saja pakai link dari bendahara.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Keluar')),
        ],
      ),
    );
    if (yakin != true) return;
    try {
      await ref.read(gabungRepositoryProvider).keluar();
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saya = data.saya;
    final nama = saya?.nama ?? data.akun?.nama ?? 'Anggota';
    final avatar = data.akun?.avatar ?? saya?.avatar;
    final teks = Theme.of(context).textTheme;
    return _Muat(
      children: [
        Center(child: AvatarAnggota(nama: nama, warna: Color(saya?.warna ?? 0xFFC6F432), avatar: avatar, ukuran: 120)),
        const SizedBox(height: 10),
        Center(child: Text(nama, style: teks.headlineSmall)),
        Center(child: Text(data.ringkasan.grup, style: TextStyle(color: context.gaya.redup))),
        const SizedBox(height: 10),
        Center(
          child: OutlinedButton.icon(
            onPressed: data.offline ? null : () => _ubahAvatar(context, ref),
            icon: const Icon(Icons.brush_outlined),
            label: const Text('Ubah avatar'),
          ),
        ),
        const SizedBox(height: 22),
        Text('Riwayat konfirmasi bayar', style: teks.titleLarge),
        const SizedBox(height: 8),
        if (data.pengajuan.isEmpty)
          Text('Belum ada. Tekan "Aku sudah bayar" di Beranda setelah transfer.', style: TextStyle(color: context.gaya.redup))
        else
          KartuTebal(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                for (final p in data.pengajuan)
                  ListTile(
                    title: Text('${rupiah(p.nominal)} · ${_labelPeriode(data.ringkasan, p.periode)}'),
                    subtitle: Text([p.status.label, if (p.alasan.isNotEmpty) p.alasan].join(' · ')),
                    trailing: p.status == StatusPengajuan.menunggu
                        ? IconButton(
                            tooltip: 'Batalkan',
                            icon: const Icon(Icons.close),
                            onPressed: () async {
                              await ref.read(gabungRepositoryProvider).batalkan(data.kode, p.id);
                              await ref.read(grupSayaProvider.notifier).segarkan();
                            },
                          )
                        : Icon(p.status.lolos ? Icons.check_circle : Icons.cancel_outlined),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 22),
        KartuTebal(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: SwitchListTile(
            title: const Text('Pengingat bayar', style: TextStyle(fontWeight: FontWeight.w600)),
            subtitle: const Text('Notifikasi kalau iuranmu belum tercatat'),
            value: ref.watch(pengingatAktifProvider).value ?? true,
            onChanged: (v) => ref.read(pengaturanRepositoryProvider).simpan(kunciPengingat, v ? '1' : '0'),
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => bukaCaraPakai(context),
          icon: const Icon(Icons.play_circle_outline),
          label: const Text('Cara pakai'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => _keluar(context, ref),
          icon: const Icon(Icons.logout),
          label: const Text('Keluar dari grup'),
        ),
      ],
    );
  }
}

String _labelPeriode(RingkasanGrup r, String kunci) {
  final i = r.kunciPeriode.indexOf(kunci);
  return i < 0 ? kunci : r.labelPeriode[i];
}
