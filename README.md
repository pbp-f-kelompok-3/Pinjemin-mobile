# Pinjemin Mobile

Pinjemin Mobile adalah aplikasi Flutter untuk meminjam dan menyewakan barang antarmahasiswa Universitas Indonesia. Barang yang hanya dibutuhkan sesekali, seperti kabel rol untuk acara atau koper untuk pulang, bisa dipinjam dari mahasiswa lain. Aplikasi ini melanjutkan proyek web Pinjemin dengan tema *Sustainable Living*.

Alurnya dimulai dari masuk dengan SSO UI. Setelah masuk, pengguna bisa melihat dan mengedit profil, mengganti mode akun (**Minjem** / **Minjemin**), mengelola barang dan titik penjemputan, serta membuka riwayat transaksi. Checkout, pembayaran sandbox, dan serah terima pesanan dapat diakses langsung dari aplikasi.

## Anggota Kelompok dan Pembagian Modul

| NPM | Nama | Modul | Halaman awal |
| --- | --- | --- | --- |
| 2506620210 | Roisul Umam | Manajemen Pengguna | Masuk dan Profil |
| 2506587876 | Chelsea Stania Passikha | Manajemen Kategori | Jelajahi Barang |
| 2506607272 | Fauzan Taqiy Santosa | Manajemen Barang | Barang Saya |
| 2506615993 | I Nyoman Yadnya Suta Karmana | Manajemen Lokasi | Lokasi Saya |
| 2506632910 | Alphard Qodaruddin | Manajemen Transaksi | Transaksi |

### Peran Pengguna & Sumber Data
- **Peran / Aktor:**
  1. **Pengunjung (*Guest*):** menelusuri katalog publik, filter/pencarian barang, dan melihat detail barang serta peta area perkiraan tanpa perlu masuk.
  2. **Peminjam (Mode *Minjem*):** masuk lewat SSO UI, mencari barang di sekitar (radius 1–2 km), mengajukan peminjaman, membayar via Midtrans Sandbox, melihat rute penjemputan, menghubungi pemilik via WhatsApp, serta memberi rating & ulasan setelah selesai.
  3. **Pemilik Barang (Mode *Minjemin*):** mengelola titik lokasi penjemputan tersimpan, mendaftarkan/mengedit/menghapus barang, memantau pesanan masuk, menghubungi peminjam via WhatsApp, dan mengonfirmasi pengembalian barang.
  4. **Admin (*Superuser*):** mengelola daftar kategori barang dan moderasi data melalui Django Admin / web.
- **Sumber Dataset:** data kategori barang dan 5 klaster lokasi awal kampus UI Depok berasal dari *seed* awal Django di repo backend; data profil, barang, lokasi tersimpan, transaksi, dan ulasan berasal dari input nyata pengguna pada database PostgreSQL PWS; sedangkan data peta dasar, *reverse geocoding* wilayah, dan rute jalan terpendek bersumber dari **OpenStreetMap**, **Nominatim**, dan **OSRM**.

## Alur CRUD Tiap Modul

Setiap tabel menjelaskan data yang ditambah (*Create*), dibaca (*Read*), diubah (*Update*), dan dihapus (*Delete*), beserta siapa yang bisa melakukannya. Kolom ketersediaan menunjukkan apakah operasi tersebut bisa dilakukan di aplikasi mobile atau melalui situs Pinjemin.

### Manajemen Pengguna

Pengguna masuk dengan SSO UI melalui halaman **Masuk**. Setelah Django membuat atau memulihkan sesi, aplikasi menampilkan beranda dan menyediakan akses ke **Profil**.

| Operasi | Alur dan aturan | Pelaku | Ketersediaan |
| --- | --- | --- | --- |
| **Create** | Pada login SSO UI pertama, Django membuat akun dan profil dari identitas SSO. Pengguna tidak perlu mendaftar lewat formulir terpisah. | Pengguna dan sistem | Mobile dan web melalui SSO UI |
| **Read** | Membuka **Profil** untuk melihat nama, NPM, WhatsApp, titik temu favorit, bio, mode akun, dan kelengkapan profil. Saat aplikasi dibuka kembali, Flutter memeriksa sesi dan memuat profil terbaru. | Pemilik akun | Mobile dan web |
| **Update** | Memperbarui informasi profil (foto profil, nomor WhatsApp, titik temu favorit, dan bio singkat) melalui **Edit profil**, serta beralih antara mode **Minjem** dan **Minjemin** langsung dari Beranda maupun Profil. Nama dan NPM tetap mengikuti data SSO UI. | Pemilik akun | Mobile dan web |
| **Delete** | Menonaktifkan akun selama tidak ada transaksi yang menghalangi. Data akun tetap tersimpan dan login SSO dapat mengaktifkan akun kembali. | Pemilik akun | Web |

