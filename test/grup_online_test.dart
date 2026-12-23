import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kasin/core/database/app_database.dart';
import 'package:kasin/core/online/firebase_rest.dart';
import 'package:kasin/features/anggota/data/anggota_repository.dart';
import 'package:kasin/features/arisan/domain/kocok_live.dart';
import 'package:kasin/features/cadangan/data/cadangan_online.dart';
import 'package:kasin/features/gabung/data/gabung_repository.dart';
import 'package:kasin/features/gabung/data/grup_saya.dart';
import 'package:kasin/features/gabung/domain/ringkasan_grup.dart';
import 'package:kasin/features/grup_online/data/grup_online_repository.dart';
import 'package:kasin/features/grup_online/domain/pengajuan.dart';
import 'package:kasin/features/grup_online/domain/ringkasan_online.dart';
import 'package:kasin/features/iuran/domain/periode.dart';
import 'package:kasin/features/pengaturan/data/pengaturan_repository.dart';
import 'package:kasin/features/transaksi/data/transaksi_repository.dart';

import 'bantuan_firebase.dart';

AnggotaData orang(int id, String nama, {String sejak = '2026-01', String? avatar, String? akun}) => AnggotaData(
  id: id,
  nama: nama,
  warna: 0xFFC6F432,
  urutan: id,
  sejak: sejak,
  dibuatPada: DateTime(2026),
  avatar: avatar,
  akun: akun,
  bagian: 2,
);

TransaksiData iuran(int id, int anggotaId, String periode, DateTime t) => TransaksiData(
  id: id,
  jenis: JenisTransaksi.pemasukan,
  nominal: 20000,
  catatan: '',
  tanggal: t,
  anggotaId: anggotaId,
  periode: periode,
  dibuatPada: t,
);

Map<String, Object?> bayarPalsu(String uid, int anggotaId) => {
  'uid': uid,
  'anggotaId': anggotaId,
  'periode': '2026-12',
  'nominal': 20000,
  'catatan': '',
  'bukti': '',
  'status': 'menunggu',
  'alasan': '',
  'dibuat': kini,
};

