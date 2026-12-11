# Entrega final — ETL con Airflow y PostgreSQL

## Alumno y repositorio

- **Nombre:** Antonio Romero González
- **Repositorio:** https://github.com/anto-rom/romero-antonio-containers
- **Formación:** PontIA — Máster de Data Engineering
- **Módulo:** Contenedores y Visualización

## 1. Objetivo del proyecto

Desplegar un proceso ETL orquestado mediante Apache Airflow,
utilizando Docker Compose y PostgreSQL.

El proyecto incluye el diagnóstico y resolución de un fallo
de configuración, la validación de los datos transformados,
la comprobación de la persistencia, la construcción de una
imagen Docker personalizada y su despliegue local en Kubernetes.

## 2. Requisitos y entorno utilizado

| Componente | Versión |
|---|---|
| Sistema operativo | Windows 11 Pro 26H2 |
| Terminal | Git Bash |
| Docker Engine | 29.10.1 |
| Docker Compose | 5.8.1 |
| Apache Airflow | 3.3.1 |
| Python de la imagen Airflow | 3.14 |
| PostgreSQL | 18.7 Alpine |
| Minikube | 1.39.0 |
| kubectl | 1.36.1 |
| Kubernetes | 1.37.0 |
| Container runtime de Minikube | containerd 2.3.4 |

Es necesario disponer de Docker operativo. Minikube y kubectl
solo son necesarios para el ejercicio de Kubernetes.

## 3. Arquitectura del proyecto

```mermaid
flowchart LR
    CSV["productos.csv"] --> E["Extraer"]
    subgraph Airflow
        E --> T["Transformar"]
        T --> C["Cargar"]
    end
    C --> DB["PostgreSQL: datos"]
    Airflow --> META["PostgreSQL: airflow"]
    DB --> V["Volumen postgres_data"]
    META --> V
```

Docker Compose gestiona dos servicios:

- **Airflow:** orquesta y ejecuta las tareas del DAG.
- **PostgreSQL:** almacena los metadatos de Airflow y los
  resultados del proceso ETL.

PostgreSQL contiene dos bases de datos:

- `airflow`: almacena los metadatos y el historial de ejecuciones.
- `datos`: almacena los resultados de la ETL.

La comunicación entre los contenedores utiliza la red interna
de Docker Compose y la resolución DNS mediante nombres de servicio.

Airflow utiliza el nombre `postgres` para acceder a PostgreSQL
a través del puerto interno 5432.

La comprobación de estado de PostgreSQL utiliza `pg_isready`.
Docker Compose espera a que PostgreSQL esté disponible antes
de iniciar Airflow.

## 4. Estructura del repositorio

```text
.
├── .dockerignore
├── .env.example
├── .gitignore
├── COMANDOS.md
├── Dockerfile
├── FALLOS.md
├── README.md
├── docker-compose.yml
├── dags/
│   └── etl_productos.py
├── data/
│   └── productos.csv
├── evidencias/
├── k8s/
│   └── airflow-deployment.yaml
└── postgres-init/
    └── 01-crear-base-datos.sql
```

## 5. Preparar y arrancar el proyecto

Clonar el repositorio:

```bash
git clone https://github.com/anto-rom/romero-antonio-containers.git
cd romero-antonio-containers
```

Crear el archivo de configuración local:

```bash
cp .env.example .env
```

Editar `.env` y utilizar una contraseña local de prueba.
Mantener `ETL_DB_HOST=postgres`.

El archivo `.env` está excluido de Git mediante `.gitignore`.

Validar la configuración:

```bash
docker compose config -q
```

Arrancar los servicios:

```bash
docker compose up -d
```

Comprobar el estado y los logs:

```bash
docker compose ps
docker compose logs --tail=50 postgres
docker compose logs --tail=100 airflow
```

Esperar a que PostgreSQL esté healthy y Airflow esté disponible.

Abrir la interfaz de Airflow:

http://localhost:8082

Si se solicitan credenciales, consultar los logs locales de
arranque de Airflow.

Localizar el DAG `etl_productos`, activarlo si fuera necesario
y ejecutarlo manualmente.

## 6. Diagnóstico y resolución del fallo inicial

Durante la primera ejecución del DAG, las tareas de extracción
y transformación finalizaron correctamente, pero la tarea
de carga falló.

Se comprobó que PostgreSQL estaba operativo y que la variable
`ETL_DB_HOST` tenía el valor `localhost`.

Las pruebas de conectividad realizadas desde el contenedor
Airflow demostraron que:

- localhost:5432 rechazaba la conexión.
- postgres:5432 permitía establecer la conexión.

La causa raíz era el uso incorrecto de localhost para acceder
a otro contenedor.

Se corrigió la variable ETL_DB_HOST en `.env`, `.env.example`
y en el valor predeterminado de `docker-compose.yml`.

