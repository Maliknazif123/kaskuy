import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kasin/core/database/app_database.dart';
import 'package:kasin/features/cadangan/data/cadangan_repository.dart';
import 'package:kasin/features/iuran/domain/periode.dart';
import 'package:kasin/features/pengaturan/data/pengaturan_repository.dart';
import 'package:kasin/features/perkenalan/ui/mulai_page.dart';

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));
  final kini = DateTime(2026, 12, 12, 13, 30);

  test('backup lalu pulihkan di HP lain menghasilkan data yang sama', () async {
    final asal = AppDatabase.untukTes(NativeDatabase.memory());
    final baru = AppDatabase.untukTes(NativeDatabase.memory());
    addTearDown(asal.close);
    addTearDown(baru.close);
    await isiDataContoh(asal, kini);
    final isi = await CadanganRepository(asal).buatBackup(kini);
    await CadanganRepository(baru).pulihkan(isi);
    expect(await baru.select(baru.anggota).get(), await asal.select(asal.anggota).get());
    expect(await baru.select(baru.transaksi).get(), await asal.select(asal.transaksi).get());
    expect(await baru.select(baru.undian).get(), await asal.select(asal.undian).get());
    expect(await baru.select(baru.pengaturan).get(), await asal.select(asal.pengaturan).get());
  });

  test('file backup tidak memuat kunci akun online', () async {
    AppDatabase buat() {
      final db = AppDatabase.untukTes(NativeDatabase.memory());
      addTearDown(db.close);
      return db;
    }

    final asal = buat();
    await isiDataContoh(asal, kini);
    final p = PengaturanRepository(asal);
    await p.simpan('online_refresh', 'KUNCI-RAHASIA');
    await p.simpan('online_uid', 'UID-BENDAHARA');
    await p.simpan('online_kode', 'grup12345678');
    for (final isi in [
      await CadanganRepository(asal).buatBackup(kini),
      await CadanganRepository.buatBackupSemua({'kas': asal}, kini),
    ]) {
      expect(utf8.decode(isi), isNot(contains('KUNCI-RAHASIA')));
      expect(utf8.decode(isi), isNot(contains('UID-BENDAHARA')));

      // HP yang sama: tetap tersambung ke grup online.
      await CadanganRepository(asal).pulihkan(isi);
      expect(await p.baca('online_refresh'), 'KUNCI-RAHASIA');
      expect(await p.baca('online_uid'), 'UID-BENDAHARA');
      expect(await p.baca('online_kode'), 'grup12345678');

      // HP lain: datanya pulih, tapi tidak mengaku punya grup online.
      final lain = buat();
      await CadanganRepository(lain).pulihkan(isi);
      expect(await lain.select(lain.transaksi).get(), await asal.select(asal.transaksi).get());
      expect(await PengaturanRepository(lain).baca('online_kode'), isNull);
    }
  });

  test('file lain ditolak dan data lama tetap aman', () async {
    final db = AppDatabase.untukTes(NativeDatabase.memory());
    addTearDown(db.close);
    await isiDataContoh(db, kini);
    final sebelum = await db.select(db.transaksi).get();
    final repo = CadanganRepository(db);
    await expectLater(repo.pulihkan(utf8.encode('bukan json')), throwsA(isA<FormatException>()));
    await expectLater(repo.pulihkan(utf8.encode('{"aplikasi":"lain"}')), throwsA(isA<FormatException>()));
    expect(await db.select(db.transaksi).get(), sebelum);
  });

  test('ekspor Excel berisi lembar Ringkasan, Transaksi, dan Iuran', () async {
    final db = AppDatabase.untukTes(NativeDatabase.memory());
    addTearDown(db.close);
    await isiDataContoh(db, kini);
    final isi = await CadanganRepository(db).eksporExcel(jenis: JenisPeriode.mingguan, saldoAwal: 1800000, namaGrup: 'Kas XII');
    final excel = Excel.decodeBytes(isi);
    expect(excel.tables.keys, containsAll(['Ringkasan', 'Transaksi', 'Iuran']));
    expect(excel.tables.keys, isNot(contains('Sheet1')));
    // 1 baris judul + 21 iuran + 2 pengeluaran
    expect(excel.tables['Transaksi']!.maxRows, 24);
    // 1 baris judul + 6 anggota
    expect(excel.tables['Iuran']!.maxRows, 7);
  });

  test('backup semua grup: kas dan arisan dalam satu file, lalu dipulihkan ke HP baru', () async {
    final kas = AppDatabase.untukTes(NativeDatabase.memory());
    final arisan = AppDatabase.untukTes(NativeDatabase.memory());
    final kasBaru = AppDatabase.untukTes(NativeDatabase.memory());
    final arisanBaru = AppDatabase.untukTes(NativeDatabase.memory());
    for (final db in [kas, arisan, kasBaru, arisanBaru]) {
      addTearDown(db.close);
    }
    await isiDataContoh(kas, kini);
    await isiContohArisan(arisan, kini);
    final isi = await CadanganRepository.buatBackupSemua({'kas': kas, 'arisan': arisan}, kini);
    final data = CadanganRepository.bacaBackup(isi);
    expect(data.keys, ['kas', 'arisan']);
    await CadanganRepository.pulihkanGrup(kasBaru, data['kas']!);
    await CadanganRepository.pulihkanGrup(arisanBaru, data['arisan']!);
    expect(await kasBaru.select(kasBaru.anggota).get(), await kas.select(kas.anggota).get());
    expect(await arisanBaru.select(arisanBaru.anggota).get(), await arisan.select(arisan.anggota).get());
    expect((await arisanBaru.select(arisanBaru.anggota).get()).map((a) => a.bagian), contains(4));
    expect(await arisanBaru.select(arisanBaru.undian).get(), await arisan.select(arisan.undian).get());

    // File backup lama (versi 1, belum ada kolom bagian) tetap bisa dibaca.
    final lama = jsonDecode(utf8.decode(await CadanganRepository(kas).buatBackup(kini))) as Map<String, dynamic>;
    for (final a in lama['anggota'] as List) {
      (a as Map).remove('bagian');
    }
    final dariLama = CadanganRepository.bacaBackup(Uint8List.fromList(utf8.encode(jsonEncode(lama))));
    expect(dariLama.keys, ['']);
  });
}
