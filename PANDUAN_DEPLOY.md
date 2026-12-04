# Panduan Final Project: Deploy Aplikasi E-commerce Laravel ke Cloud

Panduan ini mengubah aplikasi Laravel + MySQL yang sekarang berjalan di XAMPP menjadi proyek cloud yang lengkap: pipeline otomatis, berjalan di server AWS, ada monitoring, ada pengamanan, dan bisa di-scale. Semua yang diminta soal ada, dan hasilnya langsung layak masuk portofolio.

## 0. Pahami dulu gambaran besarnya

Bayangkan aplikasi Anda sebuah restoran:

| Bagian restoran | Padanan teknis | Alat yang dipakai |
| --- | --- | --- |
| Dapur | Aplikasi Laravel | Docker container `app` |
| Gudang bahan | Database | Container MySQL |
| Satpam dan resepsionis | Pintu masuk, HTTPS, pembagi pengunjung | Caddy |
| Kurir otomatis yang membawa menu baru | Pipeline CI/CD | GitHub Actions |
| CCTV dan papan kontrol | Monitoring | Prometheus dan Grafana |
| Gedung restoran | Server di cloud | AWS EC2 |

Alurnya:

```text
Anda: git push
   -> GitHub Actions: 1) test  2) build image  3) deploy lewat SSH
   -> Server AWS: Caddy -> app (Laravel) -> MySQL
                        -> Prometheus -> Grafana (dashboard)
```

Dengan ini setiap kali Anda mengubah kode dan push, aplikasi di internet ikut diperbarui sendiri.

### Kesesuaian dengan soal

| Kriteria soal | Yang Anda kerjakan | Langkah |
| --- | --- | --- |
| CI/CD: build, test, deploy | `.github/workflows/ci-cd.yml` | 4, 7, 8 |
| Deployment ke cloud | AWS EC2 + Docker Compose | 5, 6 |
| Keamanan (opsional) | Secret tidak di kode, firewall, SSH key, HTTPS, non-debug | 11 |
| Monitoring: log dan dashboard | Prometheus + Grafana + log container | 10 |
| Scaling (opsional) | Manual scaling dengan `--scale app=3` | 12 |
| Dokumentasi | README portofolio | 13 |

Yang dikumpulkan: link repository, link pipeline yang berjalan, link aplikasi (IP atau domain), screenshot dashboard.

### Isi paket `laravel-deploy-kit.zip`

| File | Fungsi |
| --- | --- |
| `Dockerfile` | Resep membuat image aplikasi Laravel |
| `docker/` | Pengaturan Apache, PHP, dan skrip start |
| `docker-compose.local.yml` dan `.env.local.example` | Mencoba semuanya di laptop |
| `deploy/docker-compose.yml` | Menjalankan semua layanan di server |
| `deploy/Caddyfile` | Pengaturan Caddy (HTTPS dan pembagi beban) |
| `deploy/monitoring/` | Prometheus, Grafana, dan dashboard siap pakai |
| `deploy/.env.production.example` | Contoh file rahasia untuk server |
| `deploy/server-setup.sh` | Menyiapkan server baru |
| `.github/workflows/ci-cd.yml` | Pipeline |
| `snippets/` | Potongan kode kecil yang perlu Anda tambah ke aplikasi |
| `docs/README.template.md` | Kerangka README portofolio |
| `.gitattributes` | Menjaga akhir baris file skrip tetap benar di Windows |

---

## 1. Siapkan aplikasi di laptop

Semua perintah di bagian ini dijalankan di terminal VS Code, di folder proyek Laravel Anda.

### 1.1 Perbaiki error `route:list` dulu

Di layar VS Code Anda ada pesan `Command failed with exit code 1: php artisan route:list`. Itu berarti ada error di file route (dugaan saya terkait `routes/api.php` yang berstatus M dan `PaymentController.php` yang belum di-commit). Error ini harus beres karena pipeline dan server memuat route yang sama.

```bash
php artisan route:list
```

