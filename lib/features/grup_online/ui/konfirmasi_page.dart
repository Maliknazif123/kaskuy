// Konfirmasi pembayaran: bendahara cek bukti lalu terima atau tolak.


import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import '../../../core/widgets/kosong.dart';
import '../../anggota/data/anggota_repository.dart';
import '../../iuran/domain/periode.dart';
import '../../pengaturan/data/pengaturan_repository.dart';
import '../data/sinkron_grup.dart';
import '../domain/pengajuan.dart';
import 'kartu_pengajuan.dart';

class KonfirmasiPage extends ConsumerStatefulWidget {
  const KonfirmasiPage({super.key});

  @override
  ConsumerState<KonfirmasiPage> createState() => _KonfirmasiPageState();
}

class _KonfirmasiPageState extends ConsumerState<KonfirmasiPage> {
  final _proses = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(sinkronGrupProvider.notifier).segarkan());
  }

  Future<void> _aksi(Pengajuan p, Future<void> Function() kerja, String pesan) async {
    setState(() => _proses.add(p.id));
    try {
      await kerja();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(pesan)));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _proses.remove(p.id));
    }
  }

  Future<void> _tolak(Pengajuan p, String nama) async {
    final alasan = await tanyaAlasanTolak(context, nama);
    if (alasan == null) return;
    await _aksi(p, () => ref.read(sinkronGrupProvider.notifier).tolak(p, alasan), 'Pembayaran $nama ditolak');
  }

  @override
  Widget build(BuildContext context) {
    final sinkron = ref.watch(sinkronGrupProvider);
    final anggota = {for (final a in ref.watch(anggotaProvider).value ?? const <AnggotaData>[]) a.id: a};
    final jenis = ref.watch(grupProvider).value?.periode ?? JenisPeriode.bulanan;

    return Scaffold(
      appBar: AppBar(title: const Text('Konfirmasi bayar')),
      body: RefreshIndicator(
        onRefresh: () => ref.read(sinkronGrupProvider.notifier).segarkan(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 8, 16, 32 + MediaQuery.paddingOf(context).bottom),
          children: [
            if (sinkron.sibuk && sinkron.menunggu.isEmpty)
              const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
            else if (sinkron.menunggu.isEmpty)
              const Kosong(ikon: Icons.task_alt, pesan: 'Semua sudah dicek. Pengajuan baru dari anggota akan muncul di sini.'),
            for (final p in sinkron.menunggu)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Builder(
                  builder: (context) {
                    final a = anggota[p.anggotaId];
                    final nama = a?.nama ?? 'Anggota';
                    final sibuk = _proses.contains(p.id);
                    return KartuPengajuan(
                      p: p,
                      nama: nama,
                      warna: a?.warna,
                      avatar: a?.avatar,
                      labelPeriode: labelPeriode(p.periode, jenis),
                      sibuk: sibuk,
                      catatanBawah: a == null
                          ? 'Anggota ini sudah dihapus dari daftar.'
                          : p.dariAkun(a.akun)
                          ? null
                          : 'Hati-hati: dikirim dari akun lain, bukan akun $nama yang terhubung. Tanya orangnya dulu.',
                      onTolak: () => _tolak(p, nama),
                      onTerima: a == null
                          ? null
                          : () => _aksi(p, () => ref.read(sinkronGrupProvider.notifier).terima(p), '$nama lunas ✓'),
                    );
                  },
                ),
              ),
            if (sinkron.galat != null) Text(sinkron.galat!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ),
      ),
    );
  }
}
