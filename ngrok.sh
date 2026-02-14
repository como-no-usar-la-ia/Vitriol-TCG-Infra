#!/bin/bash
# Gestión de ngrok para MTCG
# Uso: ./ngrok.sh {start|stop|status|restart|url}

NGROK_API="http://127.0.0.1:4045"
BACKEND_URL="http://localhost:8000"

status() {
    echo "=== ngrok Status ==="
    response=$(curl -s "$NGROK_API/api/tunnels" 2>/dev/null)

    if [ -z "$response" ] || echo "$response" | grep -q "Not Found"; then
        echo "ngrok not responding or no tunnels active"
        echo ""
        echo "Procesos ngrok:"
        ps aux | grep -E "[n]grok" || echo "  (ninguno)"
        return 1
    fi

    echo "$response" | python3 -c "
import sys,json
try:
    data = json.load(sys.stdin)
    tunnels = data.get('tunnels', [])
    if tunnels:
        for t in tunnels:
            print(f\"  Tunnel: {t['name']}\")
            print(f\"  URL:    {t['public_url']}\")
            print(f\"  Target: {t['config']['addr']}\")
    else:
        print('  No tunnels active')
except Exception as e:
    print(f'  Error parsing response: {e}')
"
    return 0
}

url() {
    curl -s "$NGROK_API/api/tunnels" 2>/dev/null | python3 -c "
import sys,json
try:
    data = json.load(sys.stdin)
    tunnels = data.get('tunnels', [])
    if tunnels:
        print(tunnels[0]['public_url'])
except:
    pass
"
}

start() {
    # Check if already running
    if curl -s "$NGROK_API/api/tunnels" 2>/dev/null | grep -q "public_url"; then
        echo "ngrok already running"
        status
        return 0
    fi

    # Check backend
    echo "Verificando backend..."
    if ! curl -s "$BACKEND_URL/health" > /dev/null 2>&1; then
        echo "ERROR: Backend no responde en $BACKEND_URL"
        echo "Ejecuta primero: cd infra && make full"
        return 1
    fi
    echo "Backend OK"

    echo "Iniciando ngrok..."
    nohup ngrok http 8000 &>/tmp/ngrok.log &
    sleep 3

    # Verify it started
    if curl -s "$NGROK_API/api/tunnels" 2>/dev/null | grep -q "public_url"; then
        echo "ngrok iniciado correctamente"
        status
    else
        echo "ERROR: ngrok no pudo iniciar. Revisar /tmp/ngrok.log"
        cat /tmp/ngrok.log 2>/dev/null
        return 1
    fi
}

stop() {
    echo "Deteniendo ngrok..."
    pkill -f ngrok 2>/dev/null && echo "ngrok detenido" || echo "ngrok no estaba corriendo"
}

case "$1" in
    start)   start ;;
    stop)    stop ;;
    status)  status ;;
    restart) stop; sleep 1; start ;;
    url)     url ;;
    *)
        echo "MTCG ngrok Helper"
        echo ""
        echo "Uso: $0 {start|stop|status|restart|url}"
        echo ""
        echo "Comandos:"
        echo "  start   - Iniciar ngrok (verifica backend primero)"
        echo "  stop    - Detener ngrok"
        echo "  status  - Ver estado del túnel"
        echo "  restart - Reiniciar ngrok"
        echo "  url     - Mostrar solo la URL pública"
        echo ""
        echo "Puerto API ngrok: 4045 (configurado para evitar conflicto con Pyroscope en 4040)"
        ;;
esac