Baca pesan error di bawahnya. Penyebab yang paling sering:
- `Class "App\Http\Controllers\PaymentController" not found`: baris `namespace` di file controller salah, atau `use` di file route belum ditulis.
- Nama class dan nama file tidak sama (huruf besar dan kecil berpengaruh di Linux, meskipun di Windows tidak).
- Ada route yang memanggil method yang belum dibuat.

Sampai `php artisan route:list` menampilkan tabel tanpa error, jangan lanjut. Jika Anda tidak menemukan sebabnya, kirim pesan errornya ke saya.

Catatan penting: Windows tidak membedakan huruf besar dan kecil, tetapi server Linux membedakan. Nama file `paymentController.php` dengan class `PaymentController` akan jalan di XAMPP tetapi gagal di server.

### 1.2 Catat versi PHP dan Laravel

Buka `composer.json`, cari:

```json
"php": "^8.1",
"laravel/framework": "^10.0"
```

Angka PHP itu dipakai di `Dockerfile` (baris `ARG PHP_VERSION=7.4`) dan di `.github/workflows/ci-cd.yml` (`PHP_VERSION: "7.4"`). Paket ini sudah diset ke **PHP 7.4** sesuai versi di laptop Anda (7.4.33), yang berarti aplikasi Anda memakai Laravel 6, 7, atau 8. Pastikan `"php"` di `composer.json` tidak melarang 7.4.

Catatan jujur: PHP 7.4 sudah tidak mendapat pembaruan keamanan resmi (end-of-life sejak 2022). Untuk capstone ini tidak masalah, tetapi tulis di README bagian "Rencana pengembangan": *upgrade ke PHP 8.x dan Laravel versi terbaru*. Perintah `composer audit` di pipeline kemungkinan menampilkan peringatan kerentanan; itu normal dan sengaja tidak menggagalkan pipeline.

### 1.3 Pastikan tidak ada rahasia di kode

1. Buka `.gitignore`, pastikan ada baris `.env`, `/vendor`, `/node_modules`.
2. Cek apakah `.env` pernah masuk ke Git:
   ```bash
   git ls-files .env
   ```
   Jika tercetak `.env`, artinya file itu terlacak. Lepaskan dengan `git rm --cached .env`, lalu commit. Jika sebelumnya sudah pernah dipush, anggap semua isinya bocor: ganti password database dan semua kunci API.
3. Cari kunci yang tertulis langsung di kode (hardcoded), terutama di sekitar pembayaran:
   ```bash
   git grep -n -i -E "server.?key|secret|api.?key|password" -- app config routes resources
   ```
   Kunci harus dibaca lewat `env('NAMA')` atau `config('...')`, bukan ditulis di file kode.
4. Buka `.env.example`: isinya hanya nama variabel dan nilai contoh, tanpa kunci asli.

### 1.4 Tambahkan route `/healthz`

Route ini dipakai Docker, Caddy, Prometheus, dan pipeline untuk memeriksa apakah aplikasi sehat. Buka `snippets/1-healthz-route.php.txt`, salin isinya ke bagian paling bawah `routes/web.php`.

### 1.5 Percayai proxy (agar link https benar)

Di server, aplikasi berada di belakang Caddy. Ikuti `snippets/2-trust-proxies.txt` sesuai versi Laravel Anda.

### 1.6 Cek tempat penyimpanan gambar produk

Cari di kode tempat gambar produk disimpan saat diunggah:
- Jika memakai `storage/app/public` (lewat `Storage::disk('public')` atau `store('...', 'public')`): sudah ditangani oleh paket ini.
- Jika menyimpan langsung ke folder `public/` (misalnya `public/uploads`): beri tahu saya, karena perlu satu penyesuaian volume di `deploy/docker-compose.yml`. Gambar bawaan yang sudah ikut di Git tidak masalah.

### 1.7 Pastikan database bisa dibuat dari nol

Server baru memiliki database kosong. Uji di laptop dengan database cadangan (misalnya buat database `uji_kosong` di phpMyAdmin, arahkan `.env` ke sana sementara):

```bash
php artisan migrate:fresh --seed
```

Jika error, perbaiki dulu. Aplikasi sebaiknya punya data contoh (produk demo) lewat seeder supaya demo di cloud tidak kosong. Kembalikan `.env` ke database aslinya setelah selesai.

