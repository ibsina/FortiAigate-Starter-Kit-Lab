#!/bin/bash

set -e

SERVER="http://REGISTRY-SERVER-IP:8080"
VERSION="V8.0.2-build0055-FORTINET"
DEST="$HOME/faig0055"

mkdir -p "$DEST"
cd "$DEST"

FILES=(
    "FAIG_api"
    "FAIG_custom-triton"
    "FAIG_deploy-docker-compose-cli"
    "FAIG_faig-models"
    "FAIG_guardrail"
    "FAIG_guardrail-scanner"
    "FAIG_helm_chart"
    "FAIG_license_manager"
    "FAIG_llm-gateway"
    "FAIG_logd"
    "FAIG_vllm-server"
    "FAIG_webui"
)

echo "========================================"
echo "FortiAIgate 8.0.2 Image Download"
echo "Server: $SERVER"
echo "Destination: $DEST"
echo "========================================"

for COMPONENT in "${FILES[@]}"; do

    FILE="${COMPONENT}-${VERSION}.tar"

    echo ""
    echo "Downloading: $FILE"

    curl --fail \
         --location \
         --retry 5 \
         --retry-delay 5 \
         --connect-timeout 30 \
         --continue-at - \
         --progress-bar \
         --output "$FILE" \
         "$SERVER/$FILE"

done

echo ""
echo "Downloading SHA256 checksums..."

curl -fsSL "$SERVER/SHA256SUMS" -o SHA256SUMS

echo ""
echo "Verifying downloaded files..."

sha256sum -c SHA256SUMS

echo ""
echo "========================================"
echo "All files downloaded and verified."
echo "Location: $DEST"
echo "========================================"

du -sh "$DEST"
