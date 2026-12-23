// Backup & pulihkan seluruh data, serta ekspor ke Excel.
//
// - Backup: file .json berisi semua data. Simpan di Google Drive atau kirim
//   ke diri sendiri supaya data aman kalau HP hilang atau ganti.
// - Excel: laporan yang bisa dibuka di Excel / Google Sheets.

import 'dart:convert';
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/database/app_database.dart';
import '../../../core/format/tanggal.dart';
import '../../../core/online/firebase_rest.dart';
import '../../../core/providers.dart';
import '../../beranda/domain/statistik.dart';
import '../../iuran/domain/periode.dart';
import '../../laporan/domain/laporan.dart';

class CadanganRepository {
  CadanganRepository(this._db);
  final AppDatabase _db;

  static const penanda = 'kasin-backup';
  /// 1 = satu grup, 2 = semua grup (multi-grup).
  static const versiBackup = 2;

  static String _stempel(DateTime t) => DateFormat('yyyyMMdd-HHmm').format(t);
  static String namaFileBackup(DateTime t) => 'kaskuy-backup-${_stempel(t)}.json';
  static String namaFileExcel(DateTime t) => 'kaskuy-${_stempel(t)}.xlsx';

  /// Kunci akun online. Siapa pun yang memegangnya bisa menguasai grup online,
  /// jadi tidak pernah ikut ke file backup (pindah HP pakai kode pemulihan).
  static const _rahasia = {FirebaseRest.kunciRefresh, FirebaseRest.kunciUid};

  /// Pengaturan yang hanya berlaku kalau akun onlinenya ada.
  static const _butuhAkun = {
    'online_kode',
    'online_terakhir',
    'admin2_uid',
    'admin2_nama',
    'cadangan_online_terakhir',
    'pemulihan_disimpan',
  };

  static Map<String, Object?> _tanpaRahasia(Map<String, Object?> grup) => {
    ...grup,
    'pengaturan': [
      for (final p in grup['pengaturan']! as List<Map<String, dynamic>>)
        if (!_rahasia.contains(p['kunci'])) p,
    ],
  };

  /// Isi file backup (JSON) berisi data database ini saja (format versi 1).
  Future<Uint8List> buatBackup(DateTime sekarang) async => _keBytes({
    'aplikasi': penanda,
    'versi': 1,
    'dibuat': sekarang.toIso8601String(),
    ..._tanpaRahasia(await isiGrup(_db)),
  });

  /// Memulihkan file backup ke database ini. Data sekarang akan DIGANTI.
  /// File multi-grup: diambil grup pertama yang ada.
  Future<void> pulihkan(Uint8List isi) async {
    final grup = bacaBackup(isi);
    await pulihkanGrup(_db, grup.values.first);
  }

