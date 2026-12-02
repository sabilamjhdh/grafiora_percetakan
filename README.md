# Solo Percetakan

## Runtime Supabase (Terbaru)

Aplikasi sekarang menggunakan Supabase Auth, PostgreSQL dan Storage privat.
Instruksi backend lokal di bawah hanya arsip versi lama, bukan runtime aktif.
Data lokal lama dipertahankan dan tidak diimpor otomatis.

1. Cadangkan database, lalu jalankan seluruh `supabase/20261019_runtime.sql`
   melalui SQL Editor proyek. Jangan jalankan ulang `schema.sql` lama.
2. Periksa akun admin di Authentication > Users. Akun lokal tidak otomatis
   menjadi akun Supabase. Petunjuk role ada di `supabase/README.md`.
3. Deploy Edge Function sesuai `supabase/functions/README.md` untuk pembuatan
   akun dari panel admin. Jangan taruh service-role key di frontend.
4. Atur URL situs dan redirect `reset-password.html` di Authentication > URL
   Configuration sesuai alamat lokal/domain Anda.
5. Buka `index.html` melalui Live Server. Alternatif: `node server.cjs`, lalu
   buka http://127.0.0.1:5174. Node hanya menyajikan file statis; API lokal mati.

SQL sudah diuji lokal tetapi belum diterapkan ke cloud. Migrasi membutuhkan
akses pemilik proyek. Jangan mengirim kunci rahasia melalui chat.
Koneksi internet dibutuhkan. Pembayaran tetap verifikasi manual, bukan
penarikan dana otomatis. Konfigurasikan rekening/e-wallet/QRIS toko sebenarnya.
Cadangkan database dan Storage melalui fasilitas Supabase.

Uji transport: `node --test tests/supabase-api.test.mjs`.
Uji SQL dan batasannya dijelaskan di `supabase/README.md`.

## Arsip Versi Lokal (Tidak Digunakan Browser)

Aplikasi pelanggan dan admin dengan server Node.js, sesi login cookie HttpOnly,
kata sandi scrypt, penyimpanan permanen, dan unggah berkas privat.

## Menjalankan

Gunakan Node.js 22 atau lebih baru. Buka terminal di folder ini:

```powershell
$env:PORT = '5174'
node server.cjs
```

Buka http://127.0.0.1:5174. Pada Windows, `start-solo.cmd` menjalankan perintah
yang sama. Live Server atau membuka HTML langsung tidak menjalankan backend.

Admin awal: `adminSP@gmail.com`, kata sandi `adminpercetakan`.
Ganti kata sandi melalui pengaturan akun sebelum dipakai bersama orang lain.
Akun yang dibuat pada versi demo browser atau Supabase lama tidak otomatis
dipindahkan ke backend ini. Akun pelanggan baru dibuat lewat Daftar Akun.

## Alur Transaksi

- Pelanggan memilih produk, spesifikasi, jumlah paket, dan mengunggah desain.
- Keranjang menghitung produk yang dicentang. Harga dihitung ulang oleh server.
- Checkout memilih ambil di toko atau dikirim, lalu mengajukan pembayaran DP.
- Transfer/e-wallet/QRIS membutuhkan bukti pembayaran. Admin memeriksa penerimaan
  dana di rekening/penyedia pembayaran sebelum mengonfirmasi DP.
- Pesanan baru dapat diproses setelah DP dikonfirmasi. Pembatalan hanya tersedia
  sebelum diproses. Riwayat dan notifikasi dipisahkan berdasarkan akun.
- Pelunasan diajukan melalui tombol pada detail pesanan. Admin memverifikasi
  penerimaan dana. Pengiriman dan penyelesaian memerlukan pelunasan terkonfirmasi.
- Tunai hanya untuk pengambilan di toko dan dicatat admin setelah uang diterima.
- Pelanggan dapat mengulas pesanan selesai dan lunas; admin memoderasi ulasan.

Metode non-tunai awalnya nonaktif. Isi tujuan rekening/e-wallet atau URL gambar
QRIS milik toko yang benar melalui menu Gateway, lalu aktifkan. Aplikasi ini
mendukung verifikasi manual, bukan penarikan dana otomatis. Jangan masukkan
API key rahasia ke formulir gateway. Integrasi otomatis membutuhkan layanan
payment gateway resmi, kredensial server, dan webhook yang belum dikonfigurasi.

## Data dan Operasional

Data disimpan di `../.solo-percetakan-data/database.json`; berkas desain dan
bukti pembayaran disimpan di folder yang sama dengan ID acak. Direktori ini
tidak disajikan sebagai file publik. Pengguna hanya bisa mengunduh berkasnya;
admin dapat mengunduh berkas pelanggan untuk produksi/verifikasi.

Matikan server sebelum mencadangkan seluruh folder data. Simpan cadangan di
lokasi privat. Untuk memulihkan, hentikan server dan pulihkan folder data secara
utuh. `DATA_DIR` dapat diarahkan ke lokasi penyimpanan lain. Jalankan satu
proses server untuk satu folder data; backend JSON ini untuk operasional lokal
skala kecil, bukan beberapa server paralel.

Produk, stok, pemakaian bahan, metode pembayaran, pengguna, notifikasi, ulasan,
dan laporan dikelola dari admin. Stok/transaksi/ulasan awal kosong, bukan data
contoh. Produk awal adalah katalog dasar; sesuaikan harga dan spesifikasi toko.
Simpan perubahan sebelum berpindah halaman. Konflik pembaruan pesanan ditolak;
muat ulang data dan ulangi perubahan setelah memeriksa status terbaru.

`supabase/schema.sql` merupakan rancangan/migrasi alternatif sesuai UML.
Runtime saat ini menggunakan backend Node.js di atas, bukan tabel Supabase.
SQL belum diuji pada proyek Supabase pengguna. Jangan menjalankan migrasi pada
database berisi data tanpa meninjau dan mencadangkannya terlebih dahulu.

## Pengujian

```powershell
node --test tests/server.test.cjs
```

Pengujian memakai folder sementara, mencakup autentikasi, hak akses, pemisahan
akun, harga server, unggah privat, aturan pembayaran/pengiriman, konflik data,
dan penyimpanan setelah server dimulai ulang.

Untuk akses internet, diperlukan hosting Node.js yang selalu aktif, HTTPS,
`COOKIE_SECURE=1`, `APP_ORIGIN` sesuai domain, dan pencadangan rutin. Pengiriman
email/reset email, OAuth Google, pembayaran otomatis, dan integrasi kurir belum
terhubung. Pemulihan akun lokal memerlukan bantuan admin; jangan menganggap
layanan eksternal tersebut sudah aktif.


## Susunan folder proyek

- `index.html`, `login.html`, `register.html`, `dashboard.html`, `admin.html`, dan `reset-password.html`: halaman utama, tetap di folder akar agar alamat halaman tidak berubah.
- `js/`: modul JavaScript dan konfigurasi koneksi Supabase.
- `css/`: stylesheet halaman pelanggan dan admin.
- `assets/`: gambar dan logo.
- `supabase/`: SQL database dan Edge Functions.
- `tests/`: pengujian aplikasi.
- `tmp/`: hasil sementara pengujian.
- `server.cjs` dan `start-solo.cmd`: server lokal opsional dan peluncurnya.

Buka `index.html` melalui Live Server dari folder proyek ini. Referensi modul, stylesheet, dan gambar telah disesuaikan dengan susunan di atas.
