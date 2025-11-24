# Cloudflare DDNS + Self-Hosted IP Endpoint (IPv4)

Keep one or more Cloudflare **A records** in sync with your **dynamic home IP**.

This repo contains:

- `myip.php` → tiny PHP endpoint that returns your public IPv4  
- `cloudflare-ddns.sh` → Bash script that updates Cloudflare DNS via API v4

You can host `myip.php` yourself (recommended for privacy) or point the script to a third-party IP service (e.g. `https://checkip.amazonaws.com`).

---

## How It Works

1. `cloudflare-ddns.sh` runs on your home server (via cron).
2. It fetches your current public **IPv4** from a URL (`CHECKIP_URL`).
3. It compares this IP with existing **A records** in Cloudflare for each hostname in `DOMAINS`.
4. If the IP changed, it updates those records using Cloudflare’s API.

---

## Files

- `myip.php`  
  PHP script that echoes the caller’s public IPv4 as plain text.  
  Place it on any PHP-capable web server, e.g. `https://checkip.your-domain.com/myip.php`.

- `cloudflare-ddns.sh`  
  Bash script that:
  - Fetches your public IPv4 from `CHECKIP_URL`
  - Updates Cloudflare A records for all domains defined in `DOMAINS`

---

## Requirements

On the machine running `cloudflare-ddns.sh`:
```
    sudo apt update
    sudo apt install curl jq -y
```
Cloudflare:

- A domain on Cloudflare (e.g. `your-domain.com`)
- **Zone ID** for that domain
- **API Token** with **DNS Edit** permission for that zone

---

## 1. Setup the IP Endpoint (Recommended)

1. Upload `myip.php` from this repo to your web server (e.g. `/var/www/html/myip.php`).
2. In Cloudflare → **DNS**, create a record for it, for example:
   - Type: `A` (or `CNAME`)
   - Name: `checkip` → FQDN: `checkip.your-domain.com`
   - Proxy: **DNS only (grey cloud)** recommended.

Test it:
```
    curl -4 -s https://checkip.your-domain.com/myip.php
```
You should see a plain IPv4 (e.g. `203.0.113.42`).

Alternative (if you don’t want to host PHP yourself): later you can set

- `CHECKIP_URL="https://checkip.amazonaws.com"`

in the script. Self-hosting is more private but optional.

---

## 2. Get Cloudflare Zone ID & API Token

### 2.1. Zone ID

1. Log in to Cloudflare.
2. Click your domain (e.g. `your-domain.com`).
3. On the **Overview** page, find **Zone ID** on the right and copy it.  
   → This will be `CF_ZONE_ID` in the script.

### 2.2. API Token (DNS Edit)

1. Go to **My Profile → API Tokens**.
2. Click **Create Token**.
3. Use the **Edit DNS** template (or create a custom token).
4. Permissions:
   - `Zone → DNS → Edit`
5. Zone Resources:
   - **Include → Specific zone → your-domain.com**
6. Create the token and copy it.  
   → This will be `CF_API_TOKEN` in the script.

Important: Do **not** commit your real API token to a public repo. Treat it like a password.

---

## 3. Create DNS Records to Be Updated

In Cloudflare → **DNS**, create A records for each hostname you want DDNS for, e.g.:

| Type | Name  | FQDN                 | IP (temp) | Proxy        |
|------|-------|----------------------|-----------|--------------|
| A    | vpn   | vpn.your-domain.com  | 1.2.3.4   | DNS only     |
| A    | panel | panel.your-domain.com| 1.2.3.4   | Proxied or DNS only |
| A    | ts    | ts.your-domain.com   | 1.2.3.4   | DNS only     |

The initial IP is just a placeholder; the script will overwrite it.

For VPN endpoints (WireGuard/OpenVPN, TS, etc.), **DNS only** is usually required.  
For web apps, you may choose **Proxied** to use Cloudflare WAF/caching.

---

## 4. Install the Script

Recommended layout:
```
    sudo mkdir -p /opt/cloudflare-ddns
    cd /opt/cloudflare-ddns
    # Clone or copy this repository here
    # Example:
    # sudo git clone https://github.com/Bertigrad/cloudflare-ddns.git .
```
Make the script executable:

   ``` sudo chmod +x /opt/cloudflare-ddns/cloudflare-ddns.sh ```

(Optional) Copy to `/usr/local/bin`:
```
    sudo cp /opt/cloudflare-ddns/cloudflare-ddns.sh /usr/local/bin/cloudflare-ddns.sh
    sudo chmod +x /usr/local/bin/cloudflare-ddns.sh
```
---

## 5. Configure `cloudflare-ddns.sh`

Open the script in your editor:

   ``` nano /opt/cloudflare-ddns/cloudflare-ddns.sh ```

Edit the configuration section near the top.

API token & zone ID:
```
    CF_API_TOKEN="YOUR_API_TOKEN_HERE"
    CF_ZONE_ID="YOUR_ZONE_ID_HERE"
```
Domains to update (one or more FQDNs):
```
    DOMAINS=(
      "vpn.your-domain.com"
      "panel.your-domain.com"
      "test.your-domain.com"
    )
```
Start with one entry if you like; you can add more later.

IP endpoint:
```
    CHECKIP_URL="https://checkip.your-domain.com/myip.php"
```
If you don’t host PHP, use:
```
    CHECKIP_URL="https://checkip.amazonaws.com"
```
TTL and proxy setting (applies to all entries in `DOMAINS`):
```
    TTL=300         # DNS TTL in seconds
    PROXIED=false   # true/false for all DOMAINS
```
---

## 6. Manual Test

Run once by hand:
```
    cd /opt/cloudflare-ddns
    ./cloudflare-ddns.sh
```
You should see something like:

- `[INFO] Current public IPv4: 203.0.113.42`
- For each domain:
  - `IP unchanged, no update needed.`  
    or  
  - `[OK] Updated: domain -> 203.0.113.42`

Then check the Cloudflare DNS UI to confirm A records updated correctly.

If you see errors:

- `curl is not installed` → install `curl`.
- `jq is not installed` → install `jq`.
- `DNS record not found` → make sure A records exist.
- `Invalid IPv4 address returned` → check `CHECKIP_URL`.

---

## 7. Run Automatically with cron

Edit your user crontab:
```
    crontab -e
```
Add a line to run every 5 minutes:
```
    */5 * * * * /opt/cloudflare-ddns/cloudflare-ddns.sh >> /var/log/cloudflare-ddns.log 2>&1
```
If you copied the script to `/usr/local/bin`:
```
    */5 * * * * /usr/local/bin/cloudflare-ddns.sh >> /var/log/cloudflare-ddns.log 2>&1
```
Notes:

- Always use the **full path** to the script.
- `>> /var/log/cloudflare-ddns.log 2>&1` appends stdout + stderr to the log file.

Check logs:
```
    tail -n 50 /var/log/cloudflare-ddns.log
```
You should see the same type of output as when you ran the script manually.

---

## Disclaimer

This script and associated files are provided **as-is**, without any warranty of any kind.  
The author(s) accept **no liability** for data loss, misconfiguration, security issues, account restrictions, or any other damage that may result from their use.

You run this code **entirely at your own risk**.  
Always review the code, understand what it does, and back up any production environment before using it.