  static Uint8List _keBytes(Map<String, Object?> isi) =>
      Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent(' ').convert(isi)));

  /// Data satu grup (satu database), termasuk kunci akun online.
  /// Untuk file yang keluar dari HP pakai [buatBackup] atau [buatBackupSemua].
  static Future<Map<String, Object?>> isiGrup(AppDatabase db) async => {
    'pengaturan': [for (final p in await db.select(db.pengaturan).get()) p.toJson()],
    'anggota': [for (final a in await db.select(db.anggota).get()) a.toJson()],
    'transaksi': [for (final t in await db.select(db.transaksi).get()) t.toJson()],
    'undian': [for (final u in await db.select(db.undian).get()) u.toJson()],
  };

  /// Backup semua grup (kas, arisan, ...) dalam satu file (format versi 2).
  static Future<Uint8List> buatBackupSemua(Map<String, AppDatabase> grup, DateTime sekarang) async => _keBytes({
    'aplikasi': penanda,
    'versi': versiBackup,
    'dibuat': sekarang.toIso8601String(),
    'grup': {for (final e in grup.entries) e.key: _tanpaRahasia(await isiGrup(e.value))},
  });

  /// Baca file backup: slot grup → datanya. File versi 1 (satu grup) memakai slot kosong ''.
  /// Melempar [FormatException] kalau file bukan backup Kaskuy.
  static Map<String, Map<String, dynamic>> bacaBackup(Uint8List isi) {
    try {
      final data = jsonDecode(utf8.decode(isi)) as Map<String, dynamic>;
      if (data['aplikasi'] != penanda) throw const FormatException();
      final grup = data['grup'];
      final hasil = grup is Map<String, dynamic>
          ? {for (final e in grup.entries) e.key: e.value as Map<String, dynamic>}
          : {'': data};
      if (hasil.isEmpty) throw const FormatException();
      // Cek isinya bisa dibaca sebelum menghapus apa pun.
      for (final g in hasil.values) {
        _uraikan(g);
      }
      return hasil;
    } catch (_) {
      throw const FormatException('File ini bukan backup Kaskuy');
    }
  }

  static ({List<PengaturanData> p, List<AnggotaData> a, List<TransaksiData> t, List<UndianData> u}) _uraikan(
    Map<String, dynamic> data,
  ) {
    List<Map<String, dynamic>> daftar(String k) => [for (final x in (data[k] as List? ?? const [])) x as Map<String, dynamic>];
    return (
      p: [for (final x in daftar('pengaturan')) PengaturanData.fromJson(x)],
      a: [
        // Backup lama belum punya kolom bagian: anggap satu nomor.
        for (final x in daftar('anggota')) AnggotaData.fromJson({'bagian': 2, ...x}),
      ],
      t: [for (final x in daftar('transaksi')) TransaksiData.fromJson(x)],
      u: [for (final x in daftar('undian')) UndianData.fromJson(x)],
    );
  }

  /// Ganti isi satu database dengan data grup dari backup.
  ///
  /// File backup tidak memuat kunci akun online. Kalau HP ini memang pemegang
  /// grup online yang sama, akunnya dipertahankan. Kalau bukan, grup dipulihkan
  /// tanpa status online (sambungkan lagi dengan kode pemulihan).
  static Future<void> pulihkanGrup(AppDatabase db, Map<String, dynamic> data) async {
    final d = _uraikan(data);
    await db.transaction(() async {
      final lama = {for (final p in await db.select(db.pengaturan).get()) p.kunci: p};
      final baru = {for (final p in d.p) if (p.kunci != 'grup_aktif') p.kunci: p};
      if (!baru.containsKey(FirebaseRest.kunciRefresh)) {
        final kode = baru['online_kode']?.nilai;
        if (kode != null && kode == lama['online_kode']?.nilai) {
          for (final k in _rahasia) {
            if (lama[k] case final p?) baru[k] = p;
          }
        } else {
          baru.removeWhere((k, _) => _butuhAkun.contains(k));
        }
      }
      await db.hapusSemua();
      await db.batch((b) {
        b.insertAll(db.anggota, d.a);
        b.insertAll(db.transaksi, d.t);
        b.insertAll(db.undian, d.u);
        // Tema & grup yang dibuka tidak ikut ditimpa dari HP lama.
        b.insertAllOnConflictUpdate(db.pengaturan, baru.values.toList());
      });
    });
  }

  /// File Excel: lembar Transaksi, Iuran (per anggota per periode), dan Ringkasan.
  Future<Uint8List> eksporExcel({required JenisPeriode jenis, required int saldoAwal, required String namaGrup}) async {
    final anggota = await _db.select(_db.anggota).get();
    final transaksi = await _db.select(_db.transaksi).get()
      ..sort((a, b) => a.tanggal.compareTo(b.tanggal) != 0 ? a.tanggal.compareTo(b.tanggal) : a.id.compareTo(b.id));
    final nama = {for (final a in anggota) a.id: a.nama};
    final excel = Excel.createExcel();
    final bawaan = excel.getDefaultSheet() ?? 'Sheet1';
    final tebal = CellStyle(bold: true);

    void judul(Sheet s, List<String> kolom) {
      s.appendRow([for (final k in kolom) TextCellValue(k)]);
      for (var i = 0; i < kolom.length; i++) {
        s.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: s.maxRows - 1)).cellStyle = tebal;
      }
    }

    // Lembar transaksi
    final st = excel['Transaksi'];
    judul(st, ['Tanggal', 'Jenis', 'Keterangan', 'Anggota', 'Periode iuran', 'Masuk', 'Keluar']);
    for (final t in transaksi) {
      final masuk = t.jenis == JenisTransaksi.pemasukan;
      st.appendRow([
        TextCellValue(DateFormat('yyyy-MM-dd').format(t.tanggal)),
        TextCellValue(masuk ? 'Pemasukan' : 'Pengeluaran'),
        TextCellValue(t.catatan),
        TextCellValue(t.anggotaId == null ? '' : (nama[t.anggotaId] ?? '')),
        TextCellValue(t.periode == null ? '' : labelPeriode(t.periode!, jenis)),
        masuk ? IntCellValue(t.nominal) : null,
        masuk ? null : IntCellValue(t.nominal),
      ]);
    }

    // Lembar iuran: semua periode dari yang paling awal sampai sekarang.
    final si = excel['Iuran'];
    final kunciSemua = {for (final t in transaksi) if (t.periode != null) t.periode!}.toList()..sort();
    judul(si, ['Anggota', for (final k in kunciSemua) labelPeriode(k, jenis), 'Total lunas']);
    final bayar = {for (final t in transaksi) if (t.anggotaId != null && t.periode != null) '${t.anggotaId}|${t.periode}'};
    for (final a in anggota) {
      si.appendRow([
        TextCellValue(a.nama),
        for (final k in kunciSemua)
          if (!wajibPada(a, k))
            TextCellValue('·')
          else if (bayar.contains('${a.id}|$k'))
            TextCellValue('Lunas')
          else
            TextCellValue('Belum'),
        IntCellValue(kunciSemua.where((k) => bayar.contains('${a.id}|$k')).length),
      ]);
    }

    // Lembar ringkasan per bulan
    final sr = excel['Ringkasan'];
    sr.appendRow([TextCellValue('Grup'), TextCellValue(namaGrup)]);
    sr.appendRow([TextCellValue('Saldo awal'), IntCellValue(saldoAwal)]);
    sr.appendRow([]);
    judul(sr, ['Bulan', 'Masuk', 'Keluar', 'Saldo akhir']);
    final bulanSemua = {for (final t in transaksi) DateTime(t.tanggal.year, t.tanggal.month)}.toList()..sort();
    for (final b in bulanSemua) {
      final l = buatLaporan(bulan: b, jenis: jenis, anggota: anggota, semua: transaksi, saldoAwal: saldoAwal);
      sr.appendRow([TextCellValue(namaBulan(b)), IntCellValue(l.masuk), IntCellValue(l.keluar), IntCellValue(l.saldoAkhir)]);
    }

    excel.setDefaultSheet('Ringkasan');
    excel.delete(bawaan);
    return Uint8List.fromList(excel.encode()!);
  }
}

final cadanganRepositoryProvider = Provider((ref) => CadanganRepository(ref.watch(dbAktifProvider)));
