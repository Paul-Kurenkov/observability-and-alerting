#!/bin/bash

set -u

output="/var/lib/prometheus/node-exporter/keepalived.prom"
tmp="${output}.tmp"

ssh_cmd=(
    /usr/bin/ssh
    -i /home/user/.ssh/keepalived_monitor
    -o IdentitiesOnly=yes
    -o BatchMode=yes
    -o ConnectTimeout=3
    -o StrictHostKeyChecking=yes
    -o UserKnownHostsFile=/home/user/.ssh/known_hosts
)

debian_vip=0
alse_vip=0
ssh_ok=0
owner="unknown"
owner_num=0
reason="unknown"

# Проверяем VIP на london.
if /usr/sbin/ip -4 addr show dev enp0s8 |
    /usr/bin/grep -q '192\.168\.15\.100/24'; then
    debian_vip=1
fi

# Проверяем VIP на berlin через SSH.
remote_vip=$(
    "${ssh_cmd[@]}" astra@192.168.15.221 \
        'sudo -n /usr/sbin/ip -4 addr show dev eth1' 2>/dev/null
) && ssh_ok=1

if [ "$ssh_ok" -eq 1 ]; then
    if printf '%s\n' "$remote_vip" |
        /usr/bin/grep -q '192\.168\.15\.100/24'; then
        alse_vip=1
    fi
fi

# Определяем фактического владельца VIP.
if [ "$debian_vip" -eq 1 ] && [ "$alse_vip" -eq 0 ]; then
    owner="london"
    owner_num=1
elif [ "$debian_vip" -eq 0 ] &&
     [ "$alse_vip" -eq 1 ] &&
     [ "$ssh_ok" -eq 1 ]; then
    owner="berlin"
    owner_num=2
fi

# Читаем журнал Keepalived на berlin через SSH.
logs=$(
    "${ssh_cmd[@]}" astra@192.168.15.221 \
        'sudo -n journalctl -u keepalived -n 500 --no-pager -o cat' \
        2>/dev/null
) || logs=""

if [ -n "$logs" ]; then

    # Определяем последнее событие перехода VRRP.
    last_state=$(
        printf '%s\n' "$logs" |
        /usr/bin/grep -E 'Entering (MASTER|BACKUP) STATE' |
        /usr/bin/tail -n 1 || true
    )

    # Получаем контекст именно последнего перехода.
    transition_context=$(
        printf '%s\n' "$logs" |
        /usr/bin/awk '
            {
                lines[NR] = $0
            }
            /Entering (MASTER|BACKUP) STATE/ {
                state_line = NR
            }
            END {
                if (state_line > 0) {
                    start = state_line - 8
                    if (start < 1) start = 1
                    for (i = start; i <= state_line; i++)
                        print lines[i]
                }
            }
        '
    )

    if printf '%s\n' "$last_state" |
        /usr/bin/grep -q 'Entering BACKUP STATE'; then

        # berlin уступил MASTER узлу london.
        if printf '%s\n' "$transition_context" |
            /usr/bin/grep -q \
                'Master received advert from 10\.10\.10\.1 with higher priority'; then
            reason="london_higher_priority"
        else
            reason="backup_transition_other"
        fi

    elif printf '%s\n' "$last_state" |
        /usr/bin/grep -q 'Entering MASTER STATE'; then

        # Проверяем, не зафиксирован ли сбой локальной проверки HAProxy.
        if printf '%s\n' "$transition_context" |
            /usr/bin/grep -Eq \
                'VRRP_Script\(chk_haproxy\) failed|Script `chk_haproxy` now returning [1-9]'; then
            reason="haproxy_check_failed"

        # london объявлял более низкий приоритет.
        elif printf '%s\n' "$transition_context" |
            /usr/bin/grep -Eq \
                'received lower priority|discarding'; then
            reason="peer_lower_priority"

        else
            reason="master_transition_other"
        fi
    fi
fi

# Формируем файл метрик Prometheus.
cat > "$tmp" <<EOF
keepalived_vip_present{host="london",vip="192.168.15.100"} $debian_vip
keepalived_vip_present{host="berlin",vip="192.168.15.100"} $alse_vip
keepalived_vip_owner{vip="192.168.15.100"} $owner_num
keepalived_vip_state{vip="192.168.15.100",owner="$owner",reason="$reason"} 1
keepalived_berlin_ssh_up $ssh_ok
EOF

# Устанавливаем права и публикуем метрики.
chmod 644 "$tmp"
mv "$tmp" "$output"