Tombol **Keluar** di mobile mengakhiri sesi Django dan membersihkan sesi di perangkat tanpa menghapus akun.

### Manajemen Kategori

Kategori menghubungkan inventaris pemilik dengan pengelompokan barang di katalog. Flutter sudah memakai kategori pada formulir barang maupun halaman **Jelajahi Barang** untuk menelusuri item per kategori.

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

**Lokasi Saya** menyimpan titik penjemputan milik akun. Titik yang tersimpan bisa dipakai kembali ketika pemilik membuat atau mengedit penawaran barang, dengan pratinjau peta langsung dan pilihan otomatis setelah menambah lokasi baru dari formulir barang.

| Operasi | Alur dan aturan | Pelaku | Ketersediaan |
| --- | --- | --- | --- |
| **Create** | Memilih **Tambah lokasi**, mengisi label dan alamat, lalu menentukan koordinat dari peta atau GPS perangkat sebelum menyimpan. | Pemilik akun | Mobile dan web |
| **Read** | Melihat daftar titik penjemputan tersimpan. Mengetuk satu lokasi di **Lokasi Saya** menampilkan nama, alamat, dan pratinjau pin. | Pemilik akun | Mobile dan web |
| **Update** | Memilih **Edit lokasi** untuk memperbarui label, alamat, atau koordinat. Perubahan riwayat ini tidak otomatis mengubah titik yang sudah tercatat pada barang atau pesanan. | Pemilik akun | Mobile dan web |
| **Delete** | Mengonfirmasi **Hapus lokasi**. Django menonaktifkan titik tersebut agar tidak muncul sebagai pilihan aktif, sementara titik yang sudah tercatat pada barang atau pesanan dipertahankan. | Pemilik akun | Mobile dan web |

Di **Beranda**, fitur **Pilih lokasi** menampilkan nama wilayah dari posisi perangkat melalui *location bar* interaktif. Bagian **Barang di dekatmu** memiliki status terkunci (*locked map preview*) hingga pengguna menyalakan lokasi, lalu menampilkan area lingkaran radius **1 km** atau **2 km** beserta perkiraan pin barang terdekat.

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
| Pengguna | `POST /akun/profil/edit/`, `POST /akun/mode/toggle/` | Memperbarui foto/WhatsApp/titik temu/bio dan mengganti mode akun (`renter`/`seller`). |
| Kategori | `GET /barang/api/pilihan/` | Membaca opsi kategori untuk formulir barang. |
| Barang | `GET /barang/api/`, `POST /barang/api/` | Membaca inventaris sendiri dan menambahkan barang. |
| Barang | `GET`, `PATCH`, `DELETE /barang/api/{id}/` | Membuka detail, memperbarui, dan menghapus barang sendiri. |
| Lokasi | `GET`, `POST /api/lokasi-penjemputan/` | Membaca daftar dan menyimpan titik penjemputan. |
| Lokasi | `PATCH`, `DELETE /api/lokasi-penjemputan/{id}/` | Memperbarui dan menonaktifkan titik penjemputan. |
| Lokasi | `POST /lokasi/terkini/`, `GET /api/barang-terdekat/` | Mencari nama wilayah dan barang dalam radius tertentu. |
| Transaksi | `GET`, `POST /api/pesanan/` | Memuat riwayat menurut peran dan menyimpan draft. |
| Transaksi | `GET`, `PATCH`, `DELETE /api/pesanan/{uuid}/` | Membaca detail, mengubah jadwal, atau menghapus draft. |
| Transaksi | `POST /api/pesanan/{uuid}/{aksi}/` | Aksi `submit`, `cancel`, `pay`, `check-payment`, `receive`, dan `return`, sesuai peran dan status. |

