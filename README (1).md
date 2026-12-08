# YongCoffe

[![CI-CD](https://github.com/khairulfalah/YongCoffe/actions/workflows/ci-cd.yml/badge.svg)](https://github.com/khairulfalah/YongCoffe/actions/workflows/ci-cd.yml)

Toko kopi online sederhana yang saya bangun dengan Laravel. Untuk capstone project **Cloud Full-Stack Deployment** ini, aplikasinya saya bungkus dengan Docker, saya jalankan di VPS Rumahweb, dan saya deploy otomatis lewat GitHub Actions. Kondisi server dan aplikasinya bisa dipantau lewat dashboard Grafana.

| | |
|---|---|
| Aplikasi (live) | http://203.175.11.4 |
| Repository | https://github.com/khairulfalah/YongCoffe |
| Penulis | Khairul Falah |

## Daftar isi

1. [Latar belakang](#latar-belakang)
2. [Ringkasan hasil](#ringkasan-hasil)
3. [Teknologi yang dipakai](#teknologi-yang-dipakai)
4. [Arsitektur](#arsitektur)
5. [Isi repository](#isi-repository)
6. [Menjalankan di komputer sendiri](#menjalankan-di-komputer-sendiri)
7. [Server (VPS Rumahweb)](#server-vps-rumahweb)
8. [Pipeline CI/CD](#pipeline-cicd)
9. [Monitoring dan log](#monitoring-dan-log)
10. [Keamanan](#keamanan)
11. [Kendala yang saya temui](#kendala-yang-saya-temui)
12. [Yang belum saya kerjakan](#yang-belum-saya-kerjakan)
13. [Bukti hasil (screenshot)](#bukti-hasil-screenshot)

## Latar belakang

Aplikasi YongCoffe sudah lebih dulu saya buat dan awalnya hanya berjalan di XAMPP di laptop saya. Di capstone ini saya tidak menambah fitur. Pekerjaan saya ada di bagian setelah kode selesai: memindahkan aplikasi ke Docker, menjalankannya di server sungguhan, mengotomatiskan proses deploy-nya, lalu memasang monitoring supaya saya tahu kalau ada yang bermasalah.

Aplikasinya punya katalog produk kopi, keranjang belanja, login pengguna, dan checkout.

## Ringkasan hasil

Ketentuan capstone dan bukti yang saya punya:

| Ketentuan | Yang saya kerjakan | Bukti |
|---|---|---|
| Deploy ke cloud, bisa diakses lewat IP atau domain | Aplikasi berjalan di VPS Rumahweb dan bisa dibuka di http://203.175.11.4 | [Screenshot aplikasi](#aplikasi-di-vps) |
| Pipeline CI/CD (build, test, deploy) | GitHub Actions dengan tiga tahap: test, build, deploy | [Screenshot pipeline](#pipeline-cicd-1) |
| Monitoring: log dan minimal satu dashboard | Dashboard Grafana, Prometheus, dan log container | [Screenshot monitoring](#monitoring-dan-log-1) |
| README | Dokumen ini | |
| Keamanan (opsional) | Secret di GitHub Secrets, login server dengan kunci SSH, port monitoring tidak dibuka ke publik | [Screenshot keamanan](#keamanan-1) |
| Scaling (opsional) | Belum saya kerjakan, alasannya ada di bagian [Yang belum saya kerjakan](#yang-belum-saya-kerjakan) | |

## Teknologi yang dipakai

| Bagian | Yang dipakai |
|---|---|
| Aplikasi | Laravel (PHP 7.4) dengan Apache |
| Database | MySQL 8.0 |
| Container | Docker dan Docker Compose |
| Reverse proxy | Caddy |
| CI/CD | GitHub Actions |
| Server | VPS dari Rumahweb [ISI: nama paket, sistem operasi, jumlah CPU, RAM, dan disk] |
| Monitoring | Prometheus, Grafana, cAdvisor, node-exporter, blackbox exporter |

Semuanya berjalan sebagai 8 container di satu server.

## Arsitektur

```
Pengguna (browser)
      |
      v
    Caddy -----> App Laravel (Apache, port 8080 di dalam container)
                       |
                       v
                  MySQL 8.0

Developer (git push ke main)
      |
      v
GitHub Actions:  test --> build --> deploy (SSH ke VPS)

Prometheus <-- cAdvisor         (CPU dan memori tiap container)
           <-- node-exporter    (CPU, RAM, disk server)
           <-- blackbox exporter (cek /healthz aplikasi)
      |
      v
   Grafana (dashboard)
```

## Isi repository

| Lokasi | Fungsinya |
|---|---|
| `Dockerfile` | Image aplikasi, dibuat dalam tiga tahap: pasang dependensi Composer, build aset front-end, lalu image akhir PHP + Apache |
| `docker/` | Konfigurasi Apache, PHP, dan `entrypoint.sh` yang dijalankan saat container menyala |
| `docker-compose.local.yml` | Untuk mencoba semuanya di laptop |
| `deploy/` | Skrip dan konfigurasi untuk server |
| `.github/workflows/ci-cd.yml` | Pipeline CI/CD |
| `.env.local.example` | Contoh isi environment untuk lokal. File `.env` yang asli tidak ikut ke Git |

## Menjalankan di komputer sendiri

Butuh Docker Desktop.

```bash
cp .env.local.example .env.local
docker compose -f docker-compose.local.yml --env-file .env.local up -d --build
docker compose -f docker-compose.local.yml exec app php artisan key:generate --show
```

Hasil perintah terakhir saya salin ke `APP_KEY` di `.env.local`, lalu:

```bash
docker compose -f docker-compose.local.yml --env-file .env.local up -d
docker compose -f docker-compose.local.yml exec app php artisan migrate --force
```

Aplikasi bisa dibuka di http://localhost:8080.

## Server (VPS Rumahweb)

Saya memakai VPS dari [Rumahweb](https://www.rumahweb.com) sebagai servernya. Setelah VPS aktif, saya menyiapkannya dengan skrip `deploy/server-setup.sh` [ISI: sesuaikan dengan yang benar-benar saya jalankan]. Skrip itu memasang Docker, membuat swap supaya memori tidak mudah habis, menyalakan firewall, dan membuat folder `/opt/ecommerce` tempat semua file Compose disimpan.

Saya masuk ke server dengan kunci SSH, bukan password:

```bash
ssh -i ~/.ssh/NAMA_KUNCI deploy@203.175.11.4
```

Perintah yang paling sering saya pakai di server:

```bash
cd /opt/ecommerce
docker compose ps                      # cek semua container berjalan
docker compose logs --tail=50 app      # lihat log aplikasi
docker compose restart app             # restart aplikasi
docker stats --no-stream               # lihat pemakaian CPU dan memori
```

## Pipeline CI/CD

Pipeline ada di `.github/workflows/ci-cd.yml` dan berjalan setiap ada push ke branch `main`. Ada tiga tahap yang berurutan, dan tahap berikutnya hanya jalan kalau tahap sebelumnya berhasil:

1. **test**: memasang dependensi dan menjalankan tes.
2. **build**: membangun image Docker dari `Dockerfile`.
3. **deploy**: masuk ke VPS lewat SSH, lalu memperbarui container [ISI: jelaskan singkat caranya, misalnya image di-push ke registry lalu ditarik oleh server, atau server yang build sendiri].

Data rahasia seperti alamat server, user SSH, dan kunci SSH disimpan di GitHub Secrets (**Settings > Secrets and variables > Actions**), jadi tidak ada di dalam kode. Nama secret yang dipakai: [ISI: nama-nama secret di workflow, tanpa isinya].

## Monitoring dan log

Prometheus mengambil data dari tiga sumber:

- **cAdvisor**: penggunaan CPU dan memori tiap container.
- **node-exporter**: kondisi server (CPU, RAM, disk).
- **blackbox exporter**: mengecek endpoint `/healthz` aplikasi.

Semuanya saya tampilkan di satu dashboard Grafana bernama **Ecommerce - Operasional**, yang berisi:

- status health check aplikasi (UP atau DOWN) dan waktu responsnya
- jumlah replika app yang berjalan dan total container
- pemakaian CPU, RAM, dan disk server
- lalu lintas jaringan per container
- pemakaian CPU dan memori per container

Grafana dan Prometheus tidak saya buka ke internet. Saya mengaksesnya lewat SSH tunnel [ISI: sesuaikan, misalnya `ssh -L 3000:localhost:3000 -L 9090:localhost:9090 deploy@203.175.11.4`], lalu membukanya di `localhost:3000` (Grafana) dan `localhost:9090` (Prometheus).

Log aplikasi saya lihat langsung di server dengan `docker compose logs --tail=50 app`.

## Keamanan

- File `.env`, kunci SSH, dan password tidak ada di repository. Semuanya disimpan sebagai secret di GitHub atau langsung di server.
- Login ke server memakai kunci SSH.
- `APP_DEBUG` dimatikan di server supaya pesan error tidak menampilkan detail internal.
- Firewall di server hanya membuka port yang diperlukan.
- Grafana dan Prometheus hanya bisa diakses lewat tunnel, tidak langsung dari internet.

## Kendala yang saya temui

- **Akun AWS bermasalah.** Awalnya saya berencana memakai EC2 di AWS, tapi akunnya tidak bisa dipakai, jadi saya pindah ke VPS dari Rumahweb.
- **Google Cloud meminta prepayment.** Saya sempat mencoba GCP, tapi trial-nya baru aktif setelah pembayaran di muka. Saya memutuskan tidak membayar dan tetap memakai VPS.
- **Folder `.history` dari editor ikut ke Git.** Folder itu saya bersihkan dari riwayat Git dan saya masukkan ke `.gitignore`.
- **Langkah SSH di pipeline sempat gagal.** Saya perbaiki sampai tahap deploy berjalan.
- **Pesan error di cAdvisor.** Di log server sempat muncul pesan error dari cAdvisor, tetapi grafik per container tetap tampil di Grafana, jadi pemantauan tidak terganggu.

## Yang belum saya kerjakan

- **HTTPS.** Aplikasi masih diakses lewat HTTP. Caddy sudah ada di depan aplikasi, jadi langkah berikutnya adalah memasang domain supaya HTTPS bisa aktif otomatis.
- **Scaling.** Replika aplikasi masih satu. Jumlah replika secara konsep bisa ditambah lewat Docker Compose, tapi belum saya uji.
- **Penyimpanan gambar.** Gambar produk yang diunggah lewat aplikasi tersimpan di dalam container, jadi bisa hilang kalau container dibuat ulang. Untuk sekarang gambar produk saya simpan di folder `public/`.

## Bukti hasil (screenshot)

Semua screenshot ada di folder `docs/screenshots/`.

### Aplikasi di VPS

Halaman Home:

![Halaman Home](docs/screenshots/01-aplikasi-home.png)

Halaman Produk:

![Halaman Produk](docs/screenshots/02-aplikasi-produk.png)

Halaman Login:

![Halaman Login](docs/screenshots/03-aplikasi-login.png)

Halaman Keranjang:

![Halaman Keranjang](docs/screenshots/04-aplikasi-keranjang.png)

### Pipeline CI/CD

Satu run pipeline yang berhasil: test, build, dan deploy semuanya hijau.

![Pipeline berhasil](docs/screenshots/05-github-actions-hijau.png)

Riwayat run pipeline:

![Riwayat run pipeline](docs/screenshots/06-github-actions-daftar-run.png)

Uji deploy otomatis: saya mengubah satu teks kecil, push ke `main`, dan perubahannya muncul di situs tanpa saya menyentuh server.

![Perubahan otomatis muncul di situs](docs/screenshots/07-uji-deploy-otomatis.png)

### Monitoring dan log

Dashboard Grafana:

![Dashboard Grafana](docs/screenshots/08-grafana-dashboard.png)

Target Prometheus:

![Prometheus targets](docs/screenshots/09-prometheus-targets.png)

Container yang berjalan di server:

![Container di server](docs/screenshots/10-docker-compose-ps.png)

Log aplikasi:

![Log aplikasi](docs/screenshots/11-log-aplikasi.png)

### Keamanan

Daftar secret di GitHub (nilainya tersembunyi):

![Daftar secret di GitHub](docs/screenshots/12-github-secrets.png)

Port Grafana tidak bisa diakses langsung dari internet:

![Port Grafana tertutup](docs/screenshots/13-port-grafana-tertutup.png)
