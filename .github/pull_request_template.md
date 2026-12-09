# Template Pull Request — Pinjemin Mobile

> File ini adalah **template otomatis GitHub**. Setiap kali anggota tim membuat Pull Request baru, deskripsi PR akan terisi format ini agar proses *peer review* dan *AI review* konsisten.

## Ringkasan Perubahan
- **Tujuan:** *(tuliskan fitur baru, perbaikan bug, atau refactoring yang dikerjakan)*
- **Perubahan utama:**
  - *(contoh: menambah tombol WhatsApp & fitur rating di Detail Transaksi)*
  - *(contoh: memperbarui unit/widget test terkait)*

## Modul Terkait
- [ ] Manajemen Pengguna
- [ ] Manajemen Kategori
- [ ] Manajemen Barang
- [ ] Manajemen Lokasi
- [ ] Manajemen Transaksi
- [ ] Infrastruktur / Tema / Dokumentasi

## Cara Pengujian
1. Jalankan `flutter test` dan pastikan seluruh test lulus.
2. Uji alur perubahan pada Android Emulator / perangkat Android fisik (mode terang & mode gelap).

## Checklist Sebelum Merge
- [ ] Pesan commit mengikuti format **Conventional Commits** (`feat(...)`, `fix(...)`, `test(...)`, `docs(...)`).
- [ ] `flutter test` lulus seluruhnya tanpa error.
- [ ] Sudah diuji secara visual di Android Emulator / HP Android fisik.
- [ ] Sudah melewati **Peer Code Review** dari minimal 1 anggota tim.
- [ ] Sudah melewati **AI Review** pada Pull Request (GitHub Copilot / CodeRabbit).
