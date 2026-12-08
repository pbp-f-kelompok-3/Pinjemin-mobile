// Help Center text, kept in sync by hand with the web page
// (templates/help_center/help.html in the Django repo). Only the Customer
// Care link comes from the server, through HelpCenterApi.

class HelpStep {
  const HelpStep(this.title, this.body);

  final String title;
  final String body;
}

class PolicySection {
  const PolicySection(this.title, {this.intro, this.points = const []});

  final String title;
  final String? intro;
  final List<String> points;
}

class FaqItem {
  const FaqItem(this.question, this.answer);

  final String question;
  final String answer;
}

const borrowSteps = [
  HelpStep(
    'Masuk dengan SSO UI',
    'Login pakai akun SSO UI. Nama dan NPM kamu terisi otomatis, jadi tidak '
        'perlu unggah KTM.',
  ),
  HelpStep(
    'Pilih barang dan jadwal',
    'Buka barang dari katalog, tentukan tanggal mulai dan durasi, lalu ajukan '
        'pesanan. Jadwal mulai paling cepat 24 jam dari sekarang.',
  ),
  HelpStep(
    'Bayar kalau barangnya disewa',
    'Pesanan sewa dibayar lewat Midtrans paling lambat 30 menit setelah '
        'diajukan. Kalau lewat, pesanan batal otomatis. Pesanan barang gratis '
        'langsung terkonfirmasi.',
  ),
  HelpStep(
    'Ambil barang di titik temu',
    'Detail pesanan menampilkan titik temu dan WhatsApp pemilik. Setelah barang '
        'ada di tanganmu, konfirmasi bahwa barang sudah diterima.',
  ),
  HelpStep(
    'Kembalikan dan beri ulasan',
    'Kembalikan barang sesuai jadwal. Setelah pemilik mengonfirmasi '
        'pengembalian, kamu bisa memberi rating 1 sampai 5 bintang.',
  ),
];

const lendSteps = [
  HelpStep(
    'Pilih mode Minjemin',
    'Ganti mode di profilmu ke Minjemin, supaya profilmu menampilkan barang '
        'yang kamu tawarkan.',
  ),
  HelpStep(
    'Tambah barang',
    'Tekan Sewakan, lalu isi foto, nama, deskripsi, kategori, dan titik temu. '
        'Pilih gratis atau sewa dengan tarif per hari.',
  ),
  HelpStep(
    'Pantau pesanan masuk',
    'Pesanan sewa terkonfirmasi setelah peminjam membayar, pesanan gratis '
        'langsung terkonfirmasi.',
  ),
  HelpStep(
    'Serahkan barang',
    'Temui peminjam di titik temu dan cek kondisi barang bersama. Setelah itu '
        'peminjam mengonfirmasi barang sudah diterima.',
  ),
  HelpStep(
    'Konfirmasi pengembalian',
    'Saat barang kembali, cek lagi kondisinya, lalu konfirmasi pengembalian di '
        'detail pesanan. Ulasan dari peminjam masuk ke reputasimu.',
  ),
];

const policyUpdatedAt = 'Terakhir diperbarui 7 Desember 2026';

const policyIntro =
    'Pinjemin khusus untuk mahasiswa Universitas Indonesia. Dengan memakai '
    'Pinjemin, kamu menyetujui ketentuan di bawah ini.';