---

## 2. Siapkan repository GitHub

1. Buat repository baru di https://github.com/new, misalnya `ecommerce-laravel-cloud`. Pilih **Public** (untuk portofolio) setelah memastikan langkah 1.3 beres.
2. Di terminal proyek:
   ```bash
   git status
   git remote -v
   ```
   Jika belum ada `origin`:
   ```bash
   git remote add origin https://github.com/USERNAME/ecommerce-laravel-cloud.git
   ```
3. Commit pekerjaan Anda sekarang (termasuk `PaymentController.php` yang belum tercatat), tetapi **belum push**:
   ```bash
   git add .
   git commit -m "Persiapan sebelum deploy"
   ```

---

## 3. Salin file paket ke proyek

1. Ekstrak `laravel-deploy-kit.zip`.
2. Salin **seluruh isinya** ke folder root proyek Laravel Anda (folder yang berisi `artisan` dan `composer.json`), termasuk file tersembunyi `.github`, `.dockerignore`, dan `.gitattributes`.
3. Hasilnya, di root proyek ada: `Dockerfile`, `docker/`, `deploy/`, `.github/`, `docker-compose.local.yml`, dan seterusnya.
4. Jika proyek Anda sudah punya `Dockerfile` atau `.dockerignore`, gabungkan atau ganti dengan yang baru.

Jika aset CSS dan JS Anda sudah ikut di Git (folder `public/css` dan `public/js` ada di repository), buka `Dockerfile` dan ubah `ARG BUILD_ASSETS=true` menjadi `false`. Jika aset dibuat lewat `npm run prod`, biarkan `true`.

---

## 4. Uji di laptop dengan Docker (jangan lewati)

Langkah ini mencari masalah di laptop, jauh lebih cepat daripada mencarinya di cloud. Butuh Docker Desktop (Engine running).

1. Siapkan file pengaturan lokal:
   ```powershell
   copy .env.local.example .env.local
   ```
   (Mac atau Linux: `cp`.)
2. Jalankan:
   ```bash
   docker compose -f docker-compose.local.yml --env-file .env.local up -d --build
   ```
   Pertama kali butuh beberapa menit.
3. Buat kunci aplikasi:
   ```bash
   docker compose -f docker-compose.local.yml --env-file .env.local run --rm --no-deps -e APP_KEY=x app php artisan key:generate --show
   ```
   Hasilnya berbentuk `base64:xxxx`. Salin ke baris `APP_KEY=` di `.env.local`, lalu jalankan ulang:
   ```bash
   docker compose -f docker-compose.local.yml --env-file .env.local up -d
   ```
   Catatan: jika perintah `run` di atas gagal, cukup jalankan `php artisan key:generate --show` di XAMPP (folder proyek) dan salin hasilnya. Perintah itu hanya mencetak kunci tanpa mengubah file.
4. Buat tabel:
   ```bash
   docker compose -f docker-compose.local.yml --env-file .env.local exec app php artisan migrate --force --seed
   ```
5. Buka http://localhost:8080 (aplikasi) dan http://localhost:8080/healthz (harus menampilkan `{"status":"ok","db":"up"}`).

Jika gagal, lihat log:
```bash
docker compose -f docker-compose.local.yml logs app
```

Beberapa gejala umum:
| Gejala | Penyebab | Solusi |
| --- | --- | --- |
| `exec /usr/local/bin/entrypoint.sh: no such file or directory` | Akhir baris Windows (CRLF) di skrip | Pastikan `.gitattributes` ada, lalu `git add --renormalize .` dan build ulang; atau buka `docker/entrypoint.sh` di VS Code, klik `CRLF` di pojok kanan bawah, ganti ke `LF` |
| Error `No application encryption key` | `APP_KEY` kosong | Langkah 3 |
| Halaman putih atau 500 | Lihat `logs app` | Baca pesan errornya |
| CSS tidak muncul | Aset belum ter-build | Cek tahap `assets` di build, atau set `BUILD_ASSETS=false` jika aset sudah ada di Git |
| Gambar tidak tampil | `storage:link` | Dibuat otomatis oleh skrip start; cek log |

