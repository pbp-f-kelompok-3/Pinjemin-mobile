# Pinjemin Mobile

Pinjemin Mobile adalah aplikasi Flutter untuk meminjam dan menyewakan barang antarmahasiswa Universitas Indonesia. Barang yang hanya dibutuhkan sesekali, seperti kabel rol untuk acara atau koper untuk pulang, bisa dipinjam dari mahasiswa lain. Aplikasi ini melanjutkan proyek web Pinjemin dengan tema *Sustainable Living*.

Alurnya dimulai dari masuk dengan SSO UI. Setelah masuk, pengguna bisa melihat profil, mengelola barang dan titik penjemputan, serta membuka riwayat transaksi. Checkout, pembayaran sandbox, dan serah terima pesanan dapat diakses dari aplikasi. Pengaturan profil tertentu masih tersedia di situs Pinjemin.

## Anggota Kelompok dan Pembagian Modul

| NPM | Nama | Modul | Halaman awal |
| --- | --- | --- | --- |
| 2506620210 | Roisul Umam | Manajemen Pengguna | Masuk dan Profil |
| 2506587876 | Chelsea Stania Passikha | Manajemen Kategori | Jelajahi Barang |
| 2506607272 | Fauzan Taqiy Santosa | Manajemen Barang | Barang Saya |
| 2506615993 | I Nyoman Yadnya Suta Karmana | Manajemen Lokasi | Lokasi Saya |
| 2506632910 | Alphard Qodaruddin | Manajemen Transaksi | Transaksi |

## Alur CRUD Tiap Modul

Setiap tabel menjelaskan data yang ditambah (*Create*), dibaca (*Read*), diubah (*Update*), dan dihapus (*Delete*), beserta siapa yang bisa melakukannya. Kolom ketersediaan menunjukkan apakah operasi tersebut bisa dilakukan di aplikasi mobile atau melalui situs Pinjemin.

### Manajemen Pengguna

Pengguna masuk dengan SSO UI melalui halaman **Masuk**. Setelah Django membuat atau memulihkan sesi, aplikasi menampilkan beranda dan menyediakan akses ke **Profil**.

| Operasi | Alur dan aturan | Pelaku | Ketersediaan |
| --- | --- | --- | --- |
| **Create** | Pada login SSO UI pertama, Django membuat akun dan profil dari identitas SSO. Pengguna tidak perlu mendaftar lewat formulir terpisah. | Pengguna dan sistem | Mobile dan web melalui SSO UI |
| **Read** | Membuka **Profil** untuk melihat nama, NPM, WhatsApp, titik temu favorit, bio, mode akun, dan kelengkapan profil. Saat aplikasi dibuka kembali, Flutter memeriksa sesi dan memuat profil terbaru. | Pemilik akun | Mobile dan web |
| **Update** | Memperbarui informasi profil seperti WhatsApp atau bio, serta beralih antara mode Peminjam dan Pemilik Barang. Nama dan NPM mengikuti data SSO UI. | Pemilik akun | Web |
| **Delete** | Menonaktifkan akun selama tidak ada transaksi yang menghalangi. Data akun tetap tersimpan dan login SSO dapat mengaktifkan akun kembali. | Pemilik akun | Web |

Tombol **Keluar** di mobile mengakhiri sesi Django dan membersihkan sesi di perangkat tanpa menghapus akun.

### Manajemen Kategori

Kategori menghubungkan inventaris pemilik dengan pengelompokan barang di katalog. Flutter sudah memakai kategori pada formulir barang, sementara halaman **Jelajahi Barang** masih berupa kerangka.

| Operasi | Alur dan aturan | Pelaku | Ketersediaan |
| --- | --- | --- | --- |
| **Create** | Mengisi dan menyimpan formulir kategori baru agar kategori tersebut tersedia sebagai pilihan. | Admin dengan hak superuser | Web |
| **Read** | Melihat kategori dalam katalog web atau memilih kategori saat mengisi formulir **Tambah Barang** dan **Edit Barang**. Formulir mobile mengambil pilihan dari Django saat dimuat. | Pengunjung katalog dan pemilik barang | Web untuk katalog, mobile untuk formulir barang |
| **Update** | Membuka formulir kategori yang sudah ada dan menyimpan perubahan, seperti mengganti namanya. | Admin dengan hak superuser | Web |
| **Delete** | Memilih kategori lalu mengonfirmasi penghapusan melalui halaman pengelolaan kategori. | Admin dengan hak superuser | Web |

### Manajemen Barang

Dari **Barang Saya**, pemilik mengelola inventarisnya sendiri. Formulir penambahan juga dapat dibuka dari **Tambah Barang** di menu atau **+ Sewakan** di bilah atas.