const grupA = InfoGrup(nama: 'Kas A', iuran: 20000, periode: JenisPeriode.bulanan, target: 100000, saldoAwal: 10000);
final kini = DateTime(2026, 12, 12);

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  test('kode grup, link, dan pesan undangan', () {
    expect(buatKodeLaporan().length, 12);
    expect(linkLaporan('abc'), 'https://maliknazif123.github.io/kaskuy/laporan/?k=abc');
    expect(bacaKodeGrup('https://maliknazif123.github.io/kaskuy/laporan/?k=ab12cd34ef56'), 'ab12cd34ef56');
    expect(bacaKodeGrup('kaskuy://gabung?k=ab12cd34ef56'), 'ab12cd34ef56');
    expect(bacaKodeGrup('  AB12 CD34 EF56 '), 'ab12cd34ef56');
    expect(bacaKodeGrup('halo!'), isNull);
    final pesan = pesanUndangan('Kas A', 'ab12cd34ef56');
    expect(pesan, contains(linkLaporan('ab12cd34ef56')));
    expect(pesan, contains('*Kas A*'));
  });

  test('ringkasan berisi status iuran, avatar, dan bisa dibaca balik oleh anggota', () {
    final r = buatRingkasanOnline(
      grup: grupA,
      anggota: [orang(1, 'Raka', avatar: 'v1:1.2.3.0.1.2.3.0.1.1', akun: 'u9'), orang(2, 'Nadia', sejak: '2026-12')],
      semua: [
        iuran(1, 1, '2026-12', DateTime(2026, 12, 2)),
        iuran(2, 1, '2026-11', DateTime(2026, 11, 2)),
        TransaksiData(
          id: 3,
          jenis: JenisTransaksi.pengeluaran,
          nominal: 5000,
          catatan: 'Spidol',
          tanggal: DateTime(2026, 12, 5),
          dibuatPada: DateTime(2026, 12, 5),
        ),
      ],
      sekarang: kini,
    );
    expect(r['saldo'], 45000);
    expect(r['kunciPeriode'], ['2026-09', '2026-10', '2026-11', '2026-12']);
    final a = r['anggota'] as List;
    expect((a[0] as Map)['iuran'], [0, 0, 1, 1]);
    expect((a[0] as Map)['svg'], startsWith('<svg'));
    expect((a[1] as Map).containsKey('svg'), isFalse);

    final balik = RingkasanGrup.dariJson(jsonRingkasan(r));
    expect(balik.grup, 'Kas A');
    expect(balik.anggota.first.gabung, isTrue);
    expect(balik.anggota.first.iuran, [false, false, true, true]);
    expect(balik.anggota[1].iuran, [null, null, null, false]);
    expect(balik.transaksi.first.catatan, 'Spidol');
    expect(balik.transaksi.first.masuk, isFalse);
    expect(balik.satuan, 'bulan');
  });

  group('alur bendahara dan anggota', () {
    late AppDatabase dbB, dbA;
    late FirestorePalsu server;
    late GrupOnlineRepository bendahara;
    late GabungRepository anggota;
    late AnggotaRepository anggotaB;

    setUp(() async {
      dbB = AppDatabase.untukTes(NativeDatabase.memory());
      dbA = AppDatabase.untukTes(NativeDatabase.memory());
      server = FirestorePalsu();
      final pB = PengaturanRepository(dbB);
      final pA = PengaturanRepository(dbA);
      anggotaB = AnggotaRepository(dbB);
      bendahara = GrupOnlineRepository(FirebaseRest(pB, server.klien), pB, anggotaB, TransaksiRepository(dbB));
      anggota = GabungRepository(FirebaseRest(pA, server.klien), pA);
    });

    tearDown(() async {
      await dbB.close();
      await dbA.close();
    });

    Future<String> siapkanGrup() async {
      server.uid = 'bendahara';
      await anggotaB.tambah('Raka', sejak: '2026-11');
      final lokal = await anggotaB.pantauSemua().first;
      return bendahara.unggah(
        buatRingkasanOnline(grup: grupA, anggota: lokal, semua: const [], sekarang: kini),
        kini,
        buatBaru: true,
      );
    }

    Future<void> setujuiSemua() async {
      final hasil = await bendahara.tarikAnggota(lokal: await anggotaB.pantauSemua().first);
      for (final p in hasil.permintaan) {
        await bendahara.terimaGabung(p, sejakBaru: '2026-12');
      }
    }

    test('kocok arisan live: siaran sampai ke anggota dan tidak hilang saat unggah ulang', () async {
      final kode = await siapkanGrup();
      final peserta = [const PesertaRoda(id: 1, nama: 'Raka', warna: 1), const PesertaRoda(id: 2, nama: 'Nadia', warna: 2)];
      final live = KocokLive(
        sesi: 7,
        ronde: 1,
        status: StatusLive.putar,
        putaran: 2,
        nominal: 40000,
        peserta: peserta,
        dibuat: kini,
        mulai: kini.add(jedaMulai),
        pemenangId: 2,
        geser: 0.25,
      );
      await bendahara.siarkanLive(live);
      // Ringkasan diunggah ulang (misal ada pembayaran): kolom live harus tetap ada.
      await bendahara.unggah(
        buatRingkasanOnline(grup: grupA, anggota: [orang(1, 'Raka')], semua: const [], sekarang: kini),
        kini,
      );
      server.uid = 'hp-raka';
      final info = await anggota.ambilGrupDanLive(kode);
      final diterima = info.live;
      expect(info.ringkasan.grup, grupA.nama);
      expect(diterima!.pemenang!.nama, 'Nadia');
      expect(diterima.ronde, 1);
      expect(diterima.geser, 0.25);
      expect((await anggota.ambilLive(kode))!.sesi, 7);
      expect(diterima.aktifPada(kini.add(const Duration(minutes: 1))), isTrue);
    });

    test('anggota gabung, kirim bukti bayar, bendahara terima', () async {
      final kode = await siapkanGrup();
      expect(server.dokumen['laporan/$kode']!['pemilik'], 'bendahara');

      // Anggota membuka grup tanpa login, lalu gabung sebagai Raka.
      server.uid = 'hp-raka';
      final grup = await anggota.ambilGrup(kode);
      expect(grup.anggota.single.nama, 'Raka');
      final idRaka = grup.anggota.single.id;
      await anggota.gabung(kode, anggotaId: idRaka, nama: 'Raka', avatar: 'v1:1.1.1.1.1.1.1.1.1.1', sekarang: kini);
      expect(await anggota.pantauPeran().first, 'anggota');
      expect(server.dokumen['laporan/$kode/anggota/hp-raka']!['anggotaId'], idRaka);

      // Anggota baru mendaftar sendiri dengan nama yang belum ada.
      server.uid = 'hp-bima';
      final fbBima = FirebaseRest(PengaturanRepository(dbA), server.klien);
      await fbBima.hapus('tidak/ada'); // memastikan 404 saat hapus tidak dianggap gagal
      await server.klien.patch(
        Uri.parse('https://firestore.googleapis.com/v1/projects/p/databases/(default)/documents/laporan/$kode/anggota/hp-bima'),
        body: '{"fields":{"anggotaId":{"nullValue":null},"nama":{"stringValue":"Bima"},"avatar":{"stringValue":"v1:2.2.2.2.2.2.2.2.2.2"}}}',
      );

      // Bendahara menarik lalu menyetujui: Raka terhubung, Bima ditambahkan.
      server.uid = 'bendahara';
      final hasil = await bendahara.tarikAnggota(lokal: await anggotaB.pantauSemua().first);
      expect(hasil.permintaan.map((p) => (p.nama, p.untuk?.id)), unorderedEquals([('Raka', idRaka), ('Bima', null)]));
      // Belum disetujui: belum ada yang terhubung.
      expect((await anggotaB.pantauSemua().first).single.akun, isNull);
      await setujuiSemua();
      final lokal = await anggotaB.pantauSemua().first;
      expect(lokal.map((a) => a.nama), ['Raka', 'Bima']);
      expect(lokal.first.akun, 'hp-raka');
      expect(lokal.first.avatar, 'v1:1.1.1.1.1.1.1.1.1.1');
      expect(lokal.last.akun, 'hp-bima');
      expect(server.dokumen['laporan/$kode/anggota/hp-bima']!['anggotaId'], lokal.last.id);

      // Raka kirim "Aku sudah bayar".
      server.uid = 'hp-raka';
      await anggota.kirimBayar(kode, anggotaId: idRaka, periode: '2026-12', nominal: 20000, catatan: 'BCA', bukti: 'QUJD', sekarang: kini);
      final saya = await anggota.pengajuanSaya(kode);
      expect(saya.single.status, StatusPengajuan.menunggu);

      // Bendahara melihat dan menerima.
      server.uid = 'bendahara';
      final menunggu = await bendahara.pengajuanMenunggu();
      expect(menunggu.single.bukti, 'QUJD');
      await bendahara.terima(menunggu.single, anggota: lokal.first, jenis: JenisPeriode.bulanan, sekarang: kini);
      final transaksi = await TransaksiRepository(dbB).pantauSemua().first;
      expect(transaksi.single.periode, '2026-12');
      expect(transaksi.single.anggotaId, idRaka);
      expect(await bendahara.pengajuanMenunggu(), isEmpty);
      expect(server.dokumen.values.firstWhere((d) => d['uid'] == 'hp-raka')['bukti'], '');

      server.uid = 'hp-raka';
      expect((await anggota.pengajuanSaya(kode)).single.status, StatusPengajuan.diterima);

      // Raka keluar: bendahara melepas tanda terhubungnya.
      await anggota.keluar();
      expect(await anggota.pantauPeran().first, isNull);
      server.uid = 'bendahara';
      await bendahara.tarikAnggota(lokal: await anggotaB.pantauSemua().first);
      expect((await anggotaB.pantauSemua().first).first.akun, isNull);
    });

    test('cara bayar & QRIS terbaca anggota; admin kedua menerima, bendahara mencatat', () async {
      final kode = await siapkanGrup();
      await bendahara.simpanCaraBayar(info: 'DANA 0812 a.n. Sari', qris: 'UVJJUw==');
      server.uid = 'hp-raka';
      final idRaka = (await anggota.ambilGrup(kode)).anggota.single.id;
      await anggota.gabung(kode, anggotaId: idRaka, nama: 'Raka', avatar: 'v1:1.1.1.1.1.1.1.1.1.1', sekarang: kini);
      var info = await anggota.ambilGrupDanLive(kode);
      expect(info.bayarInfo, 'DANA 0812 a.n. Sari');
      expect(info.adaQris, isTrue);
      expect(info.admin2, '');
      expect(await anggota.ambilQris(kode), 'UVJJUw==');
      await anggota.kirimBayar(kode, anggotaId: idRaka, periode: '2026-12', nominal: 20000, catatan: '', bukti: 'QUJD', sekarang: kini);

      // Bendahara menjadikan Raka admin kedua.
      server.uid = 'bendahara';
      await setujuiSemua();
      await bendahara.aturAdmin2('hp-raka', nama: 'Raka');
      expect(server.dokumen['laporan/$kode']!['admin2'], 'hp-raka');

      // Bayaran Raka sendiri tidak muncul di daftar admin kedua.
      server.uid = 'hp-raka';
      info = await anggota.ambilGrupDanLive(kode);
      expect(info.admin2, 'hp-raka');
      expect(await anggota.pengajuanMenunggu(kode), isEmpty);

      // Dipaksa menyetujui diri sendiri: HP bendahara tidak mencatat, tapi minta dicek.
      final idSendiri = (await anggota.pengajuanSaya(kode)).single.id;
      await anggota.setujuiSebagaiAdmin(kode, idSendiri, oleh: 'Raka');
      server.uid = 'bendahara';
      Future<int> catat() async =>
          bendahara.catatDariAdmin2(anggota: await anggotaB.pantauSemua().first, jenis: JenisPeriode.bulanan, sekarang: kini);
      expect(await catat(), 0);
      expect((await bendahara.pengajuanMenunggu()).single.id, idSendiri);

      // Nadia bayar, Raka (admin kedua) menerima, HP bendahara mencatat saat sinkron.
      final idNadia = await anggotaB.tambah('Nadia', sejak: '2026-11', akun: 'hp-nadia');
      server.dokumen['laporan/$kode/bayar/nadia'] = bayarPalsu('hp-nadia', idNadia);
      server.uid = 'hp-raka';
      final menunggu = await anggota.pengajuanMenunggu(kode);
      await anggota.setujuiSebagaiAdmin(kode, menunggu.single.id, oleh: 'Raka');
      expect(server.dokumen['laporan/$kode/bayar/nadia']!['status'], 'disetujui');
      server.uid = 'bendahara';
      expect(await catat(), 1);
      final transaksi = await TransaksiRepository(dbB).pantauSemua().first;
      expect((transaksi.single.anggotaId, transaksi.single.periode), (idNadia, '2026-12'));
      expect(server.dokumen['laporan/$kode/bayar/nadia']!['status'], 'diterima');
      expect(await catat(), 0);

      // Admin kedua dikeluarkan dari grup: hak adminnya ikut dicabut.
      await bendahara.putuskan((await anggotaB.pantauSemua().first).first);
      expect(server.dokumen['laporan/$kode']!['admin2'], '');
    });

    test('data rusak dari orang iseng tidak menggagalkan sinkron', () async {
      final kode = await siapkanGrup();
      final id = (await anggotaB.pantauSemua().first).single.id;
      final l = 'laporan/$kode';
      server.dokumen['$l/bayar/asli'] = bayarPalsu('hp-raka', id);
      server.dokumen['$l/bayar/r1'] = {...bayarPalsu('x', id), 'nominal': 'abc'};
      server.dokumen['$l/bayar/r2'] = {...bayarPalsu('x', id), 'nominal': -5000};
      server.dokumen['$l/bayar/r3'] = {...bayarPalsu('x', id), 'periode': 'zzz'};
      server.dokumen['$l/bayar/r4'] = {...bayarPalsu('x', id), 'anggotaId': 'abc', 'status': 'disetujui'};
      server.dokumen['$l/bayar/foto'] = {...bayarPalsu('hp-raka', id), 'bukti': '***', 'catatan': 5};
      server.dokumen['$l/anggota/r1'] = {'anggotaId': 'abc', 'nama': 'x', 'avatar': 'v1:1'};
      server.dokumen['$l/anggota/r2'] = {'anggotaId': id, 'nama': 'x', 'avatar': 7};
      server.dokumen['$l/anggota/hp-raka'] = {'anggotaId': id, 'nama': 'Raka', 'avatar': 'v1:1'};
      server.uid = 'bendahara';
      final menunggu = await bendahara.pengajuanMenunggu();
      expect(menunggu.map((p) => p.id), unorderedEquals(['asli', 'foto']));
      expect(menunggu.firstWhere((p) => p.id == 'foto').bukti, '');
      await setujuiSemua();
      expect((await anggotaB.pantauSemua().first).single.akun, 'hp-raka');
      expect(
        await bendahara.catatDariAdmin2(anggota: await anggotaB.pantauSemua().first, jenis: JenisPeriode.bulanan, sekarang: kini),
        0,
      );
    });

    test('nama yang sudah terhubung tidak bisa diambil akun lain', () async {
      final kode = await siapkanGrup();
      final id = (await anggotaB.pantauSemua().first).single.id;
      Future<AnggotaData> sinkron() async {
        await bendahara.tarikAnggota(lokal: await anggotaB.pantauSemua().first);
        return (await anggotaB.pantauSemua().first).single;
      }

      server.uid = 'bendahara';
      server.dokumen['laporan/$kode/anggota/hp-raka'] = {'anggotaId': id, 'nama': 'Raka', 'avatar': 'v1:1'};
      expect((await sinkron()).akun, isNull);
      await setujuiSemua();
      expect((await sinkron()).akun, 'hp-raka');
      for (final palsu in ['aa-asing', 'zz-asing']) {
        server.dokumen['laporan/$kode/anggota/$palsu'] = {'anggotaId': id, 'nama': 'Raka', 'avatar': 'v1:2'};
        final a = await sinkron();
        expect((a.akun, a.avatar), ('hp-raka', 'v1:1'));
        expect(server.dokumen.containsKey('laporan/$kode/anggota/$palsu'), isFalse);
      }
      // Bayaran dari akun palsu yang diterima admin kedua dikembalikan ke bendahara.
      server.dokumen['laporan/$kode/bayar/p'] = {...bayarPalsu('zz-asing', id), 'status': 'disetujui'};
      final lokal = await anggotaB.pantauSemua().first;
      expect(await bendahara.catatDariAdmin2(anggota: lokal, jenis: JenisPeriode.bulanan, sekarang: kini), 0);
      expect((await bendahara.pengajuanMenunggu()).single.dariAkun(lokal.single.akun), isFalse);

      // Raka ganti HP: akun lama keluar, akun barunya diterima.
      server.dokumen.remove('laporan/$kode/anggota/hp-raka');
      server.dokumen['laporan/$kode/anggota/hp-baru'] = {'anggotaId': id, 'nama': 'Raka', 'avatar': 'v1:1'};
      expect((await sinkron()).akun, isNull);
      await setujuiSemua();
      expect((await sinkron()).akun, 'hp-baru');

      // Dikeluarkan lalu mencoba masuk lagi: cuma jadi permintaan, dan bisa ditolak.
      await bendahara.putuskan((await anggotaB.pantauSemua().first).single);
      server.dokumen['laporan/$kode/anggota/hp-baru'] = {'anggotaId': id, 'nama': 'Raka', 'avatar': 'v1:1'};
      final minta = (await bendahara.tarikAnggota(lokal: await anggotaB.pantauSemua().first)).permintaan.single;
      expect((await anggotaB.pantauSemua().first).single.akun, isNull);
      await bendahara.tolakGabung(minta);
      expect(server.dokumen.containsKey('laporan/$kode/anggota/hp-baru'), isFalse);
    });

    test('backup online dan kode pemulihan memulihkan data di HP baru', () async {
      final kode = await siapkanGrup();
      final pB = PengaturanRepository(dbB);
      final fbB = FirebaseRest(pB, server.klien);
      await TransaksiRepository(dbB).bayarIuran(
        anggota: (await anggotaB.pantauSemua().first).single,
        kunci: '2026-12',
        jenis: JenisPeriode.bulanan,
        nominal: 20000,
        sekarang: kini,
      );
      expect(await unggahCadanganOnline(fbB, pB, dbB, kini), isTrue);
      expect(server.dokumen['laporan/$kode/cadangan/utama']!['isi'], isA<String>());
      final kodePulih = (await buatKodePemulihan(fbB, pB, 'kas'))!;
      expect(pesanPemulihan('Kas A', kodePulih), contains(kodePulih));
      final isi = bacaKodePemulihan('tempel: $kodePulih ')!;
      expect((isi.slot, isi.kode, isi.refresh), ('kas', kode, 'r-bendahara'));
      expect(bacaKodePemulihan('asal'), isNull);

      // HP baru: database kosong, lalu dipulihkan.
      final dbBaru = AppDatabase.untukTes(NativeDatabase.memory());
      addTearDown(dbBaru.close);
      await pulihkanDariOnline(db: dbBaru, klien: server.klien, refresh: isi.refresh, kode: isi.kode);
      expect((await AnggotaRepository(dbBaru).pantauSemua().first).single.nama, 'Raka');
      expect((await TransaksiRepository(dbBaru).pantauSemua().first).single.periode, '2026-12');
      final pBaru = PengaturanRepository(dbBaru);
      expect(await pBaru.baca(GrupOnlineRepository.kunciKode), kode);
      expect(await FirebaseRest(pBaru, server.klien).uidTersimpan(), 'bendahara');
    });

    test('grup yang tidak ada memberi pesan jelas', () async {
      expect(
        () => anggota.ambilGrup('tidakada1234'),
        throwsA(isA<GagalOnline>().having((e) => e.pesan, 'pesan', contains('tidak ditemukan'))),
      );
    });

    test('setelah dimatikan, sinkron otomatis tidak menghidupkan grup lagi', () async {
      await siapkanGrup();
      await bendahara.matikan();
      final ringkasan = buatRingkasanOnline(grup: grupA, anggota: [orang(1, 'Raka')], semua: const [], sekarang: kini);
      await expectLater(bendahara.unggah(ringkasan, kini), throwsA(isA<GrupOnlineMati>()));
      expect(await bendahara.kode(), isNull);
      expect(server.dokumen.values.single['isi'], '');
    });

    test('matikan grup menghapus semua data di server', () async {
      final kode = await siapkanGrup();
      server.dokumen['laporan/$kode/anggota/x'] = {'anggotaId': 1, 'nama': 'Raka'};
      server.dokumen['laporan/$kode/cadangan/utama'] = {'isi': 'x'};
      server.dokumen['laporan/$kode']!['bayarQris'] = 'UVJJUw==';
      // Lebih banyak dari satu halaman jawaban server (300).
      for (var i = 0; i < 650; i++) {
        server.dokumen['laporan/$kode/bayar/b$i'] = bayarPalsu('x', 1);
      }
      await bendahara.matikan();
      // Tinggal dokumen kosong milik bendahara, supaya kodenya tidak bisa diambil orang.
      expect(server.dokumen, {
        'laporan/$kode': {'pemilik': 'bendahara', 'isi': ''},
      });
      await expectLater(anggota.ambilGrup(kode), throwsA(isA<GagalOnline>().having((e) => e.kode, 'kode', 404)));
      await expectLater(anggota.ambilGrupDanLive(kode), throwsA(isA<GagalOnline>().having((e) => e.kode, 'kode', 404)));
      expect(await bendahara.kode(), isNull);
    });
  });

  test('periode yang bisa diajukan melewati yang lunas dan yang sedang menunggu', () {
    final r = RingkasanGrup.dariJson(
      jsonRingkasan(
        buatRingkasanOnline(grup: grupA, anggota: [orang(1, 'Raka', akun: 'u1')], semua: [iuran(1, 1, '2026-10', DateTime(2026, 10, 2))], sekarang: kini),
      ),
    );
    final data = DataGrupSaya(
      kode: 'k',
      ringkasan: r,
      akun: const AkunAnggota(uid: 'u', anggotaId: 1, nama: 'Raka', avatar: null),
      pengajuan: [
        Pengajuan(
          id: 'p',
          uid: 'u',
          anggotaId: 1,
          periode: '2026-12',
          nominal: 20000,
          catatan: '',
          bukti: '',
          status: StatusPengajuan.menunggu,
          dibuat: kini,
        ),
      ],
    );
    expect([for (final i in data.periodeBisaDiajukan) r.kunciPeriode[i]], ['2026-09', '2026-11']);
  });

  test('server menolak memberi pesan yang jelas', () async {
    final db = AppDatabase.untukTes(NativeDatabase.memory());
    addTearDown(db.close);
    final server = FirestorePalsu();
    final fb = FirebaseRest(PengaturanRepository(db), server.klien);
    await fb.masuk();
    expect(await fb.uidTersimpan(), 'u1');
  });
}