const policySections = [
  PolicySection(
    'Akun dan identitas',
    intro: 'Akun Pinjemin hanya bisa dibuat dan dipakai lewat SSO UI. Pinjemin '
        'tidak pernah menyimpan kata sandi SSO kamu.',
    points: [
      'Satu mahasiswa hanya punya satu akun.',
      'Jangan bagikan akun atau akses login ke orang lain.',
    ],
  ),
  PolicySection(
    'Data yang kami simpan',
    points: [
      'Dari SSO UI: nama, NPM, dan kode organisasi.',
      'Dari kamu: nomor WhatsApp, titik temu favorit, bio, foto profil, dan mode '
          'yang kamu pilih.',
      'Profil publikmu menampilkan nama, foto, angkatan, bio, titik temu favorit, '
          'reputasi, dan barang aktifmu. NPM hanya tampil sebagian dan nomor '
          'WhatsApp tidak ditampilkan.',
      'Nomor WhatsApp hanya terlihat oleh pemilik dan peminjam di pesanan yang '
          'sama, setelah pesanan diajukan.',
      'Kamu bisa menonaktifkan akunmu. Login lagi dengan SSO UI untuk '
          'mengaktifkannya kembali.',
    ],
  ),
  PolicySection(
    'Barang yang boleh ditawarkan',
    intro: 'Boleh: kebutuhan kuliah, kegiatan organisasi atau kampus, '
        'perlengkapan kos, alat elektronik, koper, sampai pakaian formal atau jas '
        'sidang. Dilarang:',
    points: [
      'Narkotika, obat-obatan terlarang, dan minuman beralkohol.',
      'Senjata tajam, senjata api, atau bahan peledak.',
      'Dokumen pribadi resmi (KTP, SIM, KTM asli) atau barang bernilai sangat '
          'tinggi yang berisiko besar.',
      'Barang ilegal, bajakan, atau yang melanggar hukum dan norma kampus.',
    ],
  ),
  PolicySection(
    'Transaksi dan serah terima',
    points: [
      'Ajukan dan bayar pesanan lewat Pinjemin supaya jadwal dan pembayarannya '
          'tercatat.',
      'Serah terima dilakukan di titik temu yang tercantum di halaman barang dan '
          'detail pesanan.',
      'Cek kondisi barang bersama sebelum dan sesudah masa pinjam.',
      'Peminjam mengonfirmasi barang diterima, lalu pemilik mengonfirmasi '
          'pengembalian di detail pesanan.',
    ],
  ),
  PolicySection(
    'Kerusakan dan keterlambatan',
    points: [
      'Peminjam bertanggung jawab atas barang selama masa pinjam, termasuk '
          'kerusakan atau kehilangan di luar pemakaian wajar.',
      'Kalau bakal telat mengembalikan, kabari pemilik sebelum masa pinjam habis.',
      'Kerusakan yang sudah ada sebelum masa pinjam dicatat saat cek barang '
          'bersama.',
    ],
  ),
  PolicySection(
    'Sanksi dan sengketa',
    points: [
      'Pelanggaran bisa berujung pada penonaktifan akun oleh pengelola.',
      'Kalau ada sengketa, hubungi Customer Care Pinjemin.',
      'Penyelesaian sengketa mengacu pada riwayat pesanan dan bukti foto dari '
          'kedua pihak.',
    ],
  ),
];

const faqItems = [
  FaqItem(
    'Siapa saja yang bisa pakai Pinjemin?',
    'Semua mahasiswa UI. Masuk dengan akun SSO UI, lalu isi nomor WhatsApp aktif '
        'saat pertama kali masuk.',
  ),
  FaqItem(
    'Kenapa jadwal mulai paling cepat besok?',
    'Pemilik butuh waktu menyiapkan barang. Jadwal mulai paling cepat 24 jam '
        'dari sekarang, atau 24 jam 30 menit untuk barang sewa karena ada waktu '
        'bayar.',
  ),
  FaqItem(
    'Berapa lama batas waktu bayar?',
    '30 menit sejak pesanan diajukan. Kalau lewat, pesanan batal otomatis dan '
        'jadwalnya terbuka lagi untuk orang lain.',
  ),
  FaqItem(
    'Kapan nomor WhatsApp pemilik terlihat?',
    'Setelah pesanan diajukan. Nomor pemilik muncul di detail pesanan, begitu '
        'juga nomormu di sisi pemilik. Orang di luar pesanan itu tidak bisa '
        'melihatnya.',
  ),
  FaqItem(
    'Bisakah pesanan yang sudah dibayar dibatalkan?',
    'Bisa, selama jadwal pinjam belum mulai dan barang belum kamu terima. Buka '
        'detail pesanan, lalu batalkan pesanannya. Pembayaran yang sudah berhasil '
        'akan diperiksa untuk pengembalian dana.',
  ),
  FaqItem(
    'Bagaimana kalau barang pinjaman rusak?',
    'Kabari pemilik secepatnya lewat WhatsApp di detail pesanan dan sepakati '
        'perbaikan atau penggantiannya. Kalau tidak ketemu jalan keluar, hubungi '
        'Customer Care Pinjemin.',
  ),
  FaqItem(
    'Bagaimana rating di profil dihitung?',
    'Rating adalah rata-rata bintang dari ulasan peminjam untuk barang yang kamu '
        'pinjamkan. Ulasan baru bisa diberikan setelah pesanan selesai, jadi '
        'rating bisa naik atau turun di tiap transaksi.',
  ),
];