Setelah berhasil, tangkap screenshot localhost:8080 sebagai bukti uji.

Matikan: `docker compose -f docker-compose.local.yml down`.

---

## 5. Siapkan server di AWS

### 5.1 Pasang pengaman biaya dulu

Di AWS Console buka **Billing**, **Budgets**, buat budget kecil (misalnya 10 USD per bulan) dengan notifikasi email. Setelah penilaian selesai, matikan server (lihat langkah 14).

### 5.2 Buat server (EC2)

1. Masuk ke AWS Console, pilih region terdekat (misalnya Singapore `ap-southeast-1`).
2. Buka **EC2**, **Launch instance**.
3. Isi:
   - Name: `ecommerce-server`
   - Image: **Ubuntu Server 24.04 LTS**
   - Instance type: **t3.small** (RAM 2 GB). Server 1 GB terlalu sempit untuk MySQL, aplikasi, dan monitoring sekaligus.
   - Key pair: **Create new key pair**, nama `ecommerce-key`, format `.pem`. File ini terunduh sekali saja, simpan baik-baik dan jangan unggah ke GitHub.
   - Network settings, **Edit**, buat Security Group baru dengan aturan masuk (inbound):
     | Tipe | Port | Sumber |
     | --- | --- | --- |
     | SSH | 22 | **My IP** (bukan anywhere) |
     | HTTP | 80 | Anywhere |
     | HTTPS | 443 | Anywhere |
   - Storage: 20 GB gp3.
4. **Launch instance**.
5. Agar alamat IP tidak berubah saat server restart: di EC2 buka **Elastic IPs**, **Allocate**, lalu **Associate** ke instance Anda. Catat IP-nya, sebut saja `IP-SERVER`.

Catatan: sumber SSH "My IP" berubah jika IP internet Anda berganti. Jika suatu hari tidak bisa SSH, perbarui aturan itu. Karena pipeline GitHub juga perlu SSH ke server, lihat catatan di langkah 7.

### 5.3 Masuk ke server

Di PowerShell, folder tempat file `.pem` berada:

```powershell
ssh -i ecommerce-key.pem ubuntu@IP-SERVER
```
Ketik `yes` saat ditanya. Jika Windows menolak izin file key, buka properti file, Security, Advanced, dan pastikan hanya akun Anda yang punya akses.

### 5.4 Jalankan skrip penyiapan

Di server, buat file skrip lalu tempel isi `deploy/server-setup.sh` dari paket:

```bash
nano setup.sh
```
Tempel isinya, simpan dengan Ctrl+O, Enter, lalu keluar dengan Ctrl+X. Jalankan:

```bash
bash setup.sh
```

Skrip ini memasang Docker, membuat swap 2 GB, mengaktifkan firewall (hanya SSH, HTTP, HTTPS), dan membuat folder `/opt/ecommerce`.

Setelah selesai, **logout lalu login lagi** (`exit`, lalu `ssh ...`), kemudian cek:
```bash
docker ps
```
Tidak error berarti Docker siap.

### 5.5 Buat kunci khusus untuk pipeline

Pipeline butuh kunci SSH sendiri (jangan pakai file `.pem` Anda). Di **laptop** Anda:

```bash
ssh-keygen -t ed25519 -f deploy_key -N ""
```
Terbentuk dua file: `deploy_key` (rahasia) dan `deploy_key.pub` (boleh dibagikan). Daftarkan yang publik ke server. Di server:

```bash
nano ~/.ssh/authorized_keys
```
Tambahkan isi `deploy_key.pub` sebagai satu baris baru di bagian paling bawah, simpan.

Uji dari laptop:
```bash
ssh -i deploy_key ubuntu@IP-SERVER
```
Jika bisa masuk tanpa meminta password, kuncinya benar.

---

## 6. Siapkan file rahasia di server

Di server:

```bash
cd /opt/ecommerce
nano .env
```
Tempel isi `deploy/.env.production.example`, lalu isi:

