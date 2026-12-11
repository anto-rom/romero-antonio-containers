# Comandos y resultados

Registro cronológico de los comandos ejecutados, su finalidad y los resultados obtenidos durante el proyecto de contenedores y virtualización.

## 1. Preparación del entorno

| Fase | Comando o acción | Qué quería comprobar | Resultado observado |
|---|---|---|---|
| Preparación | `docker version` | Validar Docker Engine | 29.10.1 |
| Preparación | `docker compose version` | Validar Docker Compose | 5.8.1 |
| Preparación | `docker run --rm hello-world` | Verificar ejecución de contenedores | Correcto |
| Preparación | `kubectl version --client` | Validar cliente Kubernetes | 1.36.1 |
| Preparación | `minikube version` | Validar Minikube | 1.39.0 |
| Repositorio | `git clone` | Descargar material original | Correcto |
| Repositorio | `cp -a` | Copiar archivos del ejercicio | Correcto |
| Repositorio | `git init -b main` | Inicializar repositorio independiente | Correcto |
| Repositorio | `git remote -v` | Verificar repositorio remoto | Correcto |
| Repositorio | `git push -u origin main` | Publicar proyecto en GitHub | Correcto |

## 2. Validación y despliegue de Docker Compose

| Fase | Comando o acción | Qué quería comprobar | Resultado observado |
|---|---|---|---|
| Configuración | `docker compose config -q` | Validar configuración YAML | Código de salida 0 |
| Configuración | `docker compose config --services` | Identificar servicios | postgres y airflow |
| Configuración | `docker compose config --images` | Identificar imágenes | Airflow 3.3.1 y PostgreSQL 18 Alpine |
| Configuración | `docker compose config --volumes` | Identificar volúmenes | postgres_data |
| Despliegue | `docker compose up -d` | Arrancar infraestructura | Ambos contenedores iniciados |
| Despliegue | `docker compose ps -a` | Verificar estado | PostgreSQL healthy y Airflow Up |
| Diagnóstico | `docker compose logs --tail=50 postgres` | Verificar inicialización | PostgreSQL 18.7 operativo |
| Diagnóstico | `docker compose logs --tail=100 airflow` | Verificar metadatos | Tablas creadas correctamente |
| Validación | Acceso a localhost:8082 | Comprobar interfaz de Airflow | Interfaz operativa |

## 3. Diagnóstico del fallo de conexión

| Fase | Comando o acción | Qué quería comprobar | Resultado observado |
|---|---|---|---|
| ETL | Primera ejecución manual del DAG | Validar pipeline original | Fallo en la tarea cargar |
| Diagnóstico | `docker compose exec airflow printenv ETL_DB_HOST` | Identificar host de destino | localhost |
| Diagnóstico | Prueba TCP a localhost:5432 | Verificar conectividad | Connection refused |
| Diagnóstico | Prueba TCP a postgres:5432 | Verificar red interna | Conexión correcta |

## 4. Corrección del fallo

| Fase | Comando o acción | Qué quería comprobar | Resultado observado |
|---|---|---|---|
| Corrección | Modificación de ETL_DB_HOST en .env | Corregir direccionamiento | postgres |
| Corrección | Actualización de .env.example | Garantizar reproducibilidad | postgres |
| Corrección | Actualización de docker-compose.yml | Corregir valor predeterminado | postgres |
| Corrección | `docker compose config -q` | Validar nueva configuración | Código de salida 0 |
| Corrección | `docker compose up -d --force-recreate --no-deps airflow` | Aplicar nueva configuración | Airflow recreado |
| Verificación | `docker compose ps -a` | Verificar estado de los servicios | Ambos operativos |
| Verificación | `docker compose exec airflow printenv ETL_DB_HOST` | Confirmar nuevo host | postgres |
| Verificación | Conexión mediante psycopg2 | Validar acceso a PostgreSQL | Conexión correcta |

## 5. Ejecución y validación del proceso ETL

| Fase | Comando o acción | Qué quería comprobar | Resultado observado |
|---|---|---|---|
| ETL | Nueva ejecución manual del DAG | Ejecutar pipeline corregido | 3 registros cargados |
| Validación | `docker compose exec postgres psql -U airflow -d datos -c "SELECT id, nombre, precio_con_iva FROM productos ORDER BY id;"` | Comprobar transformación | Nombres normalizados e IVA correcto |
| Validación | `docker compose exec postgres psql -U airflow -d datos -c "SELECT COUNT(*) AS total_productos FROM productos;"` | Comprobar número de registros | 3 registros |

