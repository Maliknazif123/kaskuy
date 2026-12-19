// Halaman info paket: Gratis, Premium, dan Organisasi/Kantor.
// Belum ada pembayaran. Paket berbayar diberi label "Segera hadir".

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/chip_status.dart';
import '../../../core/widgets/kartu_tebal.dart';
import '../domain/paket.dart';

/// Warna kartu tiap paket, urut seperti [daftarPaket]. Null = kartu biasa.
const _warnaPaket = <Color?>[null, warnaUngu, warnaOranye];

class PaketPage extends StatelessWidget {
  const PaketPage({super.key});

  @override
  Widget build(BuildContext context) {
    final teks = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Paket Kaskuy')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 32 + MediaQuery.paddingOf(context).bottom),
        children: [
          KartuTebal(
            warna: warnaLime,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Sekarang gratis total!', style: teks.titleLarge?.copyWith(color: warnaHitam)),
                const SizedBox(height: 6),
                const Text(
                  'Semua fitur bisa kamu pakai tanpa bayar. Nanti ada paket Premium dan '
                  'Organisasi/Kantor buat yang butuh lebih banyak grup.',
                  style: TextStyle(color: warnaHitam, height: 1.35),
                ),
              ],
            ),
          ),
          for (var i = 0; i < daftarPaket.length; i++) ...[
            const SizedBox(height: 16),
            _KartuPaket(paket: daftarPaket[i], warna: _warnaPaket[i % _warnaPaket.length]),
          ],
          const SizedBox(height: 16),
          Text(
            'Harga masih bisa berubah sebelum paket berbayar dibuka. '
            'Pembayaran nanti lewat Google Play, dan grup yang sudah kamu buat tetap aman.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: context.gaya.redup),
          ),
        ],
      ),
    );
  }
}

class _KartuPaket extends StatelessWidget {
  const _KartuPaket({required this.paket, this.warna});

  final Paket paket;
  final Color? warna;

  @override
  Widget build(BuildContext context) {
    final teks = Theme.of(context).textTheme;
    // Kartu berwarna cerah selalu pakai teks hitam, kartu biasa ikut tema.
    final tinta = warna == null ? Theme.of(context).colorScheme.onSurface : warnaHitam;
    final redup = warna == null ? context.gaya.redup : warnaHitam.withValues(alpha: 0.7);
    return KartuTebal(
      warna: warna,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(paket.nama, style: teks.headlineSmall?.copyWith(color: tinta))),
              const SizedBox(width: 8),
              paket.segeraHadir
                  ? const ChipStatus('SEGERA HADIR', latar: warnaHitam, warnaTeks: warnaLime)
                  : ChipStatus(
                      'DIPAKAI SEKARANG',
                      latar: context.gelap ? warnaLime : warnaHitam,
                      warnaTeks: context.gelap ? warnaHitam : warnaLime,
                    ),
            ],
          ),
          const SizedBox(height: 4),
          Text(paket.cocokUntuk, style: TextStyle(fontSize: 13, color: redup)),
          const SizedBox(height: 12),
          Text(
            paket.harga,
            style: TextStyle(fontFamily: fontJudul, fontSize: 26, fontWeight: FontWeight.w700, color: tinta),
          ),
          if (paket.hargaLain != null)
            Text(paket.hargaLain!, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tinta)),
          const SizedBox(height: 12),
          for (final f in paket.fitur)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.check_circle, size: 18, color: tinta),
                  const SizedBox(width: 8),
                  Expanded(child: Text(f, style: TextStyle(color: tinta, height: 1.3))),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
