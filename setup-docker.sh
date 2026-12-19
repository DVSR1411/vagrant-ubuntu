#!/usr/bin/env bash
# Install Docker CE on Ubuntu and give DOCKER_USER access to it.
set -e

# Docker installed and DOCKER_USER can run it without sudo: nothing to do
if command -v docker >/dev/null && sudo -u "$DOCKER_USER" docker ps >/dev/null 2>&1; then
  echo "==> Docker already works for $DOCKER_USER"
  exit 0
fi

# Docker not installed: install it
if ! command -v docker >/dev/null; then
  echo "==> Installing Docker CE"
  sudo apt-get update
  sudo apt-get install -y ca-certificates curl gnupg
  sudo install -m 0755 -d /etc/apt/keyrings
  sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  sudo chmod a+r /etc/apt/keyrings/docker.asc
  sudo tee /etc/apt/sources.list.d/docker.sources >/dev/null <<EOF
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
EOF
  sudo apt-get update
  sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
  sudo systemctl enable --now docker
fi

# Docker installed but DOCKER_USER can't use it without sudo: add to the docker group
sudo usermod -aG docker "$DOCKER_USER"
echo "==> Added $DOCKER_USER to the docker group"