| Operasi | Alur dan aturan | Pelaku | Ketersediaan |
| --- | --- | --- | --- |
| **Create** | Mengisi nama, deskripsi, foto utama, kategori, jenis penawaran, dan titik penjemputan. Barang sewa memerlukan tarif harian, sedangkan pinjam gratis bertarif Rp0. Lokasi dapat dipilih dari riwayat akun atau ditambahkan dari formulir. | Pemilik barang | Mobile dan web |
| **Read** | Membuka **Barang Saya** untuk melihat inventaris akun, lalu memilih barang untuk membaca rinciannya. | Pemilik barang | Mobile dan web |
| **Update** | Membuka **Edit Barang** dari detail untuk mengubah informasi, tarif, status penawaran, atau titik penjemputan. Foto lama dapat dipertahankan atau diganti. Django menolak perubahan jika barang terkunci oleh pesanan yang sudah dikonfirmasi. | Pemilik barang terkait | Mobile dan web |
| **Delete** | Mengonfirmasi penghapusan dari detail barang. Django hanya mengizinkannya jika barang belum memiliki draft atau riwayat pesanan. Setelah berhasil, daftar inventaris dimuat ulang. | Pemilik barang terkait | Mobile dan web |

### Manajemen Lokasi

**Lokasi Saya** menyimpan titik penjemputan milik akun. Titik yang tersimpan bisa dipakai kembali ketika pemilik membuat atau mengedit penawaran barang.

| Operasi | Alur dan aturan | Pelaku | Ketersediaan |
| --- | --- | --- | --- |
| **Create** | Memilih **Tambah lokasi**, mengisi label dan alamat, lalu menentukan koordinat dari peta atau GPS perangkat sebelum menyimpan. | Pemilik akun | Mobile dan web |
| **Read** | Melihat daftar titik penjemputan tersimpan. Mengetuk satu lokasi di **Lokasi Saya** menampilkan nama, alamat, dan pratinjau pin. | Pemilik akun | Mobile dan web |
| **Update** | Memilih **Edit lokasi** untuk memperbarui label, alamat, atau koordinat. Perubahan riwayat ini tidak otomatis mengubah titik yang sudah tercatat pada barang atau pesanan. | Pemilik akun | Mobile dan web |
| **Delete** | Mengonfirmasi **Hapus lokasi**. Django menonaktifkan titik tersebut agar tidak muncul sebagai pilihan aktif, sementara titik yang sudah tercatat pada barang atau pesanan dipertahankan. | Pemilik akun | Mobile dan web |

Di **Beranda**, fitur **Pilih lokasi** menampilkan nama wilayah dari posisi perangkat. Bagian **Barang di dekatmu** memakai GPS untuk membaca barang dalam radius **1 km** atau **2 km**. Hasil diperbarui ketika radius berubah dan pin menunjukkan perkiraan lokasi barang.

### Manajemen Transaksi

Mulai dari **Jelajahi Barang** dengan akun peminjam. Pilih barang milik akun lain dan masukkan tanggal mulai dalam WIB serta durasi. Setelah draft tersimpan, buka detail untuk mengajukan pesanan. **Pesanan Saya** menampilkan pesanan sebagai peminjam dan **Pesanan Masuk** menampilkan pesanan yang sudah diajukan kepada pemilik.

| Operasi | Alur di Flutter | Pelaku |
| --- | --- | --- |
| **Create** | Simpan draft dari Checkout dan ajukan dari detail. Barang gratis langsung dikonfirmasi. Barang sewa menunggu pembayaran Midtrans Sandbox. | Peminjam |
| **Read** | Filter riwayat dan buka detail untuk melihat jadwal, tahap pesanan, rincian biaya, pembayaran, dan titik jemput sesuai hak akses. | Peminjam dan pemilik terkait |
| **Update** | Ubah jadwal saat draft atau sebelum batas pembayaran. Buka pembayaran sandbox atau periksa hasilnya. Setelah serah terima, peminjam menandai barang diterima dan pemilik menandai barang dikembalikan. | Peminjam atau pemilik sesuai tahap |
| **Delete** | Hapus draft atau batalkan pesanan yang memenuhi syarat sebelum jadwal mulai dan sebelum barang diterima. Riwayat pesanan yang dibatalkan tetap terlihat. | Peminjam |

Django menghitung total, memeriksa jadwal, dan mengotorisasi perubahan status. Pembayaran memakai sandbox dan mengikuti konfigurasi Midtrans Django. Sesudah kembali ke aplikasi dari halaman pembayaran, buka **Periksa pembayaran** jika status belum diperbarui. Pemilik dapat membuka laporan pendapatan simulasi di situs Pinjemin.

## Integrasi Flutter dan Django

