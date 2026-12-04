#!/bin/sh
# Dijalankan setiap container start.
# Migrasi database TIDAK dijalankan di sini (dijalankan sekali oleh pipeline)
# agar aman saat ada beberapa replika.
set -e
cd /var/www/html

# Jalankan perintah artisan sebagai www-data supaya file cache bisa ditulis oleh Apache
run() { runuser -u www-data -- "$@"; }

run php artisan storage:link >/dev/null 2>&1 || true
run php artisan config:cache
run php artisan view:cache
# route:cache sengaja tidak dipakai dulu; aktifkan setelah "php artisan route:list" bebas error.

exec "$@"
