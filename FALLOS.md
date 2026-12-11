# Fallos y diagnóstico

## Fallo 1 — Conexión incorrecta entre Airflow y PostgreSQL

### Síntoma

Durante la primera ejecución manual del DAG `etl_productos`, las tareas `extraer` y `transformar` finalizaron correctamente, mientras que la tarea `cargar` falló.

Ambos contenedores estaban operativos y PostgreSQL presentaba un estado `healthy`.

### Diagnóstico

Se revisaron las variables de entorno del contenedor Airflow mediante:

`docker compose exec airflow printenv ETL_DB_HOST`

El resultado fue `localhost`.

Se realizaron dos pruebas de conectividad TCP desde el contenedor Airflow:

- Conexión a `localhost:5432`: ConnectionRefusedError [Errno 111].
- Conexión a `postgres:5432`: conexión exitosa.

Estas pruebas permitieron descartar un problema general de disponibilidad de PostgreSQL e identificar un problema de direccionamiento.

### Causa raíz

La variable `ETL_DB_HOST` estaba configurada como `localhost`. Dentro de un contenedor, localhost hace referencia al propio contenedor y no a otros servicios.

Docker Compose proporciona resolución DNS interna mediante los nombres de los servicios. Por tanto, Airflow debe utilizar `postgres` como host de destino.

### Solución aplicada

Se sustituyó `localhost` por `postgres` en:

- `.env`
- `.env.example`
- El valor predeterminado de `ETL_DB_HOST` en `docker-compose.yml`.

Se recreó únicamente el contenedor Airflow mediante:

`docker compose up -d --force-recreate --no-deps airflow`

No fue necesario modificar el código Python, reconstruir la imagen ni eliminar el volumen de PostgreSQL.

### Verificación

- Validación de Docker Compose: código de salida 0.
- Variable ETL_DB_HOST: postgres.
- Conexión autenticada mediante psycopg2: exitosa.
- Ejecución del pipeline: tres registros insertados.
- Normalización de nombres: correcta.
- Aplicación del 21 % de IVA: correcta.
- Registros esperados: 3.
- Registros obtenidos: 3.

### Conclusión

El fallo se encontraba en la configuración de red de la aplicación y no en la infraestructura ni en la lógica de transformación del DAG.

La corrección permite ejecutar la ETL correctamente y garantiza que la configuración de ejemplo utilice el nombre del servicio PostgreSQL.
