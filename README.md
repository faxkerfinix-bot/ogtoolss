# OGTOOLS — Vercel + Supabase

> **PENTING SAAT DEPLOY:** Upload isi folder project ini ke root repository GitHub. `index.html`, `assets/`, `api/`, `config.js`, `package.json`, dan `vercel.json` harus sejajar di root repository. Jangan membuat folder pembungkus `ogtools-project/` di dalam repository. Di Vercel, set **Root Directory** ke `./` (repository root). Jika struktur ini salah, CSS `/assets/style.css` tidak akan ditemukan dan halaman terlihat seperti HTML polos.

Starter project OGTOOLS dengan desain komik OGTOOLS (krem, merah, kuning), halaman intro, login/daftar, dashboard saldo, riwayat transaksi, dan deposit QRIS.

## Stack

- Frontend: HTML, CSS, JavaScript modules
- Hosting + API backend: Vercel Functions
- Auth + database: Supabase Auth + PostgreSQL + RLS
- Payment: Rama Shop API, QRIS

## Struktur folder

```text
ogtools-project/
├── api/
│   ├── _lib/server.js
│   ├── deposit/create.js
│   ├── deposit/status.js
│   └── orders/create.js
├── assets/
│   ├── app.js
│   └── style.css
├── sql/001_setup.sql
├── config.js
├── config.example.js
├── index.html
├── package.json
├── vercel.json
└── .env.example
```

## 1. Siapkan Supabase

1. Buat project di https://supabase.com/dashboard.
2. Buka **SQL Editor**.
3. Jalankan seluruh isi `sql/001_setup.sql`.
4. Buka **Project Settings → API** (atau API Keys pada dashboard terbaru).
5. Salin Project URL dan publishable key/anon key.
6. Isi `config.js`:

```js
window.OG_CONFIG = {
  SUPABASE_URL: "https://PROJECT-REF.supabase.co",
  SUPABASE_ANON_KEY: "PUBLISHABLE_OR_ANON_KEY"
};
```

`config.js` berisi key publik yang memang dipakai browser. Jangan pernah memasukkan `service_role`/secret key ke file ini.

**Auth email:** pada Supabase Authentication → URL Configuration, set Site URL ke domain Vercel kamu dan tambahkan URL preview/production yang diperlukan ke Redirect URLs. Untuk testing cepat, kamu bisa mengatur email confirmation sesuai kebijakan project. Jika verifikasi email aktif, user harus memverifikasi email sebelum login.

## 2. Siapkan environment variables di Vercel

Import repository GitHub ke Vercel, lalu buka Project → Settings → Environment Variables. Tambahkan variabel berikut untuk Development, Preview, dan Production sesuai kebutuhan:

| Variable | Isi |
|---|---|
| `SUPABASE_URL` | Project URL Supabase |
| `SUPABASE_SERVICE_ROLE_KEY` | Secret/service-role key Supabase, server-side only |
| `RAMASHOP_API_KEY` | API Key Rama Shop |

Jangan awali secret dengan `NEXT_PUBLIC_`. Jangan commit file `.env` ke GitHub. Jangan kirim API key ke chat atau menaruhnya di HTML/JavaScript frontend.

## 3. Deploy

1. Upload isi folder ini ke repository GitHub (root repository harus berisi `index.html`, `api/`, `assets/`, dan `package.json`).
2. Import repository ke Vercel.
3. Tambahkan environment variables di atas.
4. Deploy. Setiap push ke branch production akan memicu deployment baru.
5. Setelah deploy, buka domain Vercel dan uji daftar/login.

## 4. Alur deposit QRIS

1. User login melalui Supabase Auth.
2. Browser memanggil `/api/deposit/create` dengan access token.
3. Vercel memvalidasi token user, lalu membuat QRIS di Rama Shop menggunakan API Key server-side.
4. Data deposit disimpan dengan `user_id` pemilik.
5. Browser meminta status melalui `/api/deposit/status` setiap 12 detik.
6. Backend memeriksa status provider. Hanya status `success`/`already` yang memanggil fungsi SQL `og_credit_deposit`.
7. Fungsi SQL mengunci baris deposit dan mengkreditkan saldo satu kali. Status `pending` atau `expired` tidak menambah saldo.

Dokumentasi provider yang menjadi acuan: https://www.ramashop.my.id/docs.html

## 5. Catatan penting sebelum live

- Konfirmasi endpoint dan struktur response API Rama Shop terhadap akun API kamu sebelum transaksi riil. Implementasi mengharapkan `depositId`, `amount`, `totalAmount`, `fee`, `qrImage`, `qrString`, `expiredAt`, serta status `pending/success/already/expired` seperti dokumentasi.
- Status dicek dari backend, bukan dari QR scan di browser. Jangan pernah menambah saldo hanya karena user menekan tombol atau membuka halaman QR.
- Endpoint status diberi jeda minimal 9 detik per deposit untuk mengurangi request berlebih.
- Nominal deposit dibatasi Rp10.000–Rp5.000.000 di backend. Ubah batas ini hanya setelah menyesuaikan kebijakan provider dan risiko bisnis.
- Saldo dan transaksi tidak dapat diubah langsung oleh browser. RLS membatasi pembacaan data berdasarkan user ID. Mutasi hanya melalui Vercel API menggunakan service-role key.
- Pesanan layanan menggunakan RPC database yang mengurangi saldo secara atomik. Layanan yang tersedia sengaja dibatasi pada panduan pemulihan resmi, checklist keamanan akun milik sendiri, dan peninjauan informasi publik/berizin. Tidak ada fitur pelacakan lokasi privat, doxing, pengambilan password/OTP, atau akses akun pihak lain.
- Sebelum dipakai publik, tambahkan kebijakan privasi, syarat layanan, kontak bantuan, rate limiting/WAF di Vercel, monitoring, dan proses refund/support.
- Untuk operasional uang sungguhan, lakukan transaksi uji nominal kecil dan cocokkan catatan saldo provider, deposit, dan saldo user. Pertimbangkan review keamanan independen sebelum membuka akses umum.

## 6. Troubleshooting

- **Konfigurasi Supabase belum diisi:** cek `config.js` dan pastikan URL/key publik benar.
- **Profil tidak ditemukan:** jalankan ulang pengecekan trigger `og_auth_user_created` dan pastikan SQL setup selesai.
- **401 pada API:** login ulang; access token harus dikirim otomatis oleh frontend.
- **503 RAMASHOP_API_KEY:** tambahkan key sebagai environment variable Vercel lalu redeploy.
- **QRIS gagal dibuat:** cek saldo/akses API Rama Shop, API Key, dan response provider pada Vercel Runtime Logs.
- **Pembayaran tidak terdeteksi:** cek apakah provider mengembalikan status `success` atau `already`, lalu periksa Vercel logs. Status provider tidak boleh dipalsukan dari frontend.

## Environment variable lokal

Salin `.env.example` ke `.env.local` hanya untuk pengembangan lokal. Vercel CLI/dev server membaca environment variables lokal sesuai setup. Jangan commit `.env.local`.
# oggtoolsr
