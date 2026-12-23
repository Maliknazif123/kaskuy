// Menu laporan, ekspor, dan backup di halaman Lainnya.

import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/bagikan.dart';
import '../../../core/format/tanggal.dart';
import '../../../core/providers.dart';
import '../../../core/widgets/kartu_tebal.dart';
import '../../anggota/data/anggota_repository.dart';
import '../../laporan/data/laporan_pdf.dart';
import '../../laporan/domain/laporan.dart';
import '../../laporan/domain/laporan_csv.dart';
import '../../pengaturan/data/pengaturan_repository.dart';
import '../../transaksi/data/transaksi_repository.dart';
import '../../grup/ui/pilih_grup.dart';
import '../data/cadangan_repository.dart';
import '../domain/saran_backup.dart';
import 'pulihkan_online.dart';

class MenuData extends ConsumerWidget {
  const MenuData({super.key});

  void _pesan(BuildContext context, String teks) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(teks)));
  }

  Future<void> _laporanPdf(BuildContext context, WidgetRef ref) async {
    final sekarang = ref.read(jamProvider)();
    final bulan = await _pilihBulan(context, sekarang);
    if (bulan == null || !context.mounted) return;
    try {
      final grup = ref.read(grupProvider).value!;
      final semua = await ref.read(transaksiRepositoryProvider).pantauSemua().first;
      final anggota = await ref.read(anggotaRepositoryProvider).pantauSemua().first;
      final laporan = buatLaporan(
        bulan: bulan,
        jenis: grup.periode,
        anggota: anggota,
        semua: semua,
        saldoAwal: grup.saldoAwal,
      );
      final font = FontLaporan(
        biasa: await rootBundle.load('assets/fonts/Inter-Regular.ttf'),
        tebal: await rootBundle.load('assets/fonts/Inter-Bold.ttf'),
        judul: await rootBundle.load('assets/fonts/SpaceGrotesk-Bold.ttf'),
      );
      final isi = await buatPdfLaporan(
        laporan: laporan,
        namaGrup: grup.nama,
        jenis: grup.periode,
        font: font,
        dibuat: sekarang,
      );
      final nama = 'laporan-kas-${DateFormat('yyyy-MM').format(bulan)}.pdf';
      if (!context.mounted) return;
      await bagikan(
        context,
        berkas: [XFile.fromData(isi, mimeType: 'application/pdf', name: nama)],
        namaBerkas: [nama],
        teks: 'Laporan kas ${grup.nama} ${namaBulan(bulan)}',
      );
    } catch (e) {
      if (context.mounted) _pesan(context, 'Gagal membuat laporan: $e');
    }
  }

  Future<DateTime?> _pilihBulan(BuildContext context, DateTime sekarang) {
    final pilihan = [for (var i = 0; i < 12; i++) DateTime(sekarang.year, sekarang.month - i)];
    return showModalBottomSheet<DateTime>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('Laporan bulan apa?', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
            ),
            for (final b in pilihan) ListTile(title: Text(namaBulan(b)), onTap: () => Navigator.pop(context, b)),
          ],
        ),
      ),
    );
  }

  Future<void> _csv(BuildContext context, WidgetRef ref) async {
    final bulan = await _pilihBulan(context, ref.read(jamProvider)());
    if (bulan == null || !context.mounted) return;
    try {
      final grup = ref.read(grupProvider).value!;
      final semua = await ref.read(transaksiRepositoryProvider).pantauSemua().first;
      final anggota = await ref.read(anggotaRepositoryProvider).pantauSemua().first;
      final laporan = buatLaporan(
        bulan: bulan,
        jenis: grup.periode,
        anggota: anggota,
        semua: semua,
        saldoAwal: grup.saldoAwal,
      );
      final isi = buatCsvBulanan(
        laporan: laporan,
        namaGrup: grup.nama,
        jenis: grup.periode,
        namaAnggota: {for (final a in anggota) a.id: a.nama},
      );
      final nama = namaFileCsv(bulan);
      if (!context.mounted) return;
      await bagikan(
        context,
        berkas: [XFile.fromData(utf8.encode(isi), mimeType: 'text/csv', name: nama)],
        namaBerkas: [nama],
        teks: 'Rekap kas ${grup.nama} ${namaBulan(bulan)}',
      );
    } catch (e) {
      if (context.mounted) _pesan(context, 'Gagal membuat CSV: $e');
    }
  }

  Future<void> _excel(BuildContext context, WidgetRef ref) async {
    try {
      final grup = ref.read(grupProvider).value!;
      final isi = await ref
          .read(cadanganRepositoryProvider)
          .eksporExcel(jenis: grup.periode, saldoAwal: grup.saldoAwal, namaGrup: grup.nama);
      final hasil = await FilePicker.saveFile(
        fileName: CadanganRepository.namaFileExcel(ref.read(jamProvider)()),
        bytes: isi,
        dialogTitle: 'Simpan file Excel',
      );
      if (hasil != null && context.mounted) _pesan(context, 'File Excel tersimpan');
    } catch (e) {
      if (context.mounted) _pesan(context, 'Gagal ekspor: $e');
    }
  }

  Future<void> _pulihkan(BuildContext context, WidgetRef ref) async {
    final yakin = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Pulihkan dari backup?'),
        content: const Text(
          'Data grup yang ada di file backup akan DIGANTI dengan isi file itu. Kalau ragu, buat backup sekarang dulu.\n\n'
          'Pindah HP dan grupnya online? Pakai "Pulihkan dari backup online" dengan kode pemulihan, '
          'karena file backup tidak menyambungkan grup online.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Pilih file')),
        ],
      ),
    );
    if (yakin != true) return;
    try {
      final file = await FilePicker.pickFiles(dialogTitle: 'Pilih file backup Kaskuy');
      if (file.isEmpty) return;
      final isi = await file.first.xFile.readAsBytes();
      final data = CadanganRepository.bacaBackup(isi);
      if (data.keys.single == '') {
        // Backup lama (satu grup): pulihkan ke grup yang sedang dibuka.
        await CadanganRepository.pulihkanGrup(ref.read(dbAktifProvider), data.values.single);
      } else {
        await denganSemuaGrup(ref, (grup) async {
          for (final e in data.entries) {
            final db = grup[e.key];
            if (db != null) await CadanganRepository.pulihkanGrup(db, e.value);
          }
        });
      }
      if (context.mounted) {
        _pesan(context, data.length > 1 ? 'Data ${data.length} grup berhasil dipulihkan' : 'Data berhasil dipulihkan');
      }
    } on FormatException catch (e) {
      if (context.mounted) _pesan(context, e.message);
    } catch (e) {
      if (context.mounted) _pesan(context, 'Gagal memulihkan: $e');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget baris(IconData ikon, String judul, String sub, VoidCallback aksi) => ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: Icon(ikon),
      title: Text(judul, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(sub),
      onTap: aksi,
    );
    return KartuTebal(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          baris(
            Icons.picture_as_pdf_outlined,
            'Laporan PDF untuk anggota',
            'Kirim ke grup WA biar transparan',
            () => _laporanPdf(context, ref),
          ),
          const Divider(indent: 16, endIndent: 16),
          baris(
            Icons.grid_on_outlined,
            'Rekap bulanan (CSV)',
            'Satu bulan, bisa dibuka di Excel atau Sheets',
            () => _csv(context, ref),
          ),
          const Divider(indent: 16, endIndent: 16),
          baris(
            Icons.table_view_outlined,
            'Ekspor ke Excel',
            'Buat lapor ke wali kelas atau pengurus',
            () => _excel(context, ref),
          ),
          const Divider(indent: 16, endIndent: 16),
          baris(Icons.backup_outlined, 'Buat backup', 'Grup kas + arisan dalam satu file', () => buatBackupFile(context, ref)),
          const Divider(indent: 16, endIndent: 16),
          baris(
            Icons.settings_backup_restore,
            'Pulihkan dari backup',
            'Pakai file backup dari HP lama',
            () => _pulihkan(context, ref),
          ),
          const Divider(indent: 16, endIndent: 16),
          baris(
            Icons.cloud_download_outlined,
            'Pulihkan dari backup online',
            'Pakai kode pemulihan grup online',
            () => bukaPulihkanOnline(context, ref),
          ),
        ],
      ),
    );
  }
}

