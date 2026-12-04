# syntax=docker/dockerfile:1
# Image produksi untuk aplikasi Laravel (3 tahap: composer, aset front-end, runtime).
# Sesuaikan PHP_VERSION dengan "require.php" di composer.json Anda.
ARG PHP_VERSION=7.4

# ---------- Tahap 1: pasang dependensi PHP ----------
FROM composer:2 AS vendor
WORKDIR /app
COPY composer.json composer.lock ./
RUN composer install --no-dev --no-interaction --no-progress --prefer-dist \
      --no-scripts --no-autoloader --ignore-platform-reqs
COPY . .
RUN composer dump-autoload --optimize --no-dev --ignore-platform-reqs

# ---------- Tahap 2: build aset (CSS/JS) ----------
FROM node:20-alpine AS assets
ARG BUILD_ASSETS=true
ENV NODE_OPTIONS=--openssl-legacy-provider
WORKDIR /app
COPY . .
# Jika aset sudah ikut di Git (public/css dan public/js), build dengan --build-arg BUILD_ASSETS=false
RUN if [ "$BUILD_ASSETS" = "true" ] && [ -f package.json ]; then \
      (npm ci --no-audit --no-fund || npm install --no-audit --no-fund) \
      && (npm run prod || npm run production || npm run build); \
    else echo "Lewati build aset"; fi

# ---------- Tahap 3: runtime ----------
FROM php:${PHP_VERSION}-apache AS runtime

# PHP 7.4 memakai Debian lama (bullseye). Jika server paket resminya sudah dipindah ke arsip,
# arahkan apt ke archive.debian.org supaya "apt-get update" tidak gagal.
RUN if ! apt-get update >/dev/null 2>&1; then \
      sed -i 's|deb.debian.org|archive.debian.org|g; s|security.debian.org/debian-security|archive.debian.org/debian-security|g; /bullseye-updates/d' /etc/apt/sources.list 2>/dev/null || true; \
      echo 'Acquire::Check-Valid-Until "false";' > /etc/apt/apt.conf.d/99archive; \
    fi

ADD --chmod=0755 https://github.com/mlocati/docker-php-extension-installer/releases/latest/download/install-php-extensions /usr/local/bin/
RUN install-php-extensions pdo_mysql mbstring bcmath gd zip intl opcache exif \
    && a2enmod rewrite headers \
    && sed -ri "s/Listen 80$/Listen 8080/" /etc/apache2/ports.conf

COPY docker/apache.conf /etc/apache2/sites-available/000-default.conf
COPY docker/php.ini /usr/local/etc/php/conf.d/zz-app.ini

WORKDIR /var/www/html
COPY --from=vendor /app /var/www/html
COPY --from=assets /app/public /var/www/html/public
COPY docker/entrypoint.sh /usr/local/bin/entrypoint.sh

RUN chmod +x /usr/local/bin/entrypoint.sh \
    && mkdir -p storage/framework/cache storage/framework/sessions storage/framework/views storage/logs storage/app/public bootstrap/cache \
    && chown -R www-data:www-data storage bootstrap/cache \
    && chmod -R ug+rwX storage bootstrap/cache

EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s --start-period=40s --retries=3 \
  CMD php -r "exit(@file_get_contents('http://localhost:8080/healthz') === false ? 1 : 0);"

ENTRYPOINT ["entrypoint.sh"]
CMD ["apache2-foreground"]