| Variabel | Isi |
| --- | --- |
| `SITE_ADDRESS` | `:80` dulu (HTTP lewat IP). HTTPS ada di langkah 11 |
| `APP_IMAGE` | `ghcr.io/username-github-anda-huruf-kecil/nama-repo:latest` |
| `APP_KEY` | hasil `php artisan key:generate --show` (langkah 4.3) |
| `APP_URL` | `http://IP-SERVER` |
| `DB_PASSWORD` | password acak yang kuat |
| `GRAFANA_ADMIN_PASSWORD` | password acak yang kuat |
| Kunci pihak ketiga | misalnya kunci payment gateway Anda (aktifkan barisnya) |

Kunci payment gateway (jika memakai Midtrans dan sejenisnya) gunakan kunci **sandbox** untuk demo portofolio, bukan kunci live.

Kunci rahasia file ini:
```bash
chmod 600 .env
```

Pastikan nama variabel kunci pihak ketiga sama persis dengan yang dibaca aplikasi Anda (`env('...')` di `config/`).

---

## 7. Pasang rahasia pipeline di GitHub

Di halaman repository GitHub: **Settings**, **Secrets and variables**, **Actions**, **New repository secret**. Tambahkan 4 rahasia:

| Nama | Isi |
| --- | --- |
| `SSH_HOST` | `IP-SERVER` |
| `SSH_USER` | `ubuntu` |
| `SSH_PRIVATE_KEY` | seluruh isi file `deploy_key` (termasuk baris `-----BEGIN` dan `-----END`) |
| `APP_URL` | `http://IP-SERVER` (nanti diganti `https://...` jika memakai HTTPS) |

Lalu buka **Settings**, **Actions**, **General**, bagian **Workflow permissions**, pilih **Read and write permissions**, dan **Save**.

Catatan keamanan SSH: GitHub Actions berasal dari banyak alamat IP, sehingga port 22 yang dibatasi "My IP" akan memblokir pipeline. Untuk proyek belajar, ada dua cara:
- **Mudah:** buka port 22 untuk Anywhere sementara, aman karena server hanya menerima login dengan key (password dimatikan secara bawaan di Ubuntu AWS) dan ada fail2ban. Tulis kebijakan ini di README.
- **Lebih ketat:** biarkan 22 hanya untuk IP Anda, dan jalankan deploy dari laptop dengan skrip yang sama (di roadmap: pakai runner self-hosted atau AWS SSM).

---

## 8. Jalankan pipeline pertama

1. Push semuanya:
   ```bash
   git add .
   git commit -m "Tambah Docker, CI/CD, dan monitoring"
   git push -u origin main
   ```
2. Buka tab **Actions** di GitHub. Workflow **CI-CD** berjalan dengan tiga tahap:
   - **test:** menyiapkan PHP 7.4 dan MySQL, `migrate`, `vendor/bin/phpunit`.
   - **build:** membuat image dan mengirimnya ke GitHub Container Registry.
   - **deploy:** masuk ke server lewat SSH, menarik image, menjalankan semuanya, migrasi, lalu cek `/healthz`.
3. Jika semua hijau, buka `http://IP-SERVER`.
4. Di server cek:
   ```bash
   cd /opt/ecommerce
   docker compose ps
   ```
   Semua layanan harus `Up`, dan `app`, `db` bertuliskan `healthy`.

**Link pipeline untuk dikumpulkan:** alamat halaman run di tab Actions, misalnya `https://github.com/USERNAME/REPO/actions/runs/123456`.

### Jika pipeline merah

