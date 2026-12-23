// Membuat gambar tangkapan layar untuk pratinjau desain:
//   flutter test --run-skipped test/tangkapan --update-goldens
@Tags(['tangkapan'])
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kasin/features/pengingat/data/notifikasi.dart';
import 'package:kasin/app.dart';
import 'package:kasin/features/perkenalan/ui/cara_pakai_page.dart';
import 'package:kasin/core/database/app_database.dart';
import 'package:kasin/core/providers.dart';
import 'package:kasin/features/anggota/data/anggota_repository.dart';
import 'package:kasin/features/arisan/data/arisan_repository.dart';
import 'package:kasin/features/arisan/domain/kocok_live.dart';
import 'package:kasin/features/gabung/data/grup_saya.dart';
import 'package:kasin/features/gabung/domain/ringkasan_grup.dart';
import 'package:kasin/features/grup_online/data/sinkron_grup.dart';
import 'package:kasin/features/grup_online/domain/pengajuan.dart';
import 'package:kasin/features/grup_online/domain/ringkasan_online.dart';
import 'package:kasin/features/iuran/domain/periode.dart';
import 'package:kasin/features/pengaturan/data/pengaturan_repository.dart';
import 'package:kasin/features/perkenalan/ui/mulai_page.dart';
import 'package:kasin/features/transaksi/data/transaksi_repository.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _muatFont() async {
  for (final (keluarga, berat) in [
    ('Inter', ['Regular', 'Medium', 'SemiBold', 'Bold']),
    ('SpaceGrotesk', ['Medium', 'Bold']),
  ]) {
    final loader = FontLoader(keluarga);
    for (final w in berat) {
      loader.addFont(Future.value(ByteData.sublistView(File('assets/fonts/$keluarga-$w.ttf').readAsBytesSync())));
    }
    await loader.load();
  }
  final root = Platform.environment['FLUTTER_ROOT'] ?? '/home/user/flutter';
  final ikon = FontLoader('MaterialIcons')
    ..addFont(
      Future.value(
        ByteData.sublistView(File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf').readAsBytesSync()),
      ),
    );
  await ikon.load();
}

/// Bukti transfer contoh: ikon aplikasi (cukup untuk pratinjau).
final _bukti = File('assets/ikon/ikon.png').readAsBytesSync();

class _SinkronPalsu extends SinkronGrup {
  _SinkronPalsu(this.menunggu);
  final List<Pengajuan> menunggu;
  @override
  StatusSinkron build() => StatusSinkron(menunggu: menunggu);
  @override
  Future<void> segarkan() async {}
}

class _GrupSayaPalsu extends GrupSaya {
  _GrupSayaPalsu(this.data);
  final DataGrupSaya data;
  @override
  Future<DataGrupSaya?> build() async => data;
  @override
  Future<void> segarkan() async {}
}

