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

### Pruebas de conectividad ejecutadas

Conexión al propio contenedor Airflow:

```bash
docker compose exec airflow python -c "import socket; socket.create_connection(('localhost', 5432), timeout=5); print('Conexion OK')"
```

Resultado: ConnectionRefusedError [Errno 111].

Conexión mediante el nombre del servicio PostgreSQL:

```bash
docker compose exec airflow python -c "import socket; socket.create_connection(('postgres', 5432), timeout=5); print('Conexion OK')"
```

Resultado: Conexion OK.

La comparación permitió identificar que el problema estaba
en el direccionamiento entre contenedores y no en la
disponibilidad de PostgreSQL.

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

| Fase | Comando o acción | Qué quería comprobar | Resultado observado |
|---|---|---|---|
| Análisis | `cat Dockerfile` | Revisar instrucciones de construcción | Faltaban las dos instrucciones COPY |
| Análisis | `cat .dockerignore` | Revisar contexto de construcción | Solo se incluyen el DAG y el CSV |
| Análisis | `grep -nE 'csv\|/opt/airflow\|CSV_PATH' dags/etl_productos.py` | Identificar ruta del CSV | /opt/airflow/data/productos.csv |
| Análisis | `docker compose exec airflow airflow config get-value core dags_folder` | Identificar ruta de los DAGs | /opt/airflow/dags |
| Análisis | `docker inspect romero-antonio-contenedores-airflow-1 --format '{{json .Mounts}}'` | Identificar montajes locales | DAG y CSV mediante bind mounts |
| Configuración | Añadir instrucciones COPY al Dockerfile | Incorporar código y datos a la imagen | Dockerfile completado |
| Construcción | `docker build -t airflow-etl:1.0 .` | Construir imagen personalizada | Correcto, 1.7 segundos |

### Decisiones técnicas

- Se mantiene la imagen oficial de Apache Airflow como base.
- Se incorporan únicamente el DAG y el CSV necesarios.
- Se utiliza COPY --chown=airflow:root para asignar la propiedad de los archivos.
- Se utiliza .dockerignore para reducir el contexto de construcción y excluir archivos innecesarios.
- Se asigna la etiqueta 1.0 para identificar la primera versión de la imagen.

### Validación de la imagen

| Comando o acción | Qué quería comprobar | Resultado observado |
|---|---|---|
| `docker image ls airflow-etl` | Confirmar existencia de la imagen | airflow-etl:1.0, ID 7fb07c332358 |
| `docker history airflow-etl:1.0` | Inspeccionar capas de construcción | Dos nuevas capas COPY de 20.5 kB cada una |
| `docker run --rm --entrypoint python airflow-etl:1.0 -c "from pathlib import Path; print('DAG:', Path('/opt/airflow/dags/etl_productos.py').is_file()); print('CSV:', Path('/opt/airflow/data/productos.csv').is_file())"` | Verificar existencia de los archivos sin bind mounts | DAG: True, CSV: True |
| `docker run --rm --entrypoint python airflow-etl:1.0 -c "from pathlib import Path; print(Path('/opt/airflow/data/productos.csv').read_text())"` | Comprobar contenido del CSV | Tres productos originales |

### Conclusión

La imagen personalizada airflow-etl:1.0 incorpora correctamente el DAG y el CSV.

Se ha verificado el contenido mediante contenedores temporales independientes, sin utilizar Docker Compose ni montajes locales.

La imagen es portable respecto al código y los datos de entrada y puede distribuirse mediante un registro de imágenes. La ejecución completa sigue requiriendo PostgreSQL y la configuración correspondiente.

## 9. Despliegue en Kubernetes con Minikube

### Preparación del entorno

| Comando | Qué quería comprobar | Resultado observado |
|---|---|---|
| `minikube status` | Estado inicial del clúster | Detenido |
| `minikube start --driver=docker` | Arrancar el clúster local | Arranque correcto |
| `kubectl config current-context` | Verificar contexto activo | minikube |
| `kubectl get nodes -o wide` | Comprobar disponibilidad del nodo | Ready |
| `kubectl get deployments,pods,services` | Inspeccionar recursos existentes | Sin despliegues previos en default |
| `minikube image load airflow-etl:1.0` | Cargar la imagen personalizada | Carga correcta |
| `minikube image ls` | Verificar disponibilidad de la imagen | airflow-etl:1.0 disponible |

### Creación y validación del Deployment

| Comando | Qué quería comprobar | Resultado observado |
|---|---|---|
| `kubectl apply --dry-run=server -f k8s/airflow-deployment.yaml` | Validar el manifiesto YAML | Validación correcta |
| `kubectl apply -f k8s/airflow-deployment.yaml` | Crear el Deployment | Deployment creado |
| `kubectl get deployments` | Comprobar estado del despliegue | Inicialmente 0/1 durante el arranque |
| `kubectl get replicasets` | Verificar gestión de réplicas | Una réplica disponible |
| `kubectl get pods -o wide` | Comprobar estado del Pod | Running, 1/1, 0 reinicios |
| `kubectl rollout status deployment/airflow-etl --timeout=300s` | Confirmar despliegue satisfactorio | Successfully rolled out |
| `kubectl logs deployment/airflow-etl --tail=80` | Revisar inicialización de Airflow | Inicialización correcta, advertencias no bloqueantes |
| `kubectl get deployments,replicasets,pods` | Verificar estado final de los recursos | Todos los recursos disponibles |

### Acceso y validación de Airflow

| Comando o acción | Qué quería comprobar | Resultado observado |
|---|---|---|
| `kubectl exec deployment/airflow-etl -- airflow dags list` | Verificar reconocimiento del DAG | etl_productos registrado |
| `kubectl port-forward deployment/airflow-etl 8083:8080` | Habilitar acceso local al Pod | Túnel establecido correctamente |
| Acceso a http://localhost:8083 | Verificar interfaz web | Airflow accesible |
| Inspección visual del DAG | Comprobar tareas y ejecuciones | Tres tareas reconocidas y cero ejecuciones |
| Ctrl+C | Cerrar el túnel | Fin del port-forward |

### Retirada del Deployment

| Comando | Qué quería comprobar | Resultado observado |
|---|---|---|
| `kubectl delete -f k8s/airflow-deployment.yaml` | Eliminar el Deployment | Eliminado correctamente |
| `kubectl get deployments,replicasets,pods` | Verificar eliminación de recursos | No resources found in default namespace |
| `minikube image ls` | Comprobar conservación de la imagen | airflow-etl:1.0 sigue disponible |

### Conclusión

Se ha desplegado correctamente la imagen personalizada de Airflow
en un clúster local de Kubernetes mediante Minikube.

Se ha comprobado la disponibilidad del Deployment, la creación
automática del ReplicaSet y del Pod, el reconocimiento del DAG
y el acceso a la interfaz mediante port-forward.

No se ha ejecutado la ETL en Kubernetes, respetando el alcance
establecido en las instrucciones del ejercicio.

Finalmente, se ha eliminado el Deployment y sus recursos asociados,
conservando la imagen personalizada en Minikube.