**SSO UI** menangani autentikasi pengguna melalui WebView. **OpenStreetMap** menyediakan peta dasar untuk pratinjau lokasi, penempatan pin, radius pencarian 1–2 km, dan pencarian barang terdekat.

### Arsitektur, Keandalan API, dan UX Lanjutan
- **Backend REST API (Django & DRF):** dilengkapi *rate-limiting* (`AnonRateThrottle` 120/menit, `UserRateThrottle` 300/menit), *global error handler* (`pinjemin.api_exceptions.custom_exception_handler`) untuk format JSON error yang seragam, serta dokumentasi OpenAPI 3.0 otomatis di `GET /api/schema/`, `GET /api/docs/` (**Swagger UI**), dan `GET /api/redoc/` (**ReDoc**).
- **Navigasi & Transisi Halus:** rute terpusat melalui `AppRouter` (`lib/routes/app_router.dart`) dan `PinjeminPageTransitionsBuilder` (*fade + slide* berbasis `Curves.easeOutCubic`).
- **Dual-Mode Dinamis (Minjem ↔ Minjemin):** pergantian mode di Beranda, Profil, maupun Sidebar mengubah prioritas menu navigasi, membuka **Dasbor Minjemin** di Beranda untuk pemilik barang, serta otomatis mengarahkan halaman **Transaksi** ke tab **Pesanan Masuk** atau **Pesanan Saya** sesuai peran aktif.
- **Mode Gelap & Mode Terang (`ThemeProvider`):** toggle tema di sidebar (`LeftDrawer`) yang tersimpan ke `SharedPreferences`, palet gelap ramah mata (`#111215` background, `#191B20` surface, aksen kuning hangat `#F3D43B`), logo AppBar adaptif (`logo_on_dark.png`), serta filter peta gelap otomatis pada `TileLayer` OpenStreetMap.
- **Responsif Mobile & Tablet:** tata letak adaptif (`LayoutBuilder`) pada **Beranda** dan **Lokasi Saya** (*master-detail* 2 panel pada layar `>= 840 px`), serta animasi transisi mulus (`AnimatedSize`, `AnimatedSwitcher`).
- **Offline Cache, Optimistic UI & Debouncing:** `LocationApi` menyimpan cache daftar lokasi tersimpan secara persisten (`SharedPreferences`) lengkap dengan banner *offline* saat koneksi terputus, penghapusan lokasi di **Lokasi Saya** memakai *optimistic UI update* (langsung diperbarui di layar dan di-rollback bila server gagal) serta mendukung gestur *swipe-to-delete* (`Dismissible`), pencarian lokasi menggunakan *debounce* 300 ms, dan halaman detail barang/transaksi dilengkapi peta rute terpendek (**OSRM + fallback algoritma Dijkstra**), tombol **Hubungi via WhatsApp**, serta fitur **Rating & Ulasan** setelah transaksi selesai.

## Pratinjau Aplikasi

| Masuk SSO UI | Beranda & Barang di Dekatmu | Tambah Barang & Peta |
| :---: | :---: | :---: |
| <img src="docs/screenshots/01-login-sso.jpg" alt="Masuk SSO UI Pinjemin" width="220" /> | <img src="docs/screenshots/02-beranda-nearby.jpg" alt="Beranda dan Barang di Dekatmu" width="220" /> | <img src="docs/screenshots/03-tambah-barang-peta.jpg" alt="Tambah Barang dengan Pratinjau Peta" width="220" /> |

| Profil & Mode Akun | Reputasi & Ulasan |
| :---: | :---: |
| <img src="docs/screenshots/04-profil-mode.jpg" alt="Profil dan Mode Akun Pinjemin" width="220" /> | <img src="docs/screenshots/05-profil-ulasan.jpg" alt="Reputasi dan Ulasan Pinjemin" width="220" /> |

## Transparansi Penggunaan AI & Tinjauan Teknis Tim

Dalam pengembangan Pinjemin Mobile, tim tetap memegang penuh rancangan arsitektur, alur bisnis, integrasi modul, serta pengujian pada perangkat Android nyata. Asisten AI digunakan secara selektif sebagai *pair programmer* untuk mempercepat penulisan *boilerplate*, eksplorasi opsi refactoring, penyusunan skrip *mockup* Figma, dan penyusunan kerangka awal *unit/widget test*.

