import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kasin/core/database/app_database.dart';
import 'package:kasin/features/iuran/domain/periode.dart';
import 'package:kasin/features/laporan/data/laporan_pdf.dart';
import 'package:kasin/features/laporan/domain/laporan.dart';
import 'package:kasin/features/laporan/domain/laporan_csv.dart';

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));
  final anggota = [
    AnggotaData(id: 1, nama: 'Nadia', warna: 0, urutan: 0, sejak: '2026-11-02', dibuatPada: DateTime(2026), bagian: 2),
    AnggotaData(id: 2, nama: 'Raka', warna: 0, urutan: 1, sejak: '2026-12-14', dibuatPada: DateTime(2026), bagian: 2),
  ];
  TransaksiData t(int id, JenisTransaksi j, int n, DateTime tgl, {int? a, String? p, String c = ''}) =>
      TransaksiData(id: id, jenis: j, nominal: n, catatan: c, tanggal: tgl, anggotaId: a, periode: p, dibuatPada: tgl);
  final semua = [
    t(1, JenisTransaksi.pemasukan, 20000, DateTime(2026, 11, 30), a: 1, p: '2026-11-30'),
    t(2, JenisTransaksi.pemasukan, 20000, DateTime(2026, 12, 8), a: 1, p: '2026-12-07', c: 'Iuran Nadia'),
    t(3, JenisTransaksi.pengeluaran, 35000, DateTime(2026, 12, 9), c: 'Spidol'),
  ];

  test('periode dalam bulan', () {
    expect(periodeDalamBulan(DateTime(2026, 12), JenisPeriode.mingguan), [
      '2026-12-07',
      '2026-12-14',
      '2026-12-21',
      '2026-12-28',
    ]);
    expect(periodeDalamBulan(DateTime(2026, 12), JenisPeriode.bulanan), ['2026-12']);
  });

  test('CSV rekap bulanan', () {
    final l = buatLaporan(
      bulan: DateTime(2026, 12),
      jenis: JenisPeriode.mingguan,
      anggota: anggota,
      semua: [...semua, t(4, JenisTransaksi.pengeluaran, 5000, DateTime(2026, 12, 10), c: 'Lem; selotip "besar"')],
      saldoAwal: 100000,
    );
    final csv = buatCsvBulanan(laporan: l, namaGrup: 'Kas XII', jenis: JenisPeriode.mingguan, namaAnggota: {1: 'Nadia'});
    expect(csv.startsWith('﻿'), isTrue);
    final baris = csv.substring(1).split('\r\n');
    expect(baris[0], 'Rekap kas;Kas XII');
    expect(baris[2], 'Saldo awal bulan;120000');
    expect(baris[5], 'Saldo akhir;100000');
    expect(baris[7], 'Tanggal;Jenis;Keterangan;Anggota;Periode iuran;Masuk;Keluar;Saldo');
    expect(baris[8], startsWith('2026-12-08;Pemasukan;Iuran Nadia;Nadia;'));
    expect(baris[8], endsWith(';20000;;140000'));
    expect(baris[10], '2026-12-10;Pengeluaran;"Lem; selotip ""besar""";;;;5000;100000');
    expect(baris[12], startsWith('Anggota;'));
    expect(baris[13], startsWith('Nadia;Lunas;Belum'));
    expect(baris[14], startsWith('Raka;-;Belum'));
    expect(namaFileCsv(DateTime(2026, 12)), 'rekap-kas-2026-12.csv');

    // Nama yang mirip rumus tidak boleh dijalankan Excel.
    final jahat = buatCsvBulanan(
      laporan: l,
      namaGrup: '=1+1',
      jenis: JenisPeriode.mingguan,
      namaAnggota: {1: '=HYPERLINK("http://x")'},
    );
    expect(jahat, contains("Rekap kas;'=1+1"));
    expect(jahat, contains("\"'=HYPERLINK("));
    expect(jahat, isNot(contains(';=')));
  });

  test('laporan Desember', () {
    final l = buatLaporan(
      bulan: DateTime(2026, 12),
      jenis: JenisPeriode.mingguan,
      anggota: anggota,
      semua: semua,
      saldoAwal: 100000,
    );
    expect(l.saldoAwalBulan, 120000);
    expect(l.masuk, 20000);
    expect(l.keluar, 35000);
    expect(l.saldoAkhir, 105000);
    expect(l.transaksi.map((x) => x.id), [2, 3]);
    expect(l.iuran[0].lunas, [true, false, false, false]);
    expect(l.iuran[1].lunas, [null, false, false, false]); // Raka baru gabung 14 Des
  });

  test('PDF laporan terbentuk', () async {
    ByteData f(String n) => ByteData.sublistView(File('assets/fonts/$n.ttf').readAsBytesSync());
    final l = buatLaporan(bulan: DateTime(2026, 12), jenis: JenisPeriode.mingguan, anggota: anggota, semua: semua, saldoAwal: 0);
    final pdf = await buatPdfLaporan(
      laporan: l,
      namaGrup: 'Kas XII IPA 2',
      jenis: JenisPeriode.mingguan,
      font: FontLaporan(biasa: f('Inter-Regular'), tebal: f('Inter-Bold'), judul: f('SpaceGrotesk-Bold')),
      dibuat: DateTime(2026, 12, 12),
    );
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    expect(pdf.length, greaterThan(5000));
  });
}