Flutter mengirim permintaan HTTP ke backend Pinjemin. Untuk rute akun, barang, dan lokasi tersimpan, Django menggunakan sesi pengguna untuk memeriksa hak akses. Formulir barang dikirim sebagai `multipart/form-data` agar foto bisa ikut diunggah, sedangkan data lokasi tersimpan dikirim sebagai JSON. Setelah perubahan berhasil, Flutter memperbarui data halaman dari respons atau memuat ulang daftar.

Tabel berikut mencatat rute yang digunakan klien Flutter. API transaksi di Django memakai serializer dan view Django REST Framework. Flutter mengirim cookie sesi, mengirim token CSRF pada perubahan, dan menampilkan status serta aksi yang dikembalikan server. Mobile dan situs PWS membaca pesanan dari database Django yang sama.

| Modul | Metode dan rute | Kegunaan |
| --- | --- | --- |
| Pengguna | `GET /akun/api/sso/start/`, `POST /akun/api/sso/exchange/` | Memulai login SSO dan menukar tiket dengan sesi. |
| Pengguna | `GET /akun/api/me/`, `POST /akun/logout/` | Memeriksa sesi, membaca profil, dan keluar. |
| Kategori | `GET /barang/api/pilihan/` | Membaca opsi kategori untuk formulir barang. |
| Barang | `GET /barang/api/`, `POST /barang/api/` | Membaca inventaris sendiri dan menambahkan barang. |
| Barang | `GET`, `PATCH`, `DELETE /barang/api/{id}/` | Membuka detail, memperbarui, dan menghapus barang sendiri. |
| Lokasi | `GET`, `POST /api/lokasi-penjemputan/` | Membaca daftar dan menyimpan titik penjemputan. |
| Lokasi | `PATCH`, `DELETE /api/lokasi-penjemputan/{id}/` | Memperbarui dan menonaktifkan titik penjemputan. |
| Lokasi | `POST /lokasi/terkini/`, `GET /api/barang-terdekat/` | Mencari nama wilayah dan barang dalam radius tertentu. |
| Transaksi | `GET`, `POST /api/pesanan/` | Memuat riwayat menurut peran dan menyimpan draft. |
| Transaksi | `GET`, `PATCH`, `DELETE /api/pesanan/{uuid}/` | Membaca detail, mengubah jadwal, atau menghapus draft. |
| Transaksi | `POST /api/pesanan/{uuid}/{aksi}/` | Aksi `submit`, `cancel`, `pay`, `check-payment`, `receive`, dan `return`, sesuai peran dan status. |

**SSO UI** menangani autentikasi pengguna melalui WebView. **OpenStreetMap** menyediakan peta dasar untuk pratinjau lokasi, penempatan pin, dan pencarian barang terdekat.

## Menjalankan Aplikasi Secara Lokal

Gunakan Flutter SDK yang menyertakan Dart 3.13.7 atau versi Dart 3.x yang lebih baru, sesuai `pubspec.yaml`. Dari folder repo mobile, sambungkan HP Android atau jalankan emulator, lalu jalankan:

```bash
flutter pub get
flutter run
```

Untuk menguji lokasi saat ini dan pencarian barang terdekat, aktifkan lokasi perangkat dan beri izin saat diminta. Pengujian fitur yang memakai data akun juga memerlukan server Django yang menyediakan rute terkait.

Jalankan `flutter test` untuk tes aplikasi atau `flutter test test/widgets/navigation_test.dart` untuk tes navigasi. Di repo Django, jalankan `python manage.py test locations.test_api` untuk tes API lokasi.

## Build dan demo Android

Jalankan `flutter test`, lalu `flutter build apk --release`. Flutter menulis APK ke `build/app/outputs/flutter-apk/app-release.apk`. Workflow `android_release` di `bitrise.yml` memasang Flutter 3.47.9, menjalankan tes, membangun APK, dan mengekspornya sebagai artefak Bitrise.

Untuk demo, gunakan dua akun. Ajukan pesanan gratis dari APK, cari UUID pesanan yang sama pada daftar pesanan masuk di PWS, lalu uji penerimaan dan pengembalian. Untuk sewa, gunakan Midtrans Sandbox dan periksa hasil pembayaran dari detail pesanan. Build APK terhubung ke PWS kelompok setelah API transaksi dideploy.

## Tautan

- [Acuan desain Pinjemin di Figma](https://www.figma.com/design/cIcomyuXpNiIPvk3Wa4gwo/Design-System?node-id=0-1&p=f&t=STwAfPD95yE7Ky2X-0)
- [Unduh APK Pinjemin 1.0.0](https://github.com/pbp-f-kelompok-3/Pinjemin-mobile/releases/download/v1.0.0/pinjemin-android.apk) atau lihat [GitHub Releases](https://github.com/pbp-f-kelompok-3/Pinjemin-mobile/releases).
