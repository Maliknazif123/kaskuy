// Daftar paket Kaskuy. Untuk sekarang hanya info: rilis awal gratis total,
// Premium dan Organisasi/Kantor menyusul lewat Google Play.

class Paket {
  const Paket({
    required this.nama,
    required this.harga,
    this.hargaLain,
    required this.cocokUntuk,
    required this.fitur,
    this.segeraHadir = true,
  });

  final String nama;

  /// Harga utama, misalnya "Rp15.000/bulan".
  final String harga;

  /// Pilihan harga lain, misalnya bayar tahunan.
  final String? hargaLain;
  final String cocokUntuk;
  final List<String> fitur;

  /// Belum bisa dibeli; tampil label "Segera hadir".
  final bool segeraHadir;
}

const daftarPaket = [
  Paket(
    nama: 'Gratis',
    harga: 'Rp0',
    cocokUntuk: 'Kas kelas, tongkrongan, atau satu arisan',
    segeraHadir: false,
    fitur: [
      '1 grup kas + 1 grup arisan',
      'Catat iuran, pemasukan & pengeluaran',
      'Grup online: anggota bisa cek dan kirim bukti bayar',
      'Ekspor Excel, CSV & PDF tetap gratis',
      'Pengingat bayar terjadwal & backup online',
    ],
  ),
  Paket(
    nama: 'Premium',
    harga: 'Rp15.000/bulan',
    hargaLain: 'atau Rp99.000/tahun (hemat 45%)',
    cocokUntuk: 'Bendahara yang pegang lebih dari satu grup',
    fitur: [
      'Semua yang ada di Gratis',
      'Grup kas & arisan tambahan',
      'Notifikasi langsung saat ada yang bayar',
      'Avatar eksklusif',
      'Tema warna pilihan',
    ],
  ),
  Paket(
    nama: 'Organisasi / Kantor',
    harga: 'Rp35.000–49.000/bulan',
    hargaLain: 'tergantung jumlah grup',
    cocokUntuk: 'OSIS, komunitas, RT, atau kantor',
    fitur: [
      'Semua yang ada di Premium',
      'Banyak grup dalam satu akun',
      'Admin kedua (misalnya sekretaris) ikut mengelola',
    ],
  ),
];
