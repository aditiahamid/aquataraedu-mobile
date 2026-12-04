# AquataraEDU Mobile (Flutter — Opsi A: Secure Hybrid)

Aplikasi Android ringan & aman untuk **https://aquataraedu.poyyoutech.id/**.
**Tidak perlu upload file `.php` tambahan ke hosting.**

## Fitur Keamanan yang Terpasang
1. **Domain Whitelist Lock** — WebView hanya memuat `https://aquataraedu.poyyoutech.id/`. Tautan asing diblokir; WA & Xendit dibuka di aplikasi eksternal.
2. **Strict HTTPS & Anti-MITM** — `cleartextTrafficPermitted="false"`, menolak CA proxy buatan pengguna, dan menolak sertifikat SSL tidak valid.
3. **Anti-Screenshot & Screen Recording** — `FLAG_SECURE` aktif di level Android native (melindungi data siswa, nilai & keuangan).
4. **Biometric / Screen Lock** — Kunci otomatis sidik jari / Face ID / PIN setelah aplikasi idle 3 menit di background.
5. **Root & Debugger Detection** — Memblokir perangkat yang di-root / Magisk / debugger aktif.
6. **Anti-Backup (`allowBackup="false"`)** — Mencegah ekstraksi cookie sesi via ADB backup.
7. **R8 Shrinking + Dart Obfuscation + Split ABI** — Kode sulit di-reverse engineer dan ukuran APK tetap ramping (± 9–12 MB untuk `arm64-v8a`).
8. **Kamera & GPS Native** — Mendukung langsung fitur *Absen Scan QR Sekolah (cek GPS)* dan *Scanner Barcode* + download Rapor/Kuitansi PDF.

## Cara Build APK Gratis via GitHub Actions (0 GB di Partisi C:)
1. Buat repository baru di GitHub (boleh **Private**), mis. `aquataraedu-mobile`.
2. Push folder `D:\aquataraedu_mobile` ke repository tersebut:
   ```powershell
   cd D:\aquataraedu_mobile
   git init
   git add .
   git commit -m "Initial AquataraEDU Mobile Secure Flutter"
   git branch -M main
   git remote add origin https://github.com/USERNAME/aquataraedu-mobile.git
   git push -u origin main
   ```
3. Buka tab **Actions** di GitHub → tunggu ± 3–5 menit → klik run yang selesai → download **Artifacts `AquataraEDU-Android-APK`**.
4. Install **`app-arm64-v8a-release.apk`** di HP Android Anda (ukuran paling kecil untuk HP modern).
