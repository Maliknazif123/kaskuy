// Rekap bulanan dalam format CSV: bisa dibuka di Excel, Google Sheets, atau WPS.

import 'package:intl/intl.dart';

import '../../../core/database/app_database.dart';
import '../../../core/format/tanggal.dart';
import '../../iuran/domain/periode.dart';
import 'laporan.dart';

/// Pemisah kolom titik koma: Excel dengan pengaturan Indonesia memakai ini.
const pemisahCsv = ';';

String _sel(Object? nilai) {
  var s = nilai?.toString() ?? '';
  // Nama atau catatan yang diawali = + - @ dibaca Excel sebagai rumus.
  // Tanda kutip di depan membuatnya tetap teks. Angka tidak diubah.
  if (nilai is String && s != '-' && s.startsWith(RegExp(r'[=+\-@\t\r]'))) s = "'$s";
  if (s.contains(pemisahCsv) || s.contains('"') || s.contains('\n') || s.contains('\r')) {
    return '"${s.replaceAll('"', '""')}"';
  }
  return s;
}

String _baris(List<Object?> kolom) => kolom.map(_sel).join(pemisahCsv);

/// Isi file CSV untuk [laporan]. Diawali BOM supaya huruf terbaca benar di Excel.
String buatCsvBulanan({
  required Laporan laporan,
  required String namaGrup,
  required JenisPeriode jenis,
  required Map<int, String> namaAnggota,
}) {
  final b = <String>[
    _baris(['Rekap kas', namaGrup]),
    _baris(['Bulan', namaBulan(laporan.bulan)]),
    _baris(['Saldo awal bulan', laporan.saldoAwalBulan]),
    _baris(['Total masuk', laporan.masuk]),
    _baris(['Total keluar', laporan.keluar]),
    _baris(['Saldo akhir', laporan.saldoAkhir]),
    '',
    _baris(['Tanggal', 'Jenis', 'Keterangan', 'Anggota', 'Periode iuran', 'Masuk', 'Keluar', 'Saldo']),
  ];
  var saldo = laporan.saldoAwalBulan;
  for (final TransaksiData t in laporan.transaksi) {
    final masuk = t.jenis == JenisTransaksi.pemasukan;
    saldo += masuk ? t.nominal : -t.nominal;
    b.add(
      _baris([
        DateFormat('yyyy-MM-dd').format(t.tanggal),
        masuk ? 'Pemasukan' : 'Pengeluaran',
        t.catatan,
        t.anggotaId == null ? '' : (namaAnggota[t.anggotaId] ?? ''),
        t.periode == null ? '' : labelPeriode(t.periode!, jenis),
        masuk ? t.nominal : '',
        masuk ? '' : t.nominal,
        saldo,
      ]),
    );
  }
  b
    ..add('')
    ..add(_baris(['Anggota', for (final k in laporan.periode) labelPeriode(k, jenis), 'Jumlah lunas']));
  for (final r in laporan.iuran) {
    b.add(
      _baris([
        r.anggota.nama,
        for (final l in r.lunas) l == null ? '-' : (l ? 'Lunas' : 'Belum'),
        r.jumlahLunas,
      ]),
    );
  }
  return '﻿${b.join('\r\n')}\r\n';
}

String namaFileCsv(DateTime bulan) => 'rekap-kas-${DateFormat('yyyy-MM').format(bulan)}.csv';
