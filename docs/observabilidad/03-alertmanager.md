# Alertmanager - Gestión de Alertas

## Descripción

Alertmanager es el componente encargado de recibir alertas de Prometheus, deduplicarlas, agruparlas y enviar notificaciones a los canales configurados (email, Slack, etc.).

## Propósito

- **Recepción de alertas**: Recibe alertas de Prometheus
- **Deduplicación**: Evita alertas duplicadas
- **Agrupamiento**: Agrupa alertas relacionadas
- **Enrutamiento**: Dirige alertas según severidad
- **Silenciamiento**: Permite silenciar alertas temporalmente
- **Notificaciones**: Email, Slack, PagerDuty, webhooks

## Configuración

### Archivo Principal
```
infra/alertmanager/alertmanager.yml
```

### Configuración Actual

```yaml
global:
  resolve_timeout: 5m
  smtp_smarthost: 'smtp.gmail.com:587'
  smtp_from: 'correo-2@example.invalid'
  smtp_auth_username: 'correo-2@example.invalid'
  smtp_auth_password: '__REDACTADO_ALERTMANAGER_SMTP_PASSWORD__'
  smtp_require_tls: true

route:
  group_by: ['alertname', 'cluster', 'service']
  group_wait: 10s
  group_interval: 10s
  repeat_interval: 12h
  receiver: 'default'
  routes:
    - match:
        severity: critical
      receiver: 'critical'
    - match:
        severity: warning
      receiver: 'warning'

receivers:
  - name: 'default'
    email_configs:
      - to: 'correo-2@example.invalid'
        send_resolved: true

  - name: 'critical'
    email_configs:
      - to: 'correo-redactado@example.invalid'
        send_resolved: true
        headers:
          Subject: '[CRITICAL] MTCG Alert: {{ .GroupLabels.alertname }}'

  - name: 'warning'
    email_configs:
      - to: 'correo-redactado@example.invalid'
        send_resolved: true
        headers:
          Subject: '[WARNING] MTCG Alert: {{ .GroupLabels.alertname }}'
```

## Acceso

- **UI Web**: http://localhost:9093
- **API**: http://localhost:9093/api/v2/
- **Container**: `mtcg-alertmanager`

## Alertas Configuradas

### Service Alerts (Grupo)

| Alerta | Condición | Severidad | Wait |
|--------|-----------|-----------|------|
| `ServiceDown` | `up == 0` | Critical | 1m |
| `HighErrorRate` | Error rate > 5% | Warning | 5m |
| `HighLatency` | P95 > 1s | Warning | 5m |

### Worker Alerts (Grupo)

| Alerta | Condición | Severidad | Wait |
|--------|-----------|-----------|------|
| `WorkerDown` | Worker `up == 0` | Critical | 2m |

### Database Alerts (Grupo)

| Alerta | Condición | Severidad | Wait |
|--------|-----------|-----------|------|
| `PostgresDown` | `up{job="postgres"} == 0` | Critical | 1m |
| `PostgresTooManyConnections` | Conexiones > 80 | Warning | 5m |
| `PostgresSlowQueries` | Query > 30s | Warning | 2m |

## Uso

### Ver Alertas Activas

```bash
# Via API
curl http://localhost:9093/api/v2/alerts | jq '.[] | {labels: .labels, status: .status.state}'

# Via UI
# Navegar a http://localhost:9093
```

### Crear Silencio

Un silencio evita que una alerta genere notificaciones temporalmente.

**Via UI:**
1. Acceder a http://localhost:9093
2. Click en **Silences** → **New Silence**
3. Configurar:
   - Matchers: `alertname=ServiceDown`
   - Duration: 1h
   - Created by: tu nombre
   - Comment: razón del silencio
4. Click en **Create**

**Via API:**
```bash
curl -X POST http://localhost:9093/api/v2/silences \
  -H "Content-Type: application/json" \
  -d '{
    "matchers": [{"name": "alertname", "value": "ServiceDown", "isRegex": false}],
    "startsAt": "2026-02-18T20:00:00Z",
    "endsAt": "2026-02-18T21:00:00Z",
    "createdBy": "admin",
    "comment": "Maintenance window"
  }'
```

### Ver Silencios Activos

```bash
curl http://localhost:9093/api/v2/silences | jq '.[] | select(.status.state == "active")'
```

### Probar Notificaciones

1. Detener un servicio temporalmente:
   ```bash
   docker compose stop catalog
   ```

2. Esperar ~1 minuto (group_wait + for duration)

3. Verificar email recibido

4. Restaurar servicio:
   ```bash
   docker compose start catalog
   ```

5. Verificar email de resolución

## Flujo de Alertas

```
┌─────────────┐     ┌──────────────┐     ┌─────────────┐
│  Servicio   │────▶│  Prometheus  │────▶│ Alertmanager│
│  /metrics   │     │  (eval rules)│     │  (routing)  │
└─────────────┘     └──────────────┘     └──────┬──────┘
                                                │
                        ┌───────────────────────┼───────────────────────┐
                        ▼                       ▼                       ▼
                   ┌─────────┐           ┌─────────┐           ┌─────────┐
                   │  Email  │           │  Slack  │           │ Webhook │
                   └─────────┘           └─────────┘           └─────────┘
```

## Configuración Adicional

### Agregar Slack como Notificación

1. Crear Slack Webhook:
   - Ir a https://api.slack.com/apps
   - Crear app con Incoming Webhooks
   - Copiar webhook URL

2. Editar `alertmanager.yml`:

```yaml
receivers:
  - name: 'slack'
    slack_configs:
      - channel: '#alerts'
        send_resolved: true
        api_url: '__REDACTADO_URL_DE_WEBHOOK_DE_INFRA__'
        title: 'Alert: {{ .GroupLabels.alertname }}'
        text: >-
          {{ range .Alerts }}
          Alert: {{ .Annotations.summary }}
          Description: {{ .Annotations.description }}
          {{ end }}
```

3. Agregar a ruta:

```yaml
routes:
  - match:
      severity: critical
    receiver: 'slack'
```

### Agregar Webhook

```yaml
receivers:
  - name: 'webhook'
    webhook_configs:
      - url: 'http://mi-servicio:8080/alerts'
        send_resolved: true
```

## Troubleshooting

### Alertas No Llegan

```bash
# Verificar que Prometheus está enviando
curl http://localhost:9090/api/v1/alerts | jq '.data.alerts[] | select(.state == "firing")'

# Ver logs de Alertmanager
docker logs mtcg-alertmanager --tail 50 | grep -i error

# Verificar configuración cargada
curl http://localhost:9093/api/v2/status | jq '.configYaml'
```

### Email No Enviado

```bash
# Ver logs de envío
docker logs mtcg-alertmanager --tail 100 | grep -i "notify\|email"

# Errores comunes:
# - SMTP connection timeout: verificar firewall
# - Auth failed: verificar credenciales
# - TLS error: verificar certificados
```

### Recargar Configuración

```bash
# Via signal
docker kill --signal=SIGHUP mtcg-alertmanager

# Via API (si está habilitado)
curl -X POST http://localhost:9093/-/reload

# O reiniciar container
docker compose -f docker-compose.yml -f docker-compose.observability.yml restart alertmanager
```

## Inhibit Rules

Las reglas de inhibición evitan alertas redundantes:

```yaml
inhibit_rules:
  - source_match:
      severity: 'critical'
    target_match:
      severity: 'warning'
    equal: ['alertname', 'cluster', 'service']
```

Esto significa: si hay una alerta CRITICAL para un servicio, no enviar alertas WARNING para el mismo servicio.
