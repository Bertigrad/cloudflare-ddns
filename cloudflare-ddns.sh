#!/usr/bin/env bash
#
# Cloudflare DDNS updater for multiple A records (IPv4 only).
# Uses a custom "what is my IP" endpoint (e.g. your own PHP script).
#
# Requires: curl, jq
#

set -euo pipefail

### CONFIGURATION ###

# Cloudflare API token with DNS Edit permissions for this zone
CF_API_TOKEN="YOUR_API_TOKEN_HERE"

# Cloudflare Zone ID (for your-domain.com)
CF_ZONE_ID="YOUR_ZONE_ID_HERE"

# List of fully-qualified domain names to update
DOMAINS=(
  "vpn.your-domain.com"
  "panel.your-domain.com"
  "test.your-domain.com"
)

# Endpoint to get your current public IPv4
# This should be your own PHP endpoint, e.g. https://checkip.your-domain.com/myip.php
CHECKIP_URL="https://checkip.your-domain.com/myip.php"

# TTL for the A records (in seconds). 300 = 5 minutes.
TTL=300

# Whether the A records should be proxied by Cloudflare (true/false).
# For VPN hostnames you usually want false.
PROXIED=false

### END OF CONFIGURATION ###


# --- REQUIREMENTS CHECK --- #

if ! command -v curl >/dev/null 2>&1; then
  echo "[ERROR] curl is not installed."
  exit 1
fi

if ! command -v jq >/dev/null 2>&1; then
  echo "[ERROR] jq is not installed."
  exit 1
fi


# --- GET CURRENT PUBLIC IPv4 --- #

CURRENT_IP=$(curl -4 -s "$CHECKIP_URL" || true)

if [[ -z "$CURRENT_IP" ]]; then
  echo "[ERROR] Could not fetch current IP from $CHECKIP_URL"
  exit 1
fi

# Basic IPv4 validation
if ! [[ "$CURRENT_IP" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
  echo "[ERROR] Invalid IPv4 address returned: $CURRENT_IP"
  exit 1
fi

echo "[INFO] Current public IPv4: $CURRENT_IP"
echo


# --- UPDATE EACH DOMAIN --- #

for RECORD_NAME in "${DOMAINS[@]}"; do
  echo "=== Processing $RECORD_NAME ==="

  # Fetch existing DNS record from Cloudflare
  RESPONSE=$(curl -s -X GET \
    "https://api.cloudflare.com/client/v4/zones/$CF_ZONE_ID/dns_records?type=A&name=$RECORD_NAME" \
    -H "Authorization: Bearer $CF_API_TOKEN" \
    -H "Content-Type: application/json"
  )

  # Extract record ID and old IP
  RECORD_ID=$(echo "$RESPONSE" | jq -r '.result[0].id // empty')
  OLD_IP=$(echo "$RESPONSE" | jq -r '.result[0].content // empty')

  if [[ -z "$RECORD_ID" ]]; then
    echo "[WARN] DNS record not found for $RECORD_NAME."
    echo "       Make sure an A record exists in Cloudflare for this name."
    echo
    continue
  fi

  echo "[INFO] Cloudflare currently has: $OLD_IP"

  # If IP is unchanged, skip
  if [[ "$CURRENT_IP" == "$OLD_IP" ]]; then
    echo "[INFO] IP unchanged, no update needed."
    echo
    continue
  fi

  echo "[INFO] IP changed, updating Cloudflare..."

  UPDATE_PAYLOAD=$(jq -n \
    --arg type "A" \
    --arg name "$RECORD_NAME" \
    --arg content "$CURRENT_IP" \
    --argjson ttl "$TTL" \
    --argjson proxied "$PROXIED" \
    '{type: $type, name: $name, content: $content, ttl: $ttl, proxied: $proxied}'
  )

  UPDATE_RESPONSE=$(curl -s -X PUT \
    "https://api.cloudflare.com/client/v4/zones/$CF_ZONE_ID/dns_records/$RECORD_ID" \
    -H "Authorization: Bearer $CF_API_TOKEN" \
    -H "Content-Type: application/json" \
    --data "$UPDATE_PAYLOAD"
  )

  SUCCESS=$(echo "$UPDATE_RESPONSE" | jq -r '.success')

  if [[ "$SUCCESS" == "true" ]]; then
    echo "[OK] Updated: $RECORD_NAME -> $CURRENT_IP"
  else
    echo "[ERROR] Update failed for $RECORD_NAME"
    echo "$UPDATE_RESPONSE"
  fi

  echo
done