### Resultados obtenidos

| ID | Producto | Precio original | Precio con IVA |
|---:|---|---:|---:|
| 1 | TECLADO | 20.00 | 24.20 |
| 2 | RATON | 10.00 | 12.10 |
| 3 | PANTALLA | 100.00 | 121.00 |

## 6. Prueba de idempotencia


| Fase | Comando o acción | Qué quería comprobar | Resultado observado |
|---|---|---|---|
| Idempotencia | Segunda ejecución exitosa del DAG | Comportamiento ante datos repetidos | 3 registros adicionales |
| Validación | `docker compose exec postgres psql -U airflow -d datos -c "SELECT id, nombre, precio_con_iva FROM productos ORDER BY id;"` | Inspeccionar registros | 6 registros |
| Validación | `docker compose exec postgres psql -U airflow -d datos -c "SELECT COUNT(*) AS total_productos FROM productos;"` | Comprobar número de registros | 6 registros |
| Duplicados | `docker compose exec postgres psql -U airflow -d datos -c "SELECT nombre, COUNT(*) AS apariciones FROM productos GROUP BY nombre HAVING COUNT(*) > 1 ORDER BY nombre;"` | Identificar duplicados | 3 productos con 2 apariciones cada uno |

### Resultados

| Indicador | Primera ejecución | Segunda ejecución |
|---|---:|---:|
| Registros totales | 3 | 6 |
| Productos distintos | 3 | 3 |
| Registros redundantes | 0 | 3 |

### Conclusión

El pipeline no es idempotente. Cada ejecución inserta nuevamente los registros del CSV sin comprobar su existencia previa.

En un entorno productivo, este comportamiento podría generar problemas de calidad de datos, duplicidades y resultados incorrectos en los análisis posteriores.

Una posible mejora sería implementar una clave de negocio y una estrategia UPSERT. Se mantiene el comportamiento original para demostrar el resultado de la prueba.

## 7. Prueba de persistencia

| Fase | Comando o acción | Qué quería comprobar | Resultado observado |
|---|---|---|---|
| Persistencia | `docker volume ls` | Identificar volúmenes existentes | postgres_data disponible |
| Persistencia | `docker volume inspect romero-antonio-contenedores_postgres_data` | Inspeccionar características del volumen | Driver local y almacenamiento persistente |
| Persistencia | `docker inspect romero-antonio-contenedores-postgres-1 --format '{{json .Mounts}}'` | Identificar puntos de montaje | Bind mount de inicialización y volumen persistente |
| Eliminación | `docker compose down` | Eliminar contenedores y red | Ambos contenedores y red eliminados |
| Verificación | `docker compose ps -a` | Confirmar eliminación | No existen contenedores del proyecto |
| Verificación | `docker volume ls` | Comprobar conservación del volumen | postgres_data sigue disponible |
| Recuperación | `docker compose up -d` | Recrear infraestructura | Ambos contenedores recreados |
| Verificación | `docker compose ps -a` | Comprobar estado | PostgreSQL healthy y Airflow Up |
| Validación | `docker compose exec postgres psql -U airflow -d datos -c "SELECT COUNT(*) AS total_productos FROM productos;"` | Comprobar persistencia | 6 registros |
| Validación | `docker compose exec postgres psql -U airflow -d datos -c "SELECT id, nombre, precio_con_iva FROM productos ORDER BY id;"` | Verificar integridad de los datos | Los seis registros permanecen intactos |

### Resultados

| Indicador | Antes de eliminar | Después de recrear |
|---|---:|---:|
| Contenedores activos | 2 | 2 |
| Volumen persistente | 1 | 1 |
| Registros almacenados | 6 | 6 |
| Productos distintos | 3 | 3 |
| Registros perdidos | 0 | 0 |

### Conclusión

La prueba demuestra que el ciclo de vida de los datos es independiente del ciclo de vida de los contenedores.

El volumen postgres_data permanece disponible después de ejecutar docker compose down y vuelve a montarse cuando se recrean los contenedores.

Los seis registros conservan sus identificadores, nombres y precios originales sin necesidad de ejecutar nuevamente el DAG.

No se ha utilizado el parámetro -v, ya que habría eliminado el volumen gestionado por Docker Compose.

## 8. Construcción de imagen Docker

Pendiente de ejecución.

## 9. Despliegue en Kubernetes

Pendiente de ejecución.