Después se recreó únicamente Airflow:

```bash
docker compose up -d --force-recreate --no-deps airflow
```

Se verificó la conexión autenticada mediante psycopg2 y se
ejecutó nuevamente el DAG con resultados satisfactorios.

El diagnóstico completo se encuentra en [FALLOS.md](FALLOS.md).

Evidencias:

- [Ejecución fallida](evidencias/05-dag-ejecucion-fallida.png)
- [Diagnóstico de conectividad](evidencias/06-diagnostico-conectividad.png)

## 7. Funcionamiento del proceso ETL

[Evidencia de ejecución exitosa](evidencias/08-dag-ejecucion-exitosa.png)

El DAG etl_productos contiene tres tareas:

### Extraer

Lee los registros del archivo data/productos.csv.

### Transformar

- Elimina los espacios sobrantes de los nombres.
- Convierte los nombres a mayúsculas.
- Calcula el precio final aplicando un 21 % de IVA.

### Cargar

Inserta los registros transformados en la tabla productos
de la base de datos datos de PostgreSQL.

### Validación de resultados

```bash
docker compose exec postgres psql -U airflow -d datos -c "SELECT id, nombre, precio_con_iva FROM productos ORDER BY id;"
```

Resultados obtenidos tras la primera ejecución exitosa:

| ID | Producto | Precio original | Precio con IVA |
|---:|---|---:|---:|
| 1 | TECLADO | 20.00 | 24.20 |
| 2 | RATON | 10.00 | 12.10 |
| 3 | PANTALLA | 100.00 | 121.00 |

Se verificó que los tres registros fueron cargados correctamente
y que las transformaciones coincidían con los resultados esperados.

[Evidencia de validación de datos](evidencias/09-validacion-datos-etl.png)

## 8. Prueba de idempotencia

Se ejecutó nuevamente el DAG con el mismo archivo CSV.

| Indicador | Primera ejecución exitosa | Segunda ejecución exitosa |
|---|---:|---:|
| Registros totales | 3 | 6 |
| Productos distintos | 3 | 3 |
| Registros redundantes | 0 | 3 |

Consulta de duplicados:

```bash
docker compose exec postgres psql -U airflow -d datos -c "SELECT nombre, COUNT(*) AS apariciones FROM productos GROUP BY nombre HAVING COUNT(*) > 1 ORDER BY nombre;"
```

Se comprobó que cada producto aparecía dos veces.

El pipeline no es idempotente, ya que cada ejecución inserta
nuevamente los datos sin comprobar si existen previamente.

Se ha mantenido el comportamiento original del DAG para
documentar el resultado solicitado en el ejercicio.

Una posible mejora sería definir una clave de negocio y
utilizar una estrategia UPSERT para evitar duplicidades.

## 9. Persistencia y limpieza

[Evidencia de persistencia](evidencias/15-validacion-persistencia.png)
PostgreSQL utiliza un volumen con nombre, postgres_data,
montado en /var/lib/postgresql.

El volumen permite conservar los datos independientemente
del ciclo de vida del contenedor.

El script SQL de postgres-init se ejecuta durante la
inicialización de un volumen vacío y crea la base datos.

Para comprobar la persistencia se ejecutaron los comandos:

```bash
docker volume ls
docker compose down
docker compose up -d
```

Después de recrear los contenedores se consultó nuevamente
la tabla productos.

```bash
docker compose exec postgres psql -U airflow -d datos -c "SELECT COUNT(*) AS total_productos FROM productos;"
```

| Indicador | Antes | Después |
|---|---:|---:|
| Registros almacenados | 6 | 6 |
| Productos distintos | 3 | 3 |
| Registros perdidos | 0 | 0 |

Los datos se conservaron sin necesidad de ejecutar nuevamente
el DAG.

Para detener el proyecto conservando los datos:

```bash
docker compose down
```

Para eliminar también el volumen y las bases de datos:

```bash
docker compose down -v
```

**Advertencia:** este último comando elimina los datos
persistentes. No debe utilizarse si se desean conservar
los resultados de la ETL.

## 10. Construcción de una imagen Docker personalizada

[Evidencia de validación del contenido de la imagen](evidencias/19-validacion-contenido-imagen.png)

Se completó el Dockerfile utilizando la imagen oficial de
Apache Airflow como base.

```dockerfile
FROM apache/airflow:3.3.1-python3.14

COPY --chown=airflow:root dags/etl_productos.py /opt/airflow/dags/etl_productos.py

COPY --chown=airflow:root data/productos.csv /opt/airflow/data/productos.csv
```

El archivo .dockerignore limita el contexto de construcción
a los archivos necesarios.

Construcción:

```bash
docker build -t airflow-etl:1.0 .
```

Inspección:

```bash
docker image ls airflow-etl
docker history airflow-etl:1.0
```