### Alat & Model AI yang Digunakan
| Alat / Platform | Model Spesifik | Peran Terbatas dalam Pengembangan |
| --- | --- | --- |
| **Antigravity** | **Neon** & **Carbon** | Membantu iterasi *layout* UI responsif (mobile/tablet), draf integrasi peta OpenStreetMap & rute OSRM/Dijkstra, penyusunan skrip *mockup* Figma (`use_figma`), serta draf awal *widget test*. |
| **Claude** | **Opus** | Membantu perancangan dan *refactoring* logika modul, audit *edge case* pada alur API/serializer Django–Flutter, serta penyusunan kasus uji. |
| **GitHub Copilot** | Copilot Code Review & Autocomplete | Membantu *autocomplete* sintaks rutin dan sebagai *AI Review* tambahan pada Pull Request sebelum *peer review* oleh anggota tim. |

### Strategi Prompting & Verifikasi Manual Tim
- **Konteks terarah dan berbasis spesifikasi tim:** setiap interaksi AI dibatasi pada skema endpoint Django, *Design System* Figma, dan aturan privasi kelompok—bukan *generate* mentah satu fitur utuh.
- **Validasi berlapis sebelum *merge*:** setiap baris kode yang dibantu AI selalu kami tinjau ulang secara manual, diuji dengan `flutter test` dan `manage.py test`, dicek langsung di HP Android / Emulator (termasuk mode terang & gelap), serta melewati *peer review* sebelum masuk ke branch `main`.

### Keterbatasan AI yang Ditemukan & Perbaikan Manual Tim
1. **Desain Awal Terlalu Generik & Placeholder:**
   - *Masalah:* keluaran awal AI untuk Beranda memakai gradasi dan elemen dekoratif generik, sedangkan fitur ganti mode (*Minjem/Minjemin*) awalnya hanya mengganti label teks tanpa mengubah alur pengguna.
   - *Analisis & Perbaikan Tim:* kami merombak Beranda agar memakai palet bersih khas Pinjemin, merancang **Dasbor Minjemin** khusus pemilik barang, dan menghubungkan status mode ke prioritas *drawer* serta tab awal di **Transaksi**.
2. **Kontras Mode Gelap & Peta Silau:**
   - *Masalah:* implementasi mode gelap awal terasa datar (latar dan kartu sama-sama `#1C1E24`) dan tile OpenStreetMap tampil putih terang di tengah layar gelap.
   - *Analisis & Perbaikan Tim:* kami memisahkan hierarki latar `#111215` vs kartu `#191B20`, menyesuaikan aksen kuning ke `#F3D43B` agar nyaman di mata, dan membungkus `TileLayer` dengan `ColorFilter.matrix` gelap tanpa mengubah warna pin maupun garis rute.
3. **Aturan Privasi Lokasi & Perilaku Server PWS:**
   - *Masalah:* draf awal sempat menampilkan label lokasi tersimpan milik pemilik secara mentah di katalog publik serta belum memperhitungkan filesystem PWS yang *ephemeral* (foto hilang setelah container restart/redeploy).
   - *Analisis & Perbaikan Tim:* tim menyelaraskan aturan privasi lintas branch agar katalog publik hanya menampilkan nama kawasan umum (*public zone*) tanpa membocorkan nama kost/alamat privat, serta memindahkan penyimpanan media PWS ke PostgreSQL (`DatabaseMediaStorage`).
4. **Bug Layout, Breakpoint, State Flutter, dan Test Harness:**
   - *Overflow & widget tree:* overlay kunci peta (`_LockedMapPreview`) sempat memicu *bottom overflow 8 px* (diperbaiki dengan `ConstrainedBox(minHeight: 204)`), `SimpleAttributionWidget` diganti ke `RichAttributionWidget`, dan kartu `NearbyItemsSection` dipindah ke `Material` agar *ink splash* `ListTile` tidak tertutup `DecoratedBox`.
   - *Breakpoint tablet vs test harness:* breakpoint `720 px` membuat viewport default `flutter test` (`800x600`) masuk ke mode 2 kolom; tim menaikkannya ke standar Material 3 *Expanded* (`>= 840 px`), serta memisahkan perilaku *auto-location* & fallback web agar tidak memicu *timeout* pada `WidgetTester`.
   - *Sinkronisasi Git & konflik merge:* konflik penggabungan antarbranch (seperti pembungkusan `privateRequest(...)` pada `pickup_location_form.dart` dan sanitasi karakter UTF-8) diselesaikan dan diverifikasi manual sebelum *Pull Request*.