| Tahap | Gejala | Penyebab dan solusi |
| --- | --- | --- |
| test | Tes gagal | Buka log, perbaiki tes atau kode. Aplikasi sering belum punya tes yang lulus pada database MySQL kosong |
| test | `.env.example` bermasalah | Pastikan file itu ada dan berisi `DB_*` yang bisa dioverride |
| build | Gagal di `composer install` | Versi PHP di Dockerfile tidak cocok dengan composer.json |
| build | `apt-get` error 404 atau `Release file` tidak ditemukan | Debian lama untuk PHP 7.4; Dockerfile sudah punya perbaikan otomatis ke archive.debian.org. Jika masih gagal, kirim log-nya ke saya |
| build | Gagal di `npm` | Ubah `BUILD_ASSETS=false` jika aset sudah ada di Git, atau perbaiki script npm |
| deploy | `Permission denied (publickey)` | Isi `SSH_PRIVATE_KEY` salah, atau public key belum di `authorized_keys`, atau port 22 terblokir (langkah 7) |
| deploy | `Connection timed out` | Security group menutup port 22 |
| deploy | `pull access denied` | Pastikan pipeline berjalan dari repo yang sama dengan nama image di `.env` |
| deploy | Health check gagal | Di server: `docker compose logs app` |

Aplikasi tidak langsung jalan setelah pipeline hijau? Lihat log:
```bash
docker compose logs --tail 50 app
docker compose logs --tail 50 caddy
```

---

## 9. Pindahkan data

Ada dua pilihan. Untuk portofolio publik, **pilihan A lebih disarankan**.

### Pilihan A: data demo lewat seeder (disarankan)

Di server:
```bash
cd /opt/ecommerce
docker compose exec app php artisan db:seed --force
```
Aman, tidak ada data pelanggan asli.

### Pilihan B: pindahkan data dari XAMPP

1. Di laptop (PowerShell), ekspor database. Gunakan `--result-file`, bukan tanda `>`, karena `>` di PowerShell menghasilkan file dengan encoding yang salah:
   ```powershell
   C:\xampp\mysql\bin\mysqldump.exe -u root --result-file=backup.sql NAMA_DATABASE
   ```
   (Tambahkan `-p` jika root Anda memakai password.)
2. Kirim ke server:
   ```powershell
   scp -i ecommerce-key.pem backup.sql ubuntu@IP-SERVER:/opt/ecommerce/
   ```
3. Di server, impor:
   ```bash
   cd /opt/ecommerce
   docker compose exec -T db sh -c 'mysql -u"$MYSQL_USER" -p"$MYSQL_PASSWORD" "$MYSQL_DATABASE"' < backup.sql
   ```
4. Hapus file cadangan: `rm backup.sql`.

Jangan unggah data pelanggan asli (email, alamat, password) ke server demo publik.

### Gambar produk

Jika gambar produk Anda ada di `storage/app/public` di laptop, salin ke server:
```powershell
scp -i ecommerce-key.pem -r storage\app\public ubuntu@IP-SERVER:/tmp/public-images
```
Di server:
```bash
docker compose cp /tmp/public-images/. app:/var/www/html/storage/app/public/
docker compose exec -u root app chown -R www-data:www-data /var/www/html/storage/app/public
```

---

## 10. Monitoring: log dan dashboard

Layanan monitoring sudah ikut berjalan. Karena dashboard tidak boleh terbuka ke internet, aksesnya lewat terowongan SSH (SSH tunnel).

### 10.1 Buka dashboard Grafana

Di laptop, biarkan terminal ini tetap terbuka:
```powershell
ssh -i ecommerce-key.pem -L 3000:localhost:3000 -L 9090:localhost:9090 ubuntu@IP-SERVER
```
Lalu buka di browser:
- Grafana: http://localhost:3000 (user `admin`, password dari `GRAFANA_ADMIN_PASSWORD`)
- Menu **Dashboards**, folder **Ecommerce**, buka **Ecommerce - Operasional**.

Panelnya:
| Panel | Arti |
| --- | --- |
| Aplikasi (health check) | UP hijau jika `/healthz` menjawab |
| Waktu respons | Berapa lama aplikasi menjawab |
| Replika app berjalan | Jumlah container aplikasi |
| Total container | Semua container yang hidup |
| CPU, RAM, Disk server | Kesehatan server |
| Jaringan, CPU, memori per container | Siapa yang memakai sumber daya |

Agar grafik bergerak, buka dan klik-klik aplikasi Anda beberapa menit. Tunggu 2 sampai 3 menit lalu ambil screenshot. Jika panel kosong, buka http://localhost:9090/targets dan pastikan semua target berstatus UP.

### 10.2 Log