final _aman = Platform.environment['AMAN'] == '1';
final _miring = Platform.environment['MIRING'] == '1';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUpAll(() => initializeDateFormatting('id_ID'));
  final kini = DateTime(2026, 12, 12, 13, 30);

  Future<void> potret(
    WidgetTester tester,
    String berkas, {
    bool gelap = false,
    bool kosong = false,
    bool anggotaMode = false,
    bool online = false,
    bool tutorial = false,
    bool tunggu = true,
    bool arisan = false,
    KocokLive? Function(List<AnggotaData>)? live,
    Future<void> Function(WidgetTester)? aksi,
  }) async {
    await tester.runAsync(_muatFont);
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = true);
    tester.view.physicalSize = const Size(1080, 2340);
    // AMAN=1: simulasi kamera/poni di atas dan garis home di bawah (cek safe area).
    if (_miring) {
      // Layar miring: poni/kamera pindah ke samping kiri.
      tester.view.physicalSize = const Size(2340, 1080);
      tester.view.padding = const FakeViewPadding(left: 162, bottom: 63);
      tester.view.viewPadding = const FakeViewPadding(left: 162, bottom: 63);
    } else if (_aman) {
      tester.view.padding = const FakeViewPadding(top: 162, bottom: 66);
      tester.view.viewPadding = const FakeViewPadding(top: 162, bottom: 66);
    }
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final db = AppDatabase.untukTes(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    addTearDown(db.close);
    await tester.runAsync(() async {
      if (!kosong) await isiDataContoh(db, kini);
      if (gelap) await db.into(db.pengaturan).insert(PengaturanCompanion.insert(kunci: 'tema', nilai: 'dark'));
      if (!tutorial) await db.into(db.pengaturan).insert(PengaturanCompanion.insert(kunci: kunciTutorial, nilai: '1'));
      final dbArisan = AppDatabase.untukTes(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
      addTearDown(dbArisan.close);
      if (arisan) {
        await isiContohArisan(dbArisan, kini);
        await db.into(db.pengaturan).insert(PengaturanCompanion.insert(kunci: kunciSlotAktif, nilai: slotArisan));
      }
      final overrides = [
        notifikasiProvider.overrideWithValue(Notifikasi(aktif: false)),
        databaseProvider.overrideWithValue(db),
        jamProvider.overrideWithValue(() => kini),
        acakProvider.overrideWithValue(Random(7)),
        bukaDatabaseProvider.overrideWithValue((_) => _TanpaTutup(dbArisan)),
      ];
      final anggota = await AnggotaRepository(db).pantauSemua().first;
      Pengajuan aju(String id, int i, String catatan) => Pengajuan(
        id: id,
        uid: 'u$i',
        anggotaId: anggota[i].id,
        periode: kunciPeriode(kini, JenisPeriode.mingguan),
        nominal: 20000,
        catatan: catatan,
        bukti: base64Encode(_bukti),
        status: StatusPengajuan.menunggu,
        dibuat: kini,
      );
      if (online) {
        final p = PengaturanRepository(db);
        await p.simpan('online_kode', 'k7m2xq9pa4tz');
        await p.simpan('online_terakhir', kini.toIso8601String());
        for (final i in [0, 1, 3, 4]) {
          await AnggotaRepository(db).hubungkanAkun(anggota[i].id, 'u$i');
        }
        overrides.add(
          sinkronGrupProvider.overrideWith(
            () => _SinkronPalsu([aju('a', 3, 'Transfer BCA ya kak'), aju('b', 4, 'Titip ke Raka')]),
          ),
        );
      }
      if (anggotaMode) {
        final grup = (await PengaturanRepository(db).pantauGrup().first)!;
        // Salsa sudah disetujui bendahara.
        await AnggotaRepository(db).hubungkanAkun(anggota[3].id, 'u3');
        final ringkasan = RingkasanGrup.dariJson(
          jsonRingkasan(
            buatRingkasanOnline(
              grup: grup,
              anggota: await AnggotaRepository(db).pantauSemua().first,
              semua: await TransaksiRepository(db).pantauSemua().first,
              sekarang: kini,
              undian: await ArisanRepository(db).pantauSemua().first,
            ),
          ),
        );
        await db.into(db.pengaturan).insert(PengaturanCompanion.insert(kunci: 'peran', nilai: 'anggota'));
        final salsa = anggota[3];
        overrides.add(
          grupSayaProvider.overrideWith(
            () => _GrupSayaPalsu(
              DataGrupSaya(
                kode: 'k7m2xq9pa4tz',
                ringkasan: ringkasan,
                akun: AkunAnggota(uid: 'u3', anggotaId: salsa.id, nama: salsa.nama, avatar: salsa.avatar),
                pengajuan: const [],
                live: live?.call(anggota),
              ),
            ),
          ),
        );
      }
      await tester.pumpWidget(ProviderScope(overrides: overrides, child: const KasinApp()));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
    if (aksi != null) {
      await aksi(tester);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      tunggu ? await tester.pumpAndSettle() : await tester.pump();
    }
    await expectLater(find.byType(KasinApp), matchesGoldenFile(_miring ? 'gambar/miring/$berkas.png' : (_aman ? 'gambar/aman/$berkas.png' : 'gambar/$berkas.png')));
  }

  Future<void> Function(WidgetTester) keMenu(String label) => (t) async {
    await t.tap(find.text(label).last);
    await t.pumpAndSettle();
  };

  for (final gelap in [false, true]) {
    final akhiran = gelap ? 'gelap' : 'terang';
    testWidgets('mulai $akhiran', (t) => potret(t, '1-mulai-$akhiran', gelap: gelap, kosong: true));
    for (var n = 0; n < langkahTutorial.length; n++) {
      testWidgets(
        'tutorial ${n + 1} $akhiran',
        (t) => potret(
          t,
          '0-tutorial-${n + 1}-$akhiran',
          gelap: gelap,
          kosong: true,
          tutorial: true,
          aksi: (t) async {
            for (var i = 0; i < n; i++) {
              await t.tap(find.text('Lanjut'));
              await t.pumpAndSettle();
            }
          },
        ),
      );
    }
    testWidgets('beranda $akhiran', (t) => potret(t, '2-beranda-$akhiran', gelap: gelap));
    testWidgets('anggota $akhiran', (t) => potret(t, '3-anggota-$akhiran', gelap: gelap, aksi: keMenu('Anggota')));
    testWidgets('streak $akhiran', (t) => potret(t, '22-streak-$akhiran', gelap: gelap, aksi: (t) async {
      await t.tap(find.textContaining('Streak '));
      await t.pumpAndSettle();
    }));
    testWidgets('rekap $akhiran', (t) => potret(t, '4-rekap-$akhiran', gelap: gelap, aksi: keMenu('Rekap')));
    testWidgets('lainnya $akhiran', (t) => potret(t, '5-lainnya-$akhiran', gelap: gelap, aksi: keMenu('Lainnya')));
    Future<void> kePaket(WidgetTester t) async {
      await keMenu('Lainnya')(t);
      await t.scrollUntilVisible(find.text('Paket Kaskuy'), 200, scrollable: find.byType(Scrollable).first);
      await t.tap(find.text('Paket Kaskuy'));
      await t.pumpAndSettle();
    }
    testWidgets('paket $akhiran', (t) => potret(t, '23-paket-$akhiran', gelap: gelap, aksi: kePaket));
    testWidgets('paket-bawah $akhiran', (t) => potret(t, '23-paket-bawah-$akhiran', gelap: gelap, aksi: (t) async {
      await kePaket(t);
      await t.scrollUntilVisible(find.textContaining('Harga masih bisa berubah'), 300, scrollable: find.byType(Scrollable).first);
      await t.pumpAndSettle();
    }));
    testWidgets(
      'nomor-wa $akhiran',
      (t) => potret(
        t,
        '13-nomor-wa-$akhiran',
        gelap: gelap,
        aksi: (t) async {
          await keMenu('Anggota')(t);
          await t.tap(find.text('Atur anggota'));
          await t.pumpAndSettle();
          await t.tap(find.byTooltip('Ubah nama Salsa'));
          await t.pumpAndSettle();
          await t.enterText(find.widgetWithText(TextField, 'Nomor WhatsApp (opsional)'), '0812 3456 7890');
          await t.pumpAndSettle();
          FocusManager.instance.primaryFocus?.unfocus();
          await t.pumpAndSettle();
        },
      ),
    );
    testWidgets(
      'laporan $akhiran',
      (t) => potret(
        t,
        '14-laporan-$akhiran',
        gelap: gelap,
        aksi: (t) async {
          await keMenu('Lainnya')(t);
          await t.scrollUntilVisible(find.text('Ekspor ke Excel'), 200, scrollable: find.byType(Scrollable).first);
          await t.drag(find.byType(Scrollable).first, const Offset(0, -150));
          await t.pumpAndSettle();
        },
      ),
    );
    testWidgets(
      'arisan $akhiran',
      (t) => potret(
        t,
        '7-arisan-$akhiran',
        gelap: gelap,
        aksi: (t) async {
          await keMenu('Lainnya')(t);
          await t.tap(find.text('Arisan'));
          await t.pumpAndSettle();
        },
      ),
    );
    Future<void> keKocok(WidgetTester t) async {
      await keMenu('Lainnya')(t);
      await t.tap(find.text('Arisan'));
      await t.pumpAndSettle();
      await t.tap(find.text('Kocok pemenang'));
      await t.pumpAndSettle();
      if (find.text('Tetap kocok').evaluate().isNotEmpty) {
        await t.tap(find.text('Tetap kocok'));
        await t.pumpAndSettle();
      }
    }

    // VIDEO=1: rekam frame animasi kocok (25 fps) untuk video cara pakai.
    testWidgets(
      'video-kocok $akhiran',
      (t) async {
        if (Platform.environment['VIDEO'] != '1' || gelap) return;
        await potret(
        t,
        '15-kocok-menang-$akhiran',
        gelap: gelap,
        aksi: (t) async {
          await keKocok(t);
          var i = 0;
          Future<void> rekam() =>
              expectLater(find.byType(KasinApp), matchesGoldenFile('gambar/video/k${(i++).toString().padLeft(3, '0')}.png'));
          await rekam();
          await t.tap(find.text('Putar sekarang!'));
          await t.pump();
          while (find.text('Bagikan ke grup WA').evaluate().isEmpty) {
            await t.pump(const Duration(milliseconds: 40));
            await rekam();
          }
          for (var j = 0; j < 75; j++) {
            await t.pump(const Duration(milliseconds: 40));
            await rekam();
          }
        },
        );
      },
    );
    testWidgets('kocok $akhiran', (t) => potret(t, '15-kocok-$akhiran', gelap: gelap, aksi: keKocok));
    testWidgets(
      'kocok-putar $akhiran',
      (t) => potret(
        t,
        '15-kocok-putar-$akhiran',
        gelap: gelap,
        tunggu: false,
        aksi: (t) async {
          await keKocok(t);
          await t.tap(find.text('Putar sekarang!'));
          await t.pump();
          await t.pump(const Duration(milliseconds: 1100));
        },
      ),
    );
    testWidgets(
      'kocok-menang $akhiran',
      (t) => potret(
        t,
        '15-kocok-menang-$akhiran',
        gelap: gelap,
        aksi: (t) async {
          await keKocok(t);
          await t.tap(find.text('Putar sekarang!'));
          await t.pump(const Duration(milliseconds: 5000));
          await t.pump(const Duration(milliseconds: 900));
        },
      ),
    );
    KocokLive siaran(List<AnggotaData> a, StatusLive status) => KocokLive(
      sesi: 1,
      ronde: status == StatusLive.tunggu ? 0 : 1,
      status: status,
      putaran: 1,
      nominal: 120000,
      peserta: [for (final x in a.skip(2).take(4)) PesertaRoda(id: x.id, nama: x.nama, warna: x.warna, avatar: x.avatar)],
      dibuat: DateTime.now().toUtc(),
      mulai: DateTime.now().toUtc().subtract(const Duration(seconds: 30)),
      pemenangId: a[3].id,
      geser: 0.1,
    );
    testWidgets(
      'tonton-tunggu $akhiran',
      (t) => potret(t, '16-tonton-tunggu-$akhiran', gelap: gelap, anggotaMode: true, live: (a) => siaran(a, StatusLive.tunggu)),
    );
    testWidgets(
      'tonton-menang $akhiran',
      (t) => potret(t, '16-tonton-menang-$akhiran', gelap: gelap, anggotaMode: true, live: (a) => siaran(a, StatusLive.putar)),
    );
    testWidgets('arisan-grup $akhiran', (t) => potret(t, '17-arisan-grup-$akhiran', gelap: gelap, arisan: true, aksi: keMenu('Arisan')));
    testWidgets(
      'arisan-beranda $akhiran',
      (t) => potret(t, '17-arisan-beranda-$akhiran', gelap: gelap, arisan: true),
    );
    testWidgets(
      'arisan-anggota $akhiran',
      (t) => potret(t, '17-arisan-anggota-$akhiran', gelap: gelap, arisan: true, aksi: keMenu('Anggota')),
    );
    testWidgets(
      'pilih-grup $akhiran',
      (t) => potret(
        t,
        '18-pilih-grup-$akhiran',
        gelap: gelap,
        aksi: (t) async {
          await t.tap(find.text('Kas XII IPA 2'));
          for (var i = 0; i < 30 && find.text('Grup kamu').evaluate().isEmpty; i++) {
            await t.pump(const Duration(milliseconds: 50));
            await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
          }
          for (var i = 0; i < 30 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty; i++) {
            await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
            await t.pump(const Duration(milliseconds: 50));
          }
        },
      ),
    );
    testWidgets('anggota-beranda $akhiran', (t) => potret(t, '9-anggota-beranda-$akhiran', gelap: gelap, anggotaMode: true));
    testWidgets(
      'anggota-kas $akhiran',
      (t) => potret(t, '9-anggota-kas-$akhiran', gelap: gelap, anggotaMode: true, aksi: keMenu('Kas')),
    );
    testWidgets(
      'anggota-saya $akhiran',
      (t) => potret(t, '9-anggota-saya-$akhiran', gelap: gelap, anggotaMode: true, aksi: keMenu('Saya')),
    );
    testWidgets(
      'avatar $akhiran',
      (t) => potret(
        t,
        '10-avatar-$akhiran',
        gelap: gelap,
        anggotaMode: true,
        aksi: (t) async {
          await keMenu('Saya')(t);
          await t.tap(find.text('Ubah avatar'));
          await t.pumpAndSettle();
        },
      ),
    );
    testWidgets(
      'grup-online $akhiran',
      (t) => potret(
        t,
        '11-grup-online-$akhiran',
        gelap: gelap,
        online: true,
        aksi: (t) async {
          await keMenu('Lainnya')(t);
          await t.scrollUntilVisible(find.text('Grup online & undangan'), 200, scrollable: find.byType(Scrollable).first);
          await t.pumpAndSettle();
          await t.tap(find.text('Grup online & undangan'));
          await t.pumpAndSettle();
        },
      ),
    );
    testWidgets(
      'konfirmasi $akhiran',
      (t) => potret(
        t,
        '12-konfirmasi-$akhiran',
        gelap: gelap,
        online: true,
        aksi: (t) async {
          await t.tap(find.text('2 pembayaran menunggu konfirmasi'));
          await t.pumpAndSettle();
        },
      ),
    );
    testWidgets(
      'catat $akhiran',
      (t) => potret(
        t,
        '6-catat-$akhiran',
        gelap: gelap,
        aksi: (t) async {
          await t.tap(find.byTooltip('Catat transaksi'));
          await t.pumpAndSettle();
        },
      ),
    );
  }
}

class _TanpaTutup extends AppDatabase {
  _TanpaTutup(AppDatabase asli) : super.untukTes(DatabaseConnection(asli.executor, closeStreamsSynchronously: true));
  @override
  Future<void> close() async {}
}
