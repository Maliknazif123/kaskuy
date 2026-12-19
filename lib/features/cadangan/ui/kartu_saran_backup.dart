// Pengingat backup di Beranda bendahara, supaya data tidak hilang kalau HP hilang.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/kartu_tebal.dart';
import '../../grup_online/data/grup_online_repository.dart';
import '../../grup_online/ui/grup_online_page.dart';
import '../../pengaturan/data/pengaturan_repository.dart';
import '../../transaksi/data/transaksi_repository.dart';
import '../data/cadangan_online.dart';
import '../domain/saran_backup.dart';
import 'menu_data.dart';

final _backupTerakhirProvider = StreamProvider<DateTime?>(
  (ref) => ref.watch(pengaturanRepositoryProvider).pantau(kunciBackupTerakhir).map((t) => DateTime.tryParse(t ?? '')),
);
final _backupTundaProvider = StreamProvider<DateTime?>(
  (ref) => ref.watch(pengaturanRepositoryProvider).pantau(kunciBackupTunda).map((t) => DateTime.tryParse(t ?? '')),
);

class KartuSaranBackup extends ConsumerWidget {
  const KartuSaranBackup({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kode = ref.watch(kodeGrupProvider);
    final disimpan = ref.watch(pemulihanDisimpanProvider);
    final terakhir = ref.watch(_backupTerakhirProvider);
    final tunda = ref.watch(_backupTundaProvider);
    // Tunggu semua terbaca supaya kartu tidak berkedip muncul-hilang.
    if (!kode.hasValue || !disimpan.hasValue || !terakhir.hasValue || !tunda.hasValue) return const SizedBox.shrink();
    final sekarang = ref.watch(jamProvider)();
    final saran = saranBackup(
      online: kode.value != null,
      kodeDisimpan: disimpan.value!,
      jumlahTransaksi: ref.watch(transaksiProvider).value?.length ?? 0,
      sekarang: sekarang,
      backupTerakhir: terakhir.value,
      tundaSampai: tunda.value,
    );
    if (saran == null) return const SizedBox.shrink();
    final (judul, isi, tombol) = switch (saran) {
      SaranBackup.simpanKode => (
        'Simpan kode pemulihan',
        'Data grup sudah dibackup online. Simpan kodenya (kirim ke WA-mu sendiri) supaya bisa dipulihkan kalau HP hilang.',
        'Simpan kode',
      ),
      SaranBackup.backupFile => (
        'Data kas cuma ada di HP ini',
        'Kalau HP hilang atau rusak, datanya ikut hilang. Buat backup lalu simpan di Google Drive, '
            'atau aktifkan grup online biar dibackup otomatis.',
        'Backup sekarang',
      ),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: KartuTebal(
        warna: warnaKuning,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.shield_outlined, color: warnaHitam),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(judul, style: const TextStyle(color: warnaHitam, fontWeight: FontWeight.w700, fontSize: 16)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(isi, style: const TextStyle(color: warnaHitam, fontSize: 13, height: 1.35)),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      backgroundColor: warnaHitam,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => saran == SaranBackup.simpanKode
                        ? Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GrupOnlinePage()))
                        : buatBackupFile(context, ref),
                    child: Text(tombol),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: warnaHitam),
                  onPressed: () => ref
                      .read(pengaturanRepositoryProvider)
                      .simpan(kunciBackupTunda, sekarang.add(const Duration(days: 7)).toIso8601String()),
                  child: const Text('Nanti'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