Validación independiente sin montar carpetas locales:

```bash
docker run --rm --entrypoint python airflow-etl:1.0 -c "from pathlib import Path; print('DAG:', Path('/opt/airflow/dags/etl_productos.py').is_file()); print('CSV:', Path('/opt/airflow/data/productos.csv').is_file())"
```

Resultado:

```text
DAG: True
CSV: True
```

La imagen incorpora el código del DAG y los datos de entrada,
por lo que no necesita los bind mounts utilizados en Compose
para acceder a estos archivos.

La ejecución completa de la ETL sigue requiriendo PostgreSQL
y la configuración de conexión correspondiente.

[Evidencia de construcción](evidencias/16-docker-build.png)

## 11. Despliegue local en Kubernetes

Se utilizó Minikube para desplegar la imagen personalizada
en un clúster local de Kubernetes.

El manifiesto proporcionado define:

- Deployment: airflow-etl.
- Número de réplicas: 1.
- Imagen: airflow-etl:1.0.
- Política de descarga: Never.
- Puerto del contenedor: 8080.
- Readiness probe HTTP.

No fue necesario modificar el manifiesto original.

### Preparar Minikube

```bash
minikube start --driver=docker
kubectl config current-context
kubectl get nodes
```

### Cargar la imagen local

```bash
minikube image load airflow-etl:1.0
minikube image ls
```

### Crear y validar el Deployment

```bash
kubectl --context=minikube apply -f k8s/airflow-deployment.yaml

kubectl --context=minikube rollout status deployment/airflow-etl --timeout=300s

kubectl --context=minikube get deployments,replicasets,pods
```

Resultados obtenidos:

| Indicador | Resultado |
|---|---|
| Deployment disponible | 1/1 |
| ReplicaSet | 1 réplica |
| Pod | Running |
| Reinicios | 0 |
| Rollout | Correcto |

Kubernetes creó automáticamente el ReplicaSet y el Pod
necesarios para mantener el estado deseado del Deployment.

[Evidencia del Deployment](evidencias/21-kubernetes-deployment.png)

### Verificar el DAG

```bash
kubectl --context=minikube exec deployment/airflow-etl -- airflow dags list
```

Se comprobó que el DAG etl_productos estaba registrado.

### Acceder a Airflow

```bash
kubectl --context=minikube port-forward deployment/airflow-etl 8083:8080
```

Abrir en el navegador:

http://localhost:8083

Se verificó que la interfaz estaba disponible y que el DAG
mostraba las tres tareas: extraer, transformar y cargar.

El Deployment utiliza SQLite interno para los metadatos
de Airflow.

No se ejecutó el DAG en Kubernetes, ya que este ejercicio
no incluye PostgreSQL ni la configuración de conexión de la ETL.

[Evidencia de Airflow en Kubernetes](evidencias/22-airflow-kubernetes.png)

### Retirar el Deployment

Cerrar port-forward mediante Ctrl+C y ejecutar:

```bash
kubectl --context=minikube delete -f k8s/airflow-deployment.yaml

kubectl --context=minikube get deployments,replicasets,pods
```

Se verificó que los recursos asociados habían sido eliminados
y que la imagen seguía disponible en Minikube.

[Evidencia de limpieza](evidencias/23-kubernetes-limpieza.png)

## 12. Documentación y evidencias

- [Registro de comandos y resultados](COMANDOS.md)
- [Diagnóstico y resolución de fallos](FALLOS.md)
- [Evidencias del proyecto](evidencias/)

## 13. Conclusiones

Este proyecto me ha permitido comprender cómo utilizar
contenedores para desplegar y reproducir un proceso de datos,
así como las diferencias entre una imagen, un contenedor,
un volumen y un Deployment.

Uno de los principales aprendizajes ha sido comprender que
localhost tiene un significado diferente dentro de un
contenedor y que Docker Compose permite comunicar servicios
mediante sus nombres.

También he comprobado que la persistencia de los datos puede
gestionarse independientemente del ciclo de vida de los
contenedores.

La construcción de una imagen personalizada me ha permitido
entender cómo empaquetar el código y los datos de entrada
para distribuirlos sin depender de carpetas locales.

Finalmente, el despliegue en Minikube me ha permitido
comprender cómo Kubernetes mantiene un estado deseado
mediante Deployments, ReplicaSets y Pods.

Como posibles mejoras futuras:

- Implementar idempotencia mediante claves de negocio y UPSERT.
- Incorporar pruebas automatizadas de calidad de datos.
- Mejorar la gestión de errores y la observabilidad del pipeline.
- Utilizar una gestión de secretos adecuada para producción.
- Automatizar las validaciones mediante CI/CD.

Estas mejoras no se han implementado porque el objetivo
del ejercicio es comprender y validar los fundamentos
de contenedores y orquestación.