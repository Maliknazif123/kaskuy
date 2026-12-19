// Beranda: total kas, target, yang belum bayar, streak, dan aktivitas terbaru.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/rupiah.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../grup/ui/pilih_grup.dart';
import '../../arisan/domain/jadwal.dart';
import '../../arisan/ui/arisan_page.dart';
import '../../../core/widgets/chip_status.dart';
import '../../../core/widgets/kartu_tebal.dart';
import '../../../core/widgets/kosong.dart';
import '../../../core/widgets/tombol_tema.dart';
import '../../anggota/data/anggota_repository.dart';
import '../../cadangan/ui/kartu_saran_backup.dart';
import '../../grup_online/data/sinkron_grup.dart';
import '../../grup_online/ui/konfirmasi_page.dart';
import '../../iuran/domain/periode.dart';
import '../../pengaturan/data/pengaturan_repository.dart';
import '../../transaksi/data/transaksi_repository.dart';
import '../../transaksi/ui/baris_transaksi.dart';
import '../../transaksi/ui/riwayat_page.dart';
import '../domain/statistik.dart';
import 'streak_page.dart';

class BerandaPage extends ConsumerWidget {
  const BerandaPage({super.key, required this.keAnggota, required this.keRekap});

  final VoidCallback keAnggota;
  final VoidCallback keRekap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final grup = ref.watch(grupProvider).value;
    final semua = ref.watch(transaksiProvider).value ?? const [];
    final anggota = ref.watch(anggotaProvider).value ?? const [];
    if (grup == null) return const SizedBox.shrink();
    final sekarang = ref.watch(jamProvider)();
    final kunci = kunciPeriode(sekarang, grup.periode);
    final saldo = hitungSaldo(semua, saldoAwal: grup.saldoAwal);
    final belum = belumBayar(anggota, semua, kunci);
    final streak = hitungStreak(anggota, semua, grup.periode, sekarang);
    final persen = persenTarget(saldo, grup.target);
    final teks = Theme.of(context).textTheme;
    final menunggu = ref.watch(sinkronGrupProvider).menunggu.length;

    final (status, latarStatus, teksStatus) = saldo < 0
        ? ('MINUS', warnaOranye, warnaHitam)
        : anggota.isNotEmpty && belum.isEmpty
        ? ('SEMUA LUNAS', warnaHitam, warnaLime)
        : ('KAS AMAN', warnaHitam, warnaLime);

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
          children: [
            Row(
              children: [
                Expanded(child: JudulGrup(sapaan: 'Halo, bendahara', nama: grup.nama)),
                const TombolTema(),
              ],
            ),
            if (pengingatKocok(ref.watch(jadwalKocokProvider).value, ref.watch(jamProvider)()) case final p?) ...[
              const SizedBox(height: 16),
              KartuTebal(
                warna: warnaUngu,
                onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const ArisanPage())),
                child: Row(
                  children: [
                    const Icon(Icons.casino, color: warnaHitam, size: 30),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p == PengingatKocok.hariIni ? 'Hari ini jadwal kocok arisan!' : 'Besok jadwal kocok arisan',
                            style: const TextStyle(color: warnaHitam, fontWeight: FontWeight.w700, fontSize: 16),
                          ),
                          const Text('Cek setoran dulu, terus kocok live bareng anggota.', style: TextStyle(color: warnaHitam)),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: warnaHitam),
                  ],
                ),
              ),
            ],
            if (menunggu > 0) ...[
              const SizedBox(height: 16),
              KartuTebal(
                warna: warnaKuning,
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const KonfirmasiPage())),
                child: Row(
                  children: [
                    const Icon(Icons.notifications_active_outlined, color: warnaHitam),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '$menunggu pembayaran menunggu konfirmasi',
                        style: const TextStyle(color: warnaHitam, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: warnaHitam),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            KartuTebal(
              warna: warnaLime,
              onTap: keRekap,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('Total kas', style: TextStyle(color: warnaHitam, fontWeight: FontWeight.w600)),
                      ),
                      ChipStatus(status, latar: latarStatus, warnaTeks: teksStatus),
                      const SizedBox(width: 4),
                      const Icon(Icons.chevron_right, color: warnaHitam),
                    ],
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(rupiah(saldo), style: teks.displaySmall?.copyWith(color: warnaHitam)),
                  ),
                  if (grup.target > 0) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Target: ${grup.namaTarget.isEmpty ? 'target kas' : grup.namaTarget}',
                            style: const TextStyle(color: warnaHitam, fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ),
                        Text(
                          '$persen% dari ${rupiah(grup.target)}',
                          style: const TextStyle(color: warnaHitam, fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    BilahProgres(persen: persen),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: KartuTebal(
                      warna: warnaUngu,
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${belum.length}', style: teks.headlineLarge?.copyWith(color: warnaHitam)),
                          const SizedBox(height: 4),
                          Text(
                            anggota.isEmpty
                                ? 'belum ada anggota'
                                : belum.isEmpty
                                ? 'semua udah bayar ${grup.periode.satuan} ini'
                                : 'orang belum bayar ${grup.periode.satuan} ini',
                            style: const TextStyle(color: warnaHitam, fontWeight: FontWeight.w600, fontSize: 13),
                          ),
                          const Spacer(),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: keAnggota,
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 46),
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                backgroundColor: warnaHitam,
                                foregroundColor: Colors.white,
                                textStyle: const TextStyle(fontFamily: fontTeks, fontWeight: FontWeight.w700, fontSize: 14),
                              ),
                              child: Text(belum.isEmpty ? 'Lihat anggota' : 'Tagih sekarang'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: KartuTebal(
                      warna: warnaHitam,
                      warnaBayangan: warnaOranye,
                      padding: const EdgeInsets.all(14),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StreakPage())),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.local_fire_department_outlined, color: warnaOranye, size: 28),
                              Spacer(),
                              Icon(Icons.chevron_right, color: Colors.white),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Streak $streak ${grup.periode.satuan}',
                            style: teks.titleLarge?.copyWith(color: Colors.white),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            streak > 0
                                ? 'Berturut-turut semua anggota lunas. Pertahankan!'
                                : 'Lunasin semua anggota buat mulai streak.',
                            style: const TextStyle(color: Color(0xFFCFCFCF), fontSize: 12, height: 1.35),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const KartuSaranBackup(),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(child: Text('Yang barusan terjadi', style: teks.titleLarge)),
                TextButton(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RiwayatPage())),
                  child: const Text('Lihat semua'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (semua.isEmpty)
              const Kosong(pesan: 'Belum ada transaksi. Tekan tombol + buat mencatat.', ikon: Icons.receipt_long_outlined)
            else
              for (final t in semua.take(6))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: BarisTransaksi(transaksi: t, anggota: anggota, jenisPeriode: grup.periode),
                ),
            const SizedBox(height: 8),
            Center(
              child: TextButton.icon(
                onPressed: keRekap,
                icon: const Icon(Icons.auto_awesome_outlined),
                label: const Text('Lihat Kas Wrapped bulan ini'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bilah progres hitam dengan garis tebal.
class BilahProgres extends StatelessWidget {
  const BilahProgres({super.key, required this.persen, this.tinggi = 14});

  final int persen;
  final double tinggi;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: tinggi,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: warnaHitam, width: 2),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(99),
        child: Align(
          alignment: Alignment.centerLeft,
          child: AnimatedFractionallySizedBox(
            duration: const Duration(milliseconds: 400),
            widthFactor: persen / 100,
            heightFactor: 1,
            child: const ColoredBox(color: warnaHitam),
          ),
        ),
      ),
    );
  }
}
