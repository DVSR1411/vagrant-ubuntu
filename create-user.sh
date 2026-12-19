#!/usr/bin/env bash
# Create the login user from VM_USER / VM_PASS (.env) with sudo rights.
set -e

id "$NEW_USER" &>/dev/null || sudo useradd -m -s /bin/bash -G sudo "$NEW_USER"
echo "$NEW_USER:$NEW_PASS" | sudo chpasswd

# Allow SSH password login
echo "PasswordAuthentication yes" | sudo tee /etc/ssh/sshd_config.d/60-password-auth.conf
sudo systemctl restart ssh
