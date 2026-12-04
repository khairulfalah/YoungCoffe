# NAMA PROYEK: E-commerce Laravel di Cloud

> Satu kalimat: aplikasi e-commerce Laravel + MySQL yang saya deploy ke AWS dengan pipeline CI/CD otomatis, monitoring, dan scaling.

**Demo:** http://ALAMAT-APLIKASI  |  **Pipeline:** link ke halaman Actions  |  **Dibuat oleh:** Khairul Falah

![Aplikasi](docs/screenshots/01-aplikasi.png)

## Fitur aplikasi
- (isi fitur e-commerce Anda: katalog, keranjang, pembayaran, login, dsb.)

## Arsitektur

```text
Developer --git push--> GitHub --> GitHub Actions
                                      |  1. test (PHPUnit + MySQL)
                                      |  2. build image Docker -> GHCR
                                      |  3. deploy lewat SSH
                                      v
Pengunjung --> Caddy (HTTPS, load balancer) --> app x N (Laravel + Apache) --> MySQL
                                                      |
              Prometheus <-- node-exporter, cAdvisor, blackbox
                   |
                Grafana (dashboard, diakses lewat SSH tunnel)
```

## Teknologi
| Bagian | Teknologi | Alasan |
| --- | --- | --- |
| Aplikasi | Laravel, PHP, MySQL | (isi) |
| Container | Docker, Docker Compose | Lingkungan sama di laptop dan server |
| CI/CD | GitHub Actions, GHCR | Otomatis test, build, deploy tanpa password registry |
| Server | AWS EC2 (Ubuntu) | (isi) |
| Reverse proxy | Caddy | HTTPS otomatis, bisa membagi beban ke beberapa replika |
| Monitoring | Prometheus, Grafana, cAdvisor, node-exporter, blackbox | (isi) |

## Pipeline CI/CD
1. **Test:** menjalankan migrasi dan `php artisan test` pada MySQL sungguhan, plus `composer audit`.
2. **Build:** membuat image Docker dan mendorongnya ke GitHub Container Registry dengan tag commit SHA.
3. **Deploy:** menyalin konfigurasi ke server, menarik image baru, `docker compose up -d`, menjalankan migrasi, lalu cek `/healthz`.

![Pipeline](docs/screenshots/02-pipeline.png)

Rollback: jalankan ulang workflow lama, atau di server `APP_IMAGE=ghcr.io/.../repo:SHA-LAMA docker compose up -d`.

## Keamanan
- [x] Tidak ada secret di repository; semua lewat GitHub Secrets dan file `.env` di server (`chmod 600`)
- [x] `APP_DEBUG=false` di produksi
- [x] Firewall: hanya port 22 (dibatasi IP saya), 80, 443
- [x] Login SSH hanya dengan key
- [x] Database dan monitoring tidak terbuka ke internet
- [x] HTTPS otomatis (jika memakai domain atau sslip.io)
- [x] `composer audit` di pipeline
- [ ] (rencana) scan image dengan Trivy

## Monitoring
Dashboard Grafana: status aplikasi, waktu respons, jumlah replika, CPU, RAM, disk, jaringan, dan sumber daya per container. Log aplikasi dikirim ke stderr dan dibaca dengan `docker compose logs`.

![Dashboard](docs/screenshots/03-grafana.png)

## Scaling
Manual scaling: `docker compose up -d --scale app=3`. Caddy otomatis membagi trafik ke semua replika. Sesi pengguna memakai database agar login tetap sah antar-replika.

![Scaling](docs/screenshots/04-scaling.png)

## Cara menjalankan di laptop
Lihat [PANDUAN_DEPLOY.md](PANDUAN_DEPLOY.md) bagian "Uji di laptop".

## Tantangan dan solusi
| Masalah | Solusi |
| --- | --- |
| (isi dengan masalah nyata yang Anda temui) | (isi) |

## Rencana pengembangan
- [ ] Infrastruktur sebagai kode dengan Terraform
- [ ] Autoscaling: Application Load Balancer + Auto Scaling Group
- [ ] Database terkelola (RDS) dan Redis untuk sesi dan cache
- [ ] Log terpusat (Loki) dan alert (Alertmanager ke Telegram)
- [ ] Staging environment dan scan image Trivy

## Yang saya pelajari
(2 sampai 3 kalimat dengan bahasa Anda sendiri)