Log Laravel dikirim ke stderr sehingga terbaca lewat Docker:
```bash
docker compose logs -f app          # log aplikasi
docker compose logs -f caddy        # log akses (format JSON)
docker compose logs --since 10m app | grep -i error
```

Screenshot salah satu hasil log sebagai bukti "log" pada kriteria monitoring.

---

## 11. Keamanan (kriteria opsional)

Berikut yang sudah ada dan cara menunjukkannya:

| Pengamanan | Sudah ada karena | Bukti |
| --- | --- | --- |
| Secret tidak di kode | `.env` di server dan GitHub Secrets; `.dockerignore` tidak memasukkan `.env` ke image | Tunjukkan `.gitignore`, daftar Secrets |
| Debug mati | `APP_DEBUG=false` | Isi `.env.production.example` |
| Firewall | UFW (22, 80, 443) dan Security Group | Screenshot Security Group |
| Login SSH hanya dengan key | Bawaan Ubuntu AWS; ditambah fail2ban | `grep PasswordAuthentication /etc/ssh/sshd_config*` |
| Database tertutup | MySQL hanya di jaringan internal Docker, tanpa port publik | `docker compose ps` tidak menampilkan port 3306 |
| Monitoring tertutup | Port 3000 dan 9090 hanya di 127.0.0.1, akses lewat tunnel | `docker compose ps` |
| Header keamanan | Caddy menambah `X-Content-Type-Options` dan lainnya | `curl -I http://IP-SERVER` |
| Audit dependensi | `composer audit` di pipeline | Log tahap test |
| Batas memori container | `mem_limit` | `docker stats` |

### HTTPS tanpa membeli domain

Cara termudah memakai layanan gratis sslip.io: ubah titik di IP menjadi tanda minus. Misalnya IP `203.0.113.10` menjadi `203-0-113-10.sslip.io`.

1. Di server, edit `/opt/ecommerce/.env`:
   ```text
   SITE_ADDRESS=203-0-113-10.sslip.io
   APP_URL=https://203-0-113-10.sslip.io
   ```
2. Jalankan ulang:
   ```bash
   cd /opt/ecommerce && docker compose up -d
   ```
3. Tunggu satu menit sampai Caddy mendapat sertifikat Let's Encrypt, lalu buka `https://203-0-113-10.sslip.io`.
4. Ubah secret GitHub `APP_URL` menjadi alamat https itu.

Jika Anda punya domain sendiri, arahkan record A ke `IP-SERVER`, lalu isi `SITE_ADDRESS=toko.domainanda.com`.

Jika sertifikat gagal terbit (layanan gratis kadang dibatasi kuotanya), kembali ke `SITE_ADDRESS=:80` dan tulis di README bahwa HTTPS siap dengan domain sendiri.

---

## 12. Scaling (kriteria opsional)

Ini manual scaling: menambah jumlah container aplikasi saat trafik naik.

### 12.1 Siapkan sesi login yang aman untuk banyak replika

Secara bawaan sesi login disimpan dalam file di dalam container. Jika ada 3 replika, pengunjung bisa berpindah-pindah replika dan tiba-tiba "logout". Solusinya simpan sesi di database. Di **laptop**:

```bash
php artisan session:table
```
Perintah ini membuat file migrasi tabel `sessions`. Commit file tersebut. Lalu di server edit `/opt/ecommerce/.env`:
```text
SESSION_DRIVER=database
```
Push perubahan; pipeline akan menjalankan migrasi.

### 12.2 Tambah replika

Di server:
```bash
cd /opt/ecommerce
docker compose up -d --scale app=3
docker compose ps
```
Akan ada tiga container `ecommerce-app-1`, `-2`, `-3`. Caddy mencari semuanya lewat DNS Docker dan membagi pengunjung bergantian. Panel "Replika app berjalan" di Grafana berubah menjadi 3.

### 12.3 Uji beban (opsional, bagus untuk screenshot)

