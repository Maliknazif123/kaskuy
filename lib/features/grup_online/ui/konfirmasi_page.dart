// Konfirmasi: bendahara menyetujui yang minta gabung, dan cek bukti bayar.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import '../../../core/widgets/avatar_anggota.dart';
import '../../../core/widgets/kartu_tebal.dart';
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

  Future<void> _aksi(String id, Future<void> Function() kerja, String pesan) async {
    setState(() => _proses.add(id));
    try {
      await kerja();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(pesan)));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _proses.remove(id));
    }
  }

  Future<void> _tolak(Pengajuan p, String nama) async {
    final alasan = await tanyaAlasanTolak(context, nama);
    if (alasan == null) return;
    await _aksi(p.id, () => ref.read(sinkronGrupProvider.notifier).tolak(p, alasan), 'Pembayaran $nama ditolak');
  }

  @override
  Widget build(BuildContext context) {
    final sinkron = ref.watch(sinkronGrupProvider);
    final anggota = {for (final a in ref.watch(anggotaProvider).value ?? const <AnggotaData>[]) a.id: a};
    final jenis = ref.watch(grupProvider).value?.periode ?? JenisPeriode.bulanan;

    return Scaffold(
      appBar: AppBar(title: const Text('Konfirmasi')),
      body: RefreshIndicator(
        onRefresh: () => ref.read(sinkronGrupProvider.notifier).segarkan(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 8, 16, 32 + MediaQuery.paddingOf(context).bottom),
          children: [
            if (sinkron.permintaan.isNotEmpty) ...[
              Text('Minta gabung', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 4),
              const Text('Pastikan orangnya benar sebelum diterima, misalnya tanya di grup WA.'),
              const SizedBox(height: 10),
              for (final m in sinkron.permintaan)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: _KartuGabung(
                    m: m,
                    sibuk: _proses.contains(m.akun.uid),
                    onTolak: () => _aksi(
                      m.akun.uid,
                      () => ref.read(sinkronGrupProvider.notifier).tolakGabung(m),
                      'Permintaan ${m.nama} ditolak',
                    ),
                    onTerima: () => _aksi(
                      m.akun.uid,
                      () => ref.read(sinkronGrupProvider.notifier).terimaGabung(m),
                      '${m.nama} masuk grup ✓',
                    ),
                  ),
                ),
              const SizedBox(height: 8),
            ],
            if (sinkron.sibuk && sinkron.menunggu.isEmpty)
              const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
            else if (sinkron.menunggu.isEmpty && sinkron.permintaan.isEmpty)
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
                          : 'Hati-hati: akun pengirimnya tidak terhubung ke $nama. Tanya orangnya dulu.',
                      onTolak: () => _tolak(p, nama),
                      onTerima: a == null
                          ? null
                          : () => _aksi(p.id, () => ref.read(sinkronGrupProvider.notifier).terima(p), '$nama lunas ✓'),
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

class _KartuGabung extends StatelessWidget {
  const _KartuGabung({required this.m, required this.sibuk, required this.onTolak, required this.onTerima});
  final PermintaanGabung m;
  final bool sibuk;
  final VoidCallback onTolak;
  final VoidCallback onTerima;

  @override
  Widget build(BuildContext context) => KartuTebal(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            AvatarAnggota(nama: m.nama, warna: Color(m.untuk?.warna ?? 0xFFDDDDDD), avatar: m.akun.avatar, ukuran: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(m.nama, style: Theme.of(context).textTheme.titleMedium),
                  Text(m.untuk == null ? 'Nama baru, belum ada di daftar' : 'Mengaku sebagai ${m.nama} di daftar anggota'),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: OutlinedButton(onPressed: sibuk ? null : onTolak, child: const Text('Tolak'))),
            const SizedBox(width: 8),
            Expanded(child: FilledButton(onPressed: sibuk ? null : onTerima, child: const Text('Terima'))),
          ],
        ),
      ],
    ),
  );
}
