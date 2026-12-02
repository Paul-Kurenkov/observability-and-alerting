#!/bin/bash
set -eu

socket="/run/haproxy/admin.sock"
output="/var/lib/prometheus/node-exporter/haproxy.prom"
tmp="$(mktemp)"
csv="$(mktemp)"
trap 'rm -f "$tmp" "$csv"' EXIT

echo "show stat" | nc -U "$socket" > "$csv"

awk -F, '
    $1 == "site1_servers" && ($2 == "berlin" || $2 == "london") {
        value = ($18 == "UP") ? 1 : 0
        print "haproxy_server_up{site=\"site1\",server=\"" $2 "\"} " value
    }
    $1 == "site2_servers" && ($2 == "berlin" || $2 == "london") {
        value = ($18 == "UP") ? 1 : 0
        print "haproxy_server_up{site=\"site2\",server=\"" $2 "\"} " value
    }
' "$csv" > "$tmp"

if [ "$(wc -l < "$tmp")" -ne 4 ]; then
    echo "Ошибка: получено не четыре метрики HAProxy" >&2
    exit 1
fi

install -o root -g root -m 644 "$tmp" "$output"