```bash
docker run --rm --network ecommerce_web williamyeh/hey -z 30s -c 20 http://caddy/
```
Jika Anda sudah memakai HTTPS (langkah 11), alamat `http://caddy/` akan dialihkan; untuk uji ini sementara pakai `SITE_ADDRESS=:80`. Selama 30 detik, lihat grafik CPU per container di Grafana naik di ketiga replika. Screenshot dashboard saat itu.

### 12.4 Kembali ke satu replika
```bash
docker compose up -d --scale app=1
```

Catatan: scaling ini terjadi di satu server (menambah container). Pengembangan lanjutan: Application Load Balancer dan Auto Scaling Group di AWS (masukkan di roadmap README).

---

## 13. Dokumentasi: README portofolio

1. Salin `docs/README.template.md` ke `README.md` di root proyek (gabungkan dengan README Laravel bawaan jika perlu).
2. Isi bagian bertanda "(isi)" dengan kalimat Anda sendiri.
3. Ambil screenshot dan simpan di `docs/screenshots/`:
   | File | Isi |
   | --- | --- |
   | `01-aplikasi.png` | Aplikasi di alamat cloud (URL terlihat di browser) |
   | `02-pipeline.png` | Tab Actions, tiga tahap hijau |
   | `03-grafana.png` | Dashboard monitoring terisi |
   | `04-scaling.png` | `docker compose ps` dengan 3 replika, atau dashboard saat uji beban |
4. Commit dan push.

### Daftar kumpulan (checklist)

- [ ] Link repository GitHub (berisi source code, file pipeline, README)
- [ ] Link pipeline CI/CD yang berjalan (halaman run di tab Actions)
- [ ] Link aplikasi yang sudah dideploy (IP atau domain)
- [ ] Screenshot dashboard monitoring
- [ ] Pastikan repository terbuka untuk tutor, dan tidak ada `.env`, `.pem`, atau kunci rahasia di dalamnya

---

## 14. Biaya dan membersihkan

Server menyala terus berarti tagihan terus. Setelah proyek dinilai:
1. Di EC2: **Instance state**, **Stop** (data tetap, tagihan komputasi berhenti) atau **Terminate** (hapus total).
2. Lepaskan Elastic IP (**Release**), karena IP yang tidak terpakai tetap ditagih.
3. Cek **Billing** beberapa hari kemudian untuk memastikan tidak ada tagihan tersisa.

Agar portofolio tetap bisa dilihat, simpan screenshot dan rekaman layar singkat (1 sampai 2 menit) yang menunjukkan aplikasi, pipeline, dan dashboard. Jalankan ulang server hanya saat ada wawancara.

## 15. Rollback dan perintah sehari-hari

```bash
cd /opt/ecommerce
docker compose ps                                   # status
docker compose logs -f app                          # log
docker compose restart app                          # mulai ulang aplikasi
APP_IMAGE=ghcr.io/user/repo:SHA-LAMA docker compose up -d   # kembali ke versi lama
docker compose exec app php artisan migrate:status  # status migrasi
docker compose down                                 # matikan (data tetap)
```
SHA lama bisa dilihat di tab Packages di GitHub atau di riwayat commit.

## 16. Ide pengembangan portofolio berikutnya

1. Terraform untuk membuat EC2 dan security group dari kode.
2. Application Load Balancer dan Auto Scaling Group, dengan database di Amazon RDS.
3. Redis untuk sesi, cache, dan antrean.
4. Alert di Grafana atau Alertmanager yang mengirim notifikasi ke Telegram.
5. Scan image dengan Trivy di pipeline.
6. Lingkungan staging dan deploy otomatis hanya ke production setelah persetujuan.
7. Log terpusat dengan Loki.
8. Pencadangan database otomatis ke S3.

---

## Yang saya (penyusun panduan) belum bisa uji

Paket ini disusun tanpa akses ke server atau Docker di lingkungan saya. Yang sudah diperiksa: sintaks file YAML, skrip shell, JSON dashboard, dan validasi `docker compose config` untuk kedua file compose. Yang baru terbukti saat Anda menjalankannya: build image dengan kode Anda, pipeline di GitHub, deploy ke AWS, dan tampilan dashboard Grafana. Jika ada error di salah satunya, kirim pesan error atau screenshot-nya ke saya.
