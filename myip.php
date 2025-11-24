<?php
/**
 * Simple IP echo endpoint for DDNS scripts.
 *
 * Returns the client's public IPv4 address as plain text.
 * Designed to be called from curl, e.g.:
 *   curl -4 -s https://checkip.example.com/myip.php
 */

// Try to get real client IP behind common proxies / Cloudflare
if (!empty($_SERVER['HTTP_CF_CONNECTING_IP'])) {
    $ip = $_SERVER['HTTP_CF_CONNECTING_IP'];
} elseif (!empty($_SERVER['HTTP_X_FORWARDED_FOR'])) {
    // Can contain multiple IPs: client, proxy1, proxy2...
    $parts = explode(',', $_SERVER['HTTP_X_FORWARDED_FOR']);
    $ip = trim($parts[0]);
} else {
    $ip = $_SERVER['REMOTE_ADDR'] ?? '';
}

// Only allow IPv4 for safety / simplicity
if (!filter_var($ip, FILTER_VALIDATE_IP, FILTER_FLAG_IPV4)) {
    http_response_code(400);
    header('Content-Type: text/plain; charset=utf-8');
    echo "Invalid IP\n";
    exit;
}

header('Content-Type: text/plain; charset=utf-8');
echo $ip . "\n";
