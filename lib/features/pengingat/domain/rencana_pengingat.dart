// Rencana notifikasi pengingat yang dijadwalkan di HP (tanpa server).
//
// Dihitung ulang setiap data berubah, jadi isinya selalu sesuai keadaan
// terakhir yang diketahui HP ini.

import '../../../core/format/rupiah.dart';
import '../../iuran/domain/periode.dart';

class RencanaPengingat {
  const RencanaPengingat({required this.id, required this.waktu, required this.judul, required this.isi});

  /// Nomor urut di dalam satu grup (0-9).
  final int id;
  final DateTime waktu;
  final String judul;
  final String isi;

  @override
  String toString() => '$id @ $waktu: $judul / $isi';
}

/// Jam pengingat sore (setelah sekolah/kerja).
const jamPengingat = 19;

/// Jam 19.00 pertama yang paling cepat [jeda] dari sekarang.
DateTime sorePertama(DateTime sekarang, {Duration jeda = const Duration(hours: 2)}) {
  var t = DateTime(sekarang.year, sekarang.month, sekarang.day, jamPengingat);
  while (t.isBefore(sekarang.add(jeda))) {
    t = DateTime(t.year, t.month, t.day + 1, jamPengingat);
  }
  return t;
}

DateTime _awalPeriodeBerikut(DateTime sekarang, JenisPeriode jenis) {
  final a = awalPeriode(geserPeriode(kunciPeriode(sekarang, jenis), jenis, 1));
  return DateTime(a.year, a.month, a.day, jamPengingat);
}

/// Tanggal kocok berikutnya jam 08.00.
DateTime _kocokBerikut(int tanggal, DateTime sekarang) {
  var t = DateTime(sekarang.year, sekarang.month, tanggal, 8);
  if (!t.isAfter(sekarang)) t = DateTime(sekarang.year, sekarang.month + 1, tanggal, 8);
  return t;
}

/// Pengingat untuk bendahara.
List<RencanaPengingat> rencanaBendahara({
  required String grup,
  required JenisPeriode jenis,
  required int belumBayar,
  required DateTime sekarang,
  int? tanggalKocok,
}) {
  final satuan = jenis.satuan;
  final akhir = akhirPeriode(kunciPeriode(sekarang, jenis), jenis);
  final hasil = <RencanaPengingat>[];
  final nanti = sorePertama(sekarang);
  if (belumBayar > 0 && !nanti.isAfter(DateTime(akhir.year, akhir.month, akhir.day, 23, 59))) {
    hasil.add(
      RencanaPengingat(
        id: 0,
        waktu: nanti,
        judul: '$belumBayar orang belum bayar kas',
        isi: 'Iuran $satuan ini di $grup belum lengkap. Tagih lewat WA yuk, cuma sekali ketuk.',
      ),
    );
  }
  hasil.add(
    RencanaPengingat(
      id: 1,
      waktu: _awalPeriodeBerikut(sekarang, jenis),
      judul: 'Iuran $satuan baru dimulai',
      isi: 'Waktunya ingatkan anggota $grup bayar kas $satuan ini.',
    ),
  );
  if (tanggalKocok != null) {
    hasil.add(
      RencanaPengingat(
        id: 2,
        waktu: _kocokBerikut(tanggalKocok, sekarang),
        judul: 'Hari ini jadwal kocok arisan!',
        isi: 'Cek setoran $grup dulu, terus kocok live bareng anggota.',
      ),
    );
  }
  return hasil;
}

/// Pengingat untuk anggota.
List<RencanaPengingat> rencanaAnggota({
  required String grup,
  required String satuan,
  required int iuran,
  required bool sudahBayar,
  required DateTime sekarang,
  required DateTime awalPeriodeBerikut,
}) {
  final hasil = <RencanaPengingat>[];
  final nanti = sorePertama(sekarang);
  if (!sudahBayar && nanti.isBefore(awalPeriodeBerikut)) {
    hasil.add(
      RencanaPengingat(
        id: 0,
        waktu: nanti,
        judul: 'Jangan lupa bayar kas ya',
        isi: 'Iuran $grup ${rupiah(iuran)} $satuan ini belum tercatat. Udah bayar? Tekan "Aku sudah bayar".',
      ),
    );
  }
  final mulai = DateTime(awalPeriodeBerikut.year, awalPeriodeBerikut.month, awalPeriodeBerikut.day, jamPengingat);
  if (mulai.isAfter(sekarang)) {
    hasil.add(
      RencanaPengingat(
        id: 1,
        waktu: mulai,
        judul: 'Iuran $satuan baru dimulai',
        isi: 'Bayar kas $grup ${rupiah(iuran)} sekarang biar nggak numpuk.',
      ),
    );
  }
  return hasil;
}
