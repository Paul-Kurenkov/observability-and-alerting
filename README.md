# 📊 Observability & Alerting Stack

[← Back to Area57 Homelab](https://github.com/Paul-Kurenkov/area57-homelab)

Полный стек мониторинга и алертинга для домашней лаборатории **Area57**. Построен на базе Prometheus, Grafana, Node Exporter и SNMP Exporter. Включает кастомные скрипты для сбора метрик HAProxy и Keepalived, а также интеграцию с Telegram для уведомлений.

## 🏗️ Архитектура

Стек развернут на узле **london** (`192.168.15.220`), который собирает метрики со всех остальных машин лаборатории.

| Узел | IP-адрес | Роль в мониторинге |
|------|----------|-------------------|
| **london** | `192.168.15.220` | Prometheus, Grafana, Node Exporter, SNMP Exporter, HAProxy |
| **berlin** | `192.168.15.221` | Rsyslog (TLS), SNMP daemon, Nginx |
| **tokyo** | `192.168.15.222` | MariaDB Primary (метрики через Node Exporter) |
| **rome** | `192.168.15.223` | MariaDB Replica (метрики через Node Exporter) |

## 📸 Демонстрация работы

### Дашборд Grafana
*Визуализация метрик CPU, RAM, сети и дисков для узла london.*
<img src="docs/grafana-dashboard.png" width="100%" alt="Дашборд Grafana">

### Уведомления в Telegram
*Система автоматически оповещает об инцидентах и их восстановлении.*

<table>
  <tr>
    <td align="center" width="50%">
      <b>Сбой (Site1, Site2 недоступны)</b><br>
      <img src="docs/telegram-alert.png" width="90%" alt="Алерт о сбое">
    </td>
    <td align="center" width="50%">
      <b>Восстановление</b><br>
      <img src="docs/telegram-resolved.png" width="90%" alt="Алерт о восстановлении">
    </td>
  </tr>
</table>

### Схема мониторинга

```mermaid
graph TD
    subgraph "Area57"
        L[london 192.168.15.220]
        B[berlin 192.168.15.221]
        T[tokyo 192.168.15.222]
        R[rome 192.168.15.223]
    end

    subgraph "Мониторинг"
        P[Prometheus london:9090]
        G[Grafana london:3000]
        NE[Node Exporter london:9100]
        SE[SNMP Exporter london:9116]
        TG[Telegram Bot]
    end

    B -->|SNMP v3| SE
    L -->|Node Exporter| NE
    P -->|Scrape| NE
    P -->|Scrape| SE
    P -->|Scrape| L
    G -->|Query| P
    G -->|Alerts| TG
    T -->|rsyslog TLS| B
    R -->|rsyslog TLS| B
