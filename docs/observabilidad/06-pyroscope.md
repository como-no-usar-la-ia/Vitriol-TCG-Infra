# Pyroscope - Continuous Profiling

## Descripción

Pyroscope es una plataforma de continuous profiling que permite analizar el rendimiento de las aplicaciones a nivel de código. Identifica funciones que consumen más CPU/memoria.

## Propósito

- **Profiling continuo**: Muestras de CPU en tiempo real
- **Análisis de rendimiento**: Identificar hotspots
- **Optimización**: Encontrar funciones lentas
- **Debugging**: Entender comportamiento a nivel de código

## Configuración

### Pyroscope Server
- **URL**: http://pyroscope:4040
- **UI**: http://localhost:4040

### Cliente en BFF

El BFF está instrumentado con el cliente de Pyroscope:

```python
import pyroscope

pyroscope.configure(
    application_name="bff-service",
    server_address="http://pyroscope:4040",
    sample_rate=100,  # 100 muestras por segundo
    oncpu=True,       # Solo tiempo de CPU
    enable_logging=False,
)
```

### Dependencia

```toml
# microservices/bff/pyproject.toml
dependencies = [
    "pyroscope-io>=1.0.0",
]
```

### Dockerfile

```dockerfile
RUN pip install --no-cache-dir ... pyroscope-io
```

## Acceso

- **UI Web**: http://localhost:4040
- **API**: http://localhost:4040/api/
- **Container**: `mtcg-pyroscope`

## Uso

### Ver Perfiles en UI

1. Acceder a http://localhost:4040
2. Seleccionar aplicación `bff-service`
3. Elegir timeframe (últimos 15min, 1h, etc.)
4. Ver flamegraph

### Tipos de Vista

| Vista | Descripción |
|-------|-------------|
| **Flame Graph** | Visualización jerárquica de llamadas |
| **Table** | Lista ordenada por tiempo |
| **Top** | Funciones con más consumo |

### Flame Graph

El flame graph muestra:
- **Eje X**: Proporción del tiempo total
- **Eje Y**: Profundidad del call stack
- **Color**: Aleatorio (para diferenciar funciones)
- **Ancho**: Tiempo consumido por la función

Interpretación:
- **Towers anchos**: Funciones que consumen mucho tiempo
- **Towers altos**: Call stacks profundos

### Comparar Perfiles

1. Seleccionar dos timeframes
2. Click en **Comparison**
3. Ver diferencias (rojo = más tiempo, verde = menos)

## Instrumentar Otros Servicios

### Agregar Dependencia

```toml
# pyproject.toml
dependencies = [
    "pyroscope-io>=1.0.0",
]
```

### Agregar al Dockerfile

```dockerfile
RUN pip install --no-cache-dir ... pyroscope-io
```

### Inicializar en Código

```python
# main.py
import os

def init_pyroscope():
    pyroscope_url = os.getenv("PYROSCOPE_SERVER", "http://pyroscope:4040")
    try:
        import pyroscope
        pyroscope.configure(
            application_name="mi-servicio",
            server_address=pyroscope_url,
            sample_rate=100,
            oncpu=True,
            enable_logging=False,
        )
        logger.info("Pyroscope initialized", server=pyroscope_url)
    except Exception as e:
        logger.warning("Failed to initialize Pyroscope", error=str(e))
```

### Variable de Entorno

```yaml
# docker-compose.services.yml
environment:
  - PYROSCOPE_SERVER=http://pyroscope:4040
```

## Tags Personalizados

Agregar tags para filtrar perfiles:

```python
import pyroscope

pyroscope.tag({"environment": "production", "region": "us-east-1"})
```

En UI, filtrar por:
```
environment=production
```

## Profiling Manual

Para perfilar secciones específicas:

```python
import pyroscope

# Perfilar una función específica
@pyroscope.tag_wrapper({"function": "process_request"})
def process_request():
    # código costoso
    pass

# Perfilar bloque de código
with pyroscope.tag_wrapper({"operation": "db_query"}):
    # query costosa
    pass
```

## Métricas Disponibles

Pyroscope expone métricas propias:

```bash
curl http://localhost:4040/metrics
```

## Troubleshooting

### No Aparecen Perfiles

```bash
# Verificar que Pyroscope server está corriendo
curl http://localhost:4040/health

# Verificar que el cliente está configurado
docker exec mtcg-bff env | grep PYROSCOPE

# Verificar conectividad desde el servicio
docker exec mtcg-bff wget -q -O- http://pyroscope:4040/health

# Ver logs del servicio
docker logs mtcg-bff --tail 50 | grep -i pyroscope
```

### Perfiles Vacíos

- Verificar que `sample_rate` es apropiado (default: 100)
- Verificar que la aplicación tiene tráfico
- Verificar que `oncpu=True` (para CPU profiling)

### Alto Overhead

Si Pyroscope causa alto overhead:

1. Reducir `sample_rate`:
   ```python
   sample_rate=10  # Menos muestras
   ```

2. Usar profiling selectivo:
   ```python
   # Solo perfilar en producción con baja frecuencia
   if environment == "production":
       sample_rate = 10
   ```

## Configuración Avanzada

### Sampling Rate Diferencial

```python
pyroscope.configure(
    application_name="bff-service",
    server_address=pyroscope_url,
    sample_rate=100,
    gil_only=True,       # Solo threads que tienen GIL
    report_pid=True,     # Incluir PID en reportes
)
```

### Multi-Aplicación

Para servicios con múltiples componentes:

```python
# Componente principal
pyroscope.configure(
    application_name="bff-service",
)

# Sub-componente con tag
with pyroscope.tag_wrapper({"component": "auth"}):
    process_auth()
```

## Persistencia

Los perfiles se almacenan en el filesystem del container. No hay volume persistente configurado actualmente - los datos se pierden al reiniciar.

Para persistencia, agregar volume:

```yaml
# docker-compose.observability.yml
volumes:
  - pyroscope-data:/var/lib/pyroscope
```

## Mejores Prácticas

1. **Muestrear en producción**: Usar `sample_rate` bajo (10-50) para minimizar overhead
2. **Usar tags**: Filtrar por ambiente, región, versión
3. **Comparar**: Usar comparación para detectar regresiones
4. **Correlacionar**: Comparar con métricas de Prometheus
5. **No abusar**: No perfilar todo, solo lo importante
