#!/usr/bin/env bash
set -e

# 1. Disable cloud-init to prevent it from overwriting network configuration
sudo touch /etc/cloud/cloud-init.disabled
sudo rm -f /etc/netplan/50-cloud-init.yaml

# 2. Get the second network card interface name (bridged adapter)
IFACE=$(ip -o link show | awk -F': ' '{print $2}' | grep -v lo | sed -n '2p')
echo "Configuring interface: $IFACE"

# 3. Write Netplan static IP (modify IP and gateway according to your actual network)
# Named 99-* so it is read after Vagrant's 50-vagrant.yaml (which enables DHCP) and wins.
sudo rm -f /etc/netplan/01-static.yaml
cat <<EOF | sudo tee /etc/netplan/99-static.yaml
network:
  version: 2
  renderer: networkd
  ethernets:
    $IFACE:
      addresses:
        - 192.168.1.200/24
      routes:
        - to: default
          via: 192.168.1.1
      nameservers:
        addresses:
          - 8.8.8.8
          - 1.1.1.1
      dhcp4: no
EOF

sudo chmod 600 /etc/netplan/99-static.yaml
sudo netplan apply

# 4. Install openssh-server
sudo apt-get update -qq
sudo apt-get install -y openssh-server
sudo systemctl enable --now ssh
sudo systemctl start ssh