/// Simpan backup semua grup ke file (dipakai menu Lainnya dan pengingat backup di Beranda).
Future<void> buatBackupFile(BuildContext context, WidgetRef ref) async {
  try {
    final sekarang = ref.read(jamProvider)();
    // Satu file berisi semua grup yang dipakai (kas dan arisan).
    final isi = await denganSemuaGrup(ref, (grup) async {
      final terpakai = {
        for (final e in grup.entries)
          if (e.key == slotKas || await slotTerpakai(e.value)) e.key: e.value,
      };
      return CadanganRepository.buatBackupSemua(terpakai, sekarang);
    });
    final hasil = await FilePicker.saveFile(
      fileName: CadanganRepository.namaFileBackup(sekarang),
      bytes: isi,
      dialogTitle: 'Simpan backup',
    );
    if (hasil != null) {
      // Dicatat di tiap grup supaya pengingat backup di Beranda hilang.
      await denganSemuaGrup(ref, (grup) async {
        for (final e in grup.entries) {
          if (e.key == slotKas || await slotTerpakai(e.value)) {
            await PengaturanRepository(e.value).simpan(kunciBackupTerakhir, sekarang.toIso8601String());
          }
        }
      });
    }
    if (hasil != null && context.mounted) {
      _pesanSnack(context, 'Backup tersimpan. Salin juga ke Google Drive supaya lebih aman.');
    }
  } catch (e) {
    if (context.mounted) _pesanSnack(context, 'Gagal membuat backup: $e');
  }
}

void _pesanSnack(BuildContext context, String teks) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(teks)));
}