## Menjalankan Aplikasi Secara Lokal

Gunakan Flutter SDK yang menyertakan Dart 3.13.7 atau versi Dart 3.x yang lebih baru, sesuai `pubspec.yaml`.

> **Penting untuk pengujian penuh (termasuk login SSO UI):** Jalankan aplikasi pada **Android Emulator** atau **HP Android fisik** (jangan melalui target `Chrome` / Flutter Web atau Windows desktop). Alur masuk SSO UI memakai *WebView* native untuk menangkap *callback* tiket CAS dan menyimpan cookie sesi Django ke server PWS; selain itu, fitur GPS lokasi perangkat (`geolocator`), peta rute terpendek, dan unggah foto juga dirancang untuk lingkungan Android.

Dari folder repo mobile, pastikan perangkat atau emulator sudah terdeteksi (`flutter devices`), lalu jalankan:

```bash
flutter pub get
flutter run
```

Catatan saat pengujian di perangkat:
- **HP Android fisik:** aktifkan *Developer Options* dan *USB Debugging* (mode USB *File Transfer / MTP*) atau gunakan *Wireless Debugging* di Android 11+.
- **Android Emulator:** untuk menguji fitur **Pilih lokasi**, **Barang di dekatmu**, dan **rute terpendek**, atur koordinat simulasi (misalnya sekitar Kampus UI Depok: `-6.3621, 106.8279`) melalui menu *Extended Controls (`...`) → Location* pada emulator, lalu beri izin lokasi saat aplikasi memintanya.

Pengujian fitur yang memakai data akun juga memerlukan server Django yang menyediakan rute terkait.

Jalankan `flutter test` untuk seluruh unit & widget test Flutter (mencakup navigasi, mode gelap/terang, pencarian lokasi *debounced*, *swipe-to-delete*, *cache offline*, *optimistic delete*, rute Dijkstra/OSRM, serta layout responsif). Di repo Django, jalankan `python manage.py test pinjemin.test_api_infra locations.test_api accounts.test_api barang` untuk menguji API, dokumentasi OpenAPI, penyimpanan media, dan *global error handler*.

## Build dan demo Android

Jalankan `flutter test`, lalu `flutter build apk --release`. Flutter menulis APK ke `build/app/outputs/flutter-apk/app-release.apk`. Workflow `android_release` di `bitrise.yml` memasang Flutter 3.47.9, menjalankan tes, membangun APK, dan mengekspornya sebagai artefak Bitrise.

Untuk demo, gunakan dua akun. Ajukan pesanan gratis dari APK, cari UUID pesanan yang sama pada daftar pesanan masuk di PWS, lalu uji penerimaan dan pengembalian. Untuk sewa, gunakan Midtrans Sandbox dan periksa hasil pembayaran dari detail pesanan. Build APK terhubung ke PWS kelompok setelah API transaksi dideploy.

## Tautan Penting

| Kategori | Tautan |
| --- | --- |
| **Aplikasi Web & Backend (PWS)** | [roisul-umam-pinjemin.pws.cs.ui.ac.id](https://roisul-umam-pinjemin.pws.cs.ui.ac.id) |
| **Install APK via Bitrise** | [Halaman Instalasi Publik Bitrise (APK v1.1.0)](https://app.bitrise.io/app/72b55dea-f5bb-46f8-b972-8fc6c1cc9bf1/installable-artifacts/4d9691e0ea3fea11/public-install-page/f0717d075141d6673353b6c9656ff652) |
| **GitHub Actions & Releases** | [GitHub Actions (CI/CD APK)](https://github.com/pbp-f-kelompok-3/Pinjemin-mobile/actions) · [GitHub Releases](https://github.com/pbp-f-kelompok-3/Pinjemin-mobile/releases) |
| **Video Promosi** | [YouTube — Pinjemin Mobile](https://youtu.be/aixCYinVSMU) |
| **Desain UI/UX** | [Figma — Design System & Mockup Pinjemin](https://www.figma.com/design/cIcomyuXpNiIPvk3Wa4gwo/Design-System?node-id=0-1&p=f&t=STwAfPD95yE7Ky2X-0) |
