#!/usr/bin/env bash
# Menyiapkan server Ubuntu 22.04/24.04 baru (jalankan sekali sebagai user biasa yang punya sudo):
#   nano setup.sh   (tempel isi file ini)
#   bash setup.sh
set -euo pipefail

echo "==> Update paket"
sudo apt-get update -y
sudo apt-get upgrade -y
sudo apt-get install -y ca-certificates curl ufw fail2ban unattended-upgrades

echo "==> Pasang Docker"
if ! command -v docker >/dev/null; then
  curl -fsSL https://get.docker.com | sudo sh
fi
sudo usermod -aG docker "$USER"

echo "==> Swap 2 GB (membantu server RAM kecil)"
if ! swapon --show | grep -q swapfile; then
  sudo fallocate -l 2G /swapfile
  sudo chmod 600 /swapfile
  sudo mkswap /swapfile
  sudo swapon /swapfile
  echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab >/dev/null
fi

echo "==> Firewall: hanya SSH, HTTP, HTTPS"
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow OpenSSH
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
sudo ufw --force enable

echo "==> Folder aplikasi"
sudo mkdir -p /opt/ecommerce
sudo chown "$USER":"$USER" /opt/ecommerce

echo "==> Selesai. Logout lalu login lagi agar grup docker aktif, lalu cek: docker ps"
