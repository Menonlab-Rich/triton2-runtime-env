#!/usr/bin/env bash

# Exit immediately if a command exits with a non-zero status
set -e

FILE_ID="1jK3xS3ajsUbOAQ_eQO_bhIaljrXOPCsm"
ARCHIVE_NAME="ArenaSDK_Package.tar.gz"

echo "=== 1. Downloading Arena SDK Package ==="
if [ ! -f "$ARCHIVE_NAME" ]; then
    echo "Fetching 1.8GB archive from Google Drive..."
    # Bypasses the Google Drive large file virus scan warning
    wget --load-cookies /tmp/cookies.txt "https://docs.google.com/uc?export=download&confirm=$(wget --quiet --save-cookies /tmp/cookies.txt --keep-session-cookies --no-check-certificate 'https://docs.google.com/uc?export=download&id='${FILE_ID} -O- | sed -rn 's/.*confirm=([0-9A-Za-z_]+).*/\1\n/p')&id=${FILE_ID}" -O $ARCHIVE_NAME && rm -rf /tmp/cookies.txt
else
    echo "Archive $ARCHIVE_NAME already exists. Skipping download."
fi

echo "=== 2. Extracting Main Archive ==="
tar -xf "$ARCHIVE_NAME"

echo "=== 3. Installing Host Broadcom Drivers ==="
# Locate the Broadcom tarball extracted from the main archive
BROADCOM_TAR=$(ls Lucid_Broadcom_Driver_Package_v*.tar.gz)
echo "Found Broadcom package: $BROADCOM_TAR"
tar -xf "$BROADCOM_TAR"

# Strip the .tar.gz extension to get the directory name
BROADCOM_DIR="${BROADCOM_TAR%.tar.gz}"

echo "Requesting sudo permissions to install Broadcom kernel drivers..."
cd "$BROADCOM_DIR"
sudo ./install_broadcom_driver.sh
cd ..

echo "=== 4. Configuring Jumbo Frames (MTU 9000) ==="
echo "Available Network Interfaces:"
ip -br link show | awk '{print $1, $2, $3}'

echo ""
read -p "Enter the interface name connected to the Triton2 camera (e.g., eth0, enp3s0) or press Enter to skip: " NIC_NAME

if [ ! -z "$NIC_NAME" ]; then
    sudo ip link set dev "$NIC_NAME" mtu 9000
    echo "MTU for $NIC_NAME set to 9000."
    echo "Note: This MTU setting is not persistent across host reboots."
else
    echo "Skipping MTU configuration."
fi

echo "=== 5. Building Docker Environment ==="
# The Dockerfile will use the extracted ArenaSDK_Linux_x64 directory
docker compose build

echo "=== Setup Complete ==="
echo "Run 'docker compose up -d' and 'docker compose exec prophesee-dev bash' to start developing."
