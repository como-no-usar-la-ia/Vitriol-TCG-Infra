#!/bin/bash
# Script para limpiar y recrear la base de datos de pruebas
# Útil cuando hay cambios de schema o datos obsoletos que causan conflictos

set -e

# Colores para output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo -e "${YELLOW}======================================${NC}"
echo -e "${YELLOW}  Reset Base de Datos de Pruebas${NC}"
echo -e "${YELLOW}======================================${NC}"
echo ""

# Verificar que Docker Compose está disponible
if ! command -v docker &> /dev/null; then
    echo -e "${RED}Error: Docker no está instalado${NC}"
    exit 1
fi

# Verificar que estamos en el directorio correcto
if [ ! -f "docker-compose.yml" ]; then
    echo -e "${RED}Error: Ejecutar este script desde el directorio infra/${NC}"
    exit 1
fi

echo -e "${YELLOW}Este script:${NC}"
echo "  1. Detendrá los servicios Docker"
echo "  2. Borrará el volumen de PostgreSQL (¡todos los datos!)"
echo "  3. Levantará los servicios nuevamente"
echo "  4. Esperará a que PostgreSQL esté listo"
echo ""
echo -e "${RED}ADVERTENCIA: Esto borrará TODOS los datos de PostgreSQL${NC}"
read -p "¿Continuar? (s/N): " -n 1 -r
echo ""

if [[ ! $REPLY =~ ^[Ss]$ ]]; then
    echo "Cancelado."
    exit 0
fi

echo ""
echo -e "${YELLOW}Paso 1: Deteniendo servicios...${NC}"
docker compose down

echo ""
echo -e "${YELLOW}Paso 2: Borrando volumen de PostgreSQL...${NC}"
docker volume rm mtcg-postgres-data 2>/dev/null || echo "Volumen no existe o ya fue borrado"

echo ""
echo -e "${YELLOW}Paso 3: Levantando servicios...${NC}"
docker compose up -d

echo ""
echo -e "${YELLOW}Paso 4: Esperando a que PostgreSQL esté listo...${NC}"
for i in {1..30}; do
    if docker compose exec -T postgres pg_isready -U mtcg > /dev/null 2>&1; then
        echo -e "${GREEN}PostgreSQL está listo!${NC}"
        break
    fi
    echo "Esperando... ($i/30)"
    sleep 1
done

echo ""
echo -e "${YELLOW}Paso 5: Verificando schema...${NC}"
docker compose exec -T postgres psql -U mtcg -d mtcg -c "
    SELECT table_name, column_name, data_type
    FROM information_schema.columns
    WHERE table_name IN ('library_item', 'library_item_audit', 'ingestion', 'ingestion_item')
    AND column_name IN ('condition', 'action', 'status', 'source')
    AND data_type = 'smallint';
" | tail -n +2 | head -5

echo ""
echo -e "${GREEN}======================================${NC}"
echo -e "${GREEN}  Base de datos reseteada correctamente${NC}"
echo -e "${GREEN}======================================${NC}"
echo ""
echo "Ahora puedes ejecutar los tests:"
echo "  cd /home/desarrollador/ProyectoMagicTCG/microservices/library"
echo "  source .venv/bin/activate"
echo "  pytest tests/ -v"
