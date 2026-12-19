// Tes alur utama: buka aplikasi dengan data contoh, tandai lunas, ganti tema.

import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kasin/app.dart';
import 'package:kasin/core/database/app_database.dart';
import 'package:kasin/core/providers.dart';
import 'package:kasin/features/perkenalan/ui/cara_pakai_page.dart';
import 'package:kasin/features/perkenalan/ui/mulai_page.dart';
import 'package:kasin/features/pengingat/data/notifikasi.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUpAll(() => initializeDateFormatting('id_ID'));
  final kini = DateTime(2026, 12, 12, 13, 30);

  Future<AppDatabase> buka(WidgetTester tester, {bool contoh = true, bool tutorial = false}) async {
    AppDatabase dbBaru() => AppDatabase.untukTes(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    final db = dbBaru();
    addTearDown(db.close);
    // Grup kedua (arisan): satu database memori yang tetap selama tes.
    final dbArisan = dbBaru();
    addTearDown(dbArisan.close);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    // Database berjalan di luar jam palsu tes, jadi ditunggu dengan runAsync.
    await tester.runAsync(() async {
      if (contoh) await isiDataContoh(db, kini);
      if (!tutorial) await db.into(db.pengaturan).insert(PengaturanCompanion.insert(kunci: kunciTutorial, nilai: '1'));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            jamProvider.overrideWithValue(() => kini),
            bukaDatabaseProvider.overrideWithValue((_) => _TanpaTutup(dbArisan)),
            notifikasiProvider.overrideWithValue(Notifikasi(aktif: false)),
          ],
          child: const KasinApp(),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
    return db;
  }

  /// Ketuk sesuatu yang menulis ke database, lalu tunggu hasilnya tampil.
  Future<void> ketukLaluTunggu(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
  }

  testWidgets('pengguna baru melihat layar mulai', (tester) async {
    await buka(tester, contoh: false);
    expect(find.text('Kas grup tanpa drama.'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Coba dulu pakai data contoh'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Aku anggota, mau gabung grup'), findsOneWidget);
    expect(find.text('Coba dulu pakai data contoh'), findsOneWidget);
  });

  testWidgets('pengguna baru melihat tutorial sekali, lalu layar mulai', (tester) async {
    final db = await buka(tester, contoh: false, tutorial: true);
    expect(find.text('Cara pakai Kaskuy'), findsOneWidget);
    expect(find.text('Kas grup tanpa drama'), findsOneWidget);
    for (var i = 1; i < langkahTutorial.length; i++) {
      await tester.tap(find.text('Lanjut'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Transparan & seru'), findsOneWidget);
    await ketukLaluTunggu(tester, find.text('Mulai sekarang'));
    expect(find.text('Kas grup tanpa drama.'), findsOneWidget);
    final tersimpan = await tester.runAsync(
      () => (db.select(db.pengaturan)..where((p) => p.kunci.equals(kunciTutorial))).getSingleOrNull(),
    );
    expect(tersimpan?.nilai, '1');
  });

  testWidgets('anggota membuka layar gabung grup dari layar mulai', (tester) async {
    await buka(tester, contoh: false);
    await tester.scrollUntilVisible(find.text('Coba dulu pakai data contoh'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Aku anggota, mau gabung grup'));
    await tester.pumpAndSettle();
    expect(find.text('Gabung grup'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'halo!');
    await tester.tap(find.text('Cari grup'));
    await tester.pumpAndSettle();
    expect(find.textContaining('12 huruf/angka'), findsOneWidget);
  });

  testWidgets('beranda menampilkan saldo, yang belum bayar, dan streak', (tester) async {
    await buka(tester);
    // Saldo awal 1.800.000 + 21 iuran x 20.000 - 125.000
    expect(find.text('Rp2.095.000'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('Streak 3 minggu'), findsOneWidget);
    expect(find.text('KAS AMAN'), findsOneWidget);
  });

  testWidgets('ketuk anggota menandai lunas', (tester) async {
    await buka(tester);
    await tester.tap(find.text('Anggota').last);
    await tester.pumpAndSettle();
    expect(find.text('3/6'), findsOneWidget);
    await ketukLaluTunggu(tester, find.text('Salsa'));
    expect(find.text('4/6'), findsOneWidget);
    expect(find.textContaining('Salsa lunas'), findsOneWidget);
  });

  testWidgets('simpan nomor WA anggota lewat mode atur', (tester) async {
    final db = await buka(tester);
    await tester.tap(find.text('Anggota').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Atur anggota'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ubah nama Salsa'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nomor WhatsApp (opsional)'), '0812-3456-7890');
    await ketukLaluTunggu(tester, find.text('Simpan'));
    final salsa = await tester.runAsync(
      () => (db.select(db.anggota)..where((a) => a.nama.equals('Salsa'))).getSingle(),
    );
    expect(salsa!.nomorWa, '6281234567890');
  });

  testWidgets('anggota keluar disembunyikan dan tidak ditagih lagi', (tester) async {
    await buka(tester);
    await tester.tap(find.text('Anggota').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Atur anggota'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ubah nama Salsa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keluar grup'));
    await tester.pumpAndSettle();
    await ketukLaluTunggu(tester, find.byType(FilledButton).last);
    expect(find.text('3/5'), findsOneWidget);
    expect(find.text('Sudah keluar (1)'), findsOneWidget);
    ScaffoldMessenger.of(tester.element(find.text('Sudah keluar (1)'))).removeCurrentSnackBar();
    await tester.scrollUntilVisible(find.text('Sudah keluar (1)'), 200);
    await tester.drag(find.byType(ListView).first, const Offset(0, -200));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sudah keluar (1)'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Aktifkan lagi'));
    await ketukLaluTunggu(tester, find.text('Aktifkan lagi'));
    expect(find.text('Sudah keluar (1)'), findsNothing);
    await tester.drag(find.byType(ListView).first, const Offset(0, 3000));
    await tester.pumpAndSettle();
    expect(find.text('3/6'), findsOneWidget);
  });

  testWidgets('kartu streak membuka kalender streak', (tester) async {
    await buka(tester);
    await ketukLaluTunggu(tester, find.text('Streak 3 minggu'));
    expect(find.text('Streak kas'), findsOneWidget);
    expect(find.text('3 minggu beruntun'), findsOneWidget);
    expect(find.byIcon(Icons.local_fire_department), findsWidgets);
  });

  testWidgets('tombol tema mengganti ke mode gelap', (tester) async {
    await buka(tester);
    expect(Theme.of(tester.element(find.text('Kas XII IPA 2'))).brightness, Brightness.light);
    await ketukLaluTunggu(tester, find.byTooltip('Ganti ke mode gelap'));
    expect(Theme.of(tester.element(find.text('Kas XII IPA 2'))).brightness, Brightness.dark);
  });

  testWidgets('menu Lainnya membuka info paket', (tester) async {
    await buka(tester);
    await tester.tap(find.text('Lainnya').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Paket Kaskuy'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Paket Kaskuy'));
    await tester.pumpAndSettle();
    expect(find.text('Gratis'), findsOneWidget);
    expect(find.text('DIPAKAI SEKARANG'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Organisasi / Kantor'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Rp35.000–49.000/bulan'), findsOneWidget);
    expect(find.text('SEGERA HADIR'), findsWidgets);
  });

  testWidgets('beranda mengingatkan backup kalau data cuma ada di HP', (tester) async {
    await buka(tester);
    for (var i = 0; i < 20 && find.text('Data kas cuma ada di HP ini').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.scrollUntilVisible(find.text('Data kas cuma ada di HP ini'), 200, scrollable: find.byType(Scrollable).first);
    await ketukLaluTunggu(tester, find.text('Nanti'));
    expect(find.text('Data kas cuma ada di HP ini'), findsNothing);
  });

  testWidgets('kocok arisan lalu simpan pemenang', (tester) async {
    await buka(tester);
    await tester.tap(find.text('Lainnya').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Arisan'));
    await tester.pumpAndSettle();
    expect(find.text('2/6 DAPAT'), findsOneWidget);
    await ketukLaluTunggu(tester, find.text('Kocok pemenang'));
    // Data contoh: 3 anggota belum setor minggu ini, jadi muncul konfirmasi.
    expect(find.text('Masih ada yang belum setor'), findsOneWidget);
    await ketukLaluTunggu(tester, find.text('Tetap kocok'));
    expect(find.text('Siapa yang beruntung?'), findsOneWidget);
    await tester.tap(find.text('Putar sekarang!'));
    for (var i = 0; i < 60 && find.text('Selamat!').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(find.text('Selamat!'), findsOneWidget);
    await ketukLaluTunggu(tester, find.text('Simpan'));
    expect(find.text('3/6 DAPAT'), findsOneWidget);
  });

  testWidgets('pindah ke grup arisan, isi contoh, lalu kembali ke grup kas', (tester) async {
    await buka(tester);
    // Daftar grup dibaca dari database (di luar jam palsu), jadi tunggu dengan runAsync.
    Future<void> bukaSheet(Finder f) async {
      await tester.tap(f);
      for (var i = 0; i < 30 && find.text('Grup kamu').evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      }
      for (var i = 0; i < 30 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
    }

    await bukaSheet(find.text('Kas XII IPA 2'));
    expect(find.text('Grup kamu'), findsOneWidget);
    expect(find.text('Tambah grup lagi'), findsOneWidget);
    await ketukLaluTunggu(tester, find.text('Bikin grup arisan'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(find.text('Arisan tanpa ribet.'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Coba dulu pakai data contoh'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Coba dulu pakai data contoh'));
    for (var i = 0; i < 40 && find.text('Halo, bendahara').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
    expect(find.text('Arisan Keluarga Besar'), findsOneWidget);
    await ketukLaluTunggu(tester, find.text('Arisan').last);
    // 7 anggota: 1 dobel + 4 biasa + 2 patungan = 7 nomor, 2 sudah keluar.
    expect(find.text('2/7 DAPAT'), findsOneWidget);
    expect(find.text('Jadwal kocok: tiap tanggal 5'), findsOneWidget);
    expect(find.text('Setoran Desember 2026: 5/7 lunas'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Mbak Rina & Dodi'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Mbak Rina & Dodi'), findsOneWidget);

    await tester.tap(find.text('Beranda'));
    await tester.pumpAndSettle();
    await bukaSheet(find.text('Arisan Keluarga Besar'));
    await ketukLaluTunggu(tester, find.text('Kas XII IPA 2'));
    expect(find.text('Kas XII IPA 2'), findsOneWidget);
    expect(find.text('Rekap'), findsOneWidget);
  });
}

/// Database grup arisan dipakai ulang saat pindah grup; jangan ditutup provider.
class _TanpaTutup extends AppDatabase {
  _TanpaTutup(AppDatabase asli) : super.untukTes(DatabaseConnection(asli.executor, closeStreamsSynchronously: true));
  @override
  Future<void> close() async {}
}
