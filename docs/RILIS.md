# Rilis ke Google Play (rencana Januari 2027)

Panduan ini untuk Windows + PowerShell + Android Studio.

## 1. Buat kunci rilis (sekali saja)

Kunci ini dipakai untuk menandatangani setiap update. **Kalau hilang, kamu tidak bisa
update aplikasi di Play Store**, jadi simpan cadangannya (misalnya di Google Drive
pribadi dan flashdisk). Jangan masukkan ke GitHub.

```
keytool -genkey -v -keystore $env:USERPROFILE\kaskuy-rilis.jks -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias kaskuy
```

`keytool` ada di folder JDK Android Studio, contohnya
`C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe` kalau perintah di atas
tidak dikenali.

## 2. Buat file `android/key.properties`

```
storePassword=PASSWORD_YANG_KAMU_BUAT
keyPassword=PASSWORD_YANG_KAMU_BUAT
keyAlias=kaskuy
storeFile=C:\\Users\\NAMA_KAMU\\kaskuy-rilis.jks
```

File ini sudah ada di `.gitignore`, jadi aman (tidak ikut ter-push).

## 3. Naikkan versi

Di `pubspec.yaml`, ubah `version: 1.0.0+1`. Angka setelah `+` wajib naik di setiap
upload (1, 2, 3, ...).

## 4. Build

```
flutter clean
flutter pub get
flutter build appbundle
```

Hasilnya: `build\app\outputs\bundle\release\app-release.aab`. File `.aab` inilah yang
di-upload ke Google Play Console. Untuk dibagikan langsung (bukan lewat Play Store),
pakai `flutter build apk --release`.

## 5. Google Play Console

1. Daftar akun developer di play.google.com/console (biaya sekali bayar USD 25).
2. Akun pribadi baru wajib *closed testing* dulu: minimal 12 penguji selama 14 hari
   sebelum boleh rilis produksi. Mulai cari penguji dari Desember supaya Januari bisa rilis.
3. Siapkan bahan toko (sudah ada di repo):
   - Ikon 512x512: `assets/ikon/ikon.png`
   - Gambar fitur 1024x500: `docs/gambar/fitur-play.png`
   - Screenshot: jalankan `flutter test --run-skipped test/tangkapan --update-goldens`,
     hasilnya di `test/tangkapan/gambar/` (pakai yang `-terang`, minimal 2, maksimal 8)
   - Video promo: upload `docs/video/kaskuy-cara-pakai.mp4` ke YouTube, lalu tempel link-nya
   - Kebijakan privasi: https://maliknazif123.github.io/kaskuy/privasi/
4. Formulir Data safety (grup online aktif):
   - Dikumpulkan: nama (nama panggilan anggota), nomor telepon (nomor WA anggota di backup online, opsional), foto (bukti transfer, opsional),
     info keuangan lain (catatan iuran dan pengeluaran grup).
   - Tujuan: fungsi aplikasi. Tidak dibagikan ke pihak ketiga. Data dienkripsi saat dikirim (HTTPS).
   - Pengguna bisa minta data dihapus: matikan grup online atau keluar dari grup.
5. Rating konten: isi kuesioner, aplikasi tanpa iklan, tanpa konten dewasa.
6. Target audiens: pilih 13 tahun ke atas (dipakai pelajar SMP/SMA untuk kas kelas).

## 6. APK tes otomatis

Setiap push ke `main`, GitHub Actions membuat APK dan menaruhnya di
https://github.com/Maliknazif123/kaskuy/releases/tag/tes . Cocok dibagikan ke penguji
sebelum masuk Play Store. APK ini memakai kunci debug, jadi bukan untuk Google Play.
