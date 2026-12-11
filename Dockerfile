FROM apache/airflow:3.3.1-python3.14

# Incorporar el DAG de la ETL
COPY --chown=airflow:root dags/etl_productos.py /opt/airflow/dags/etl_productos.py

# Incorporar los datos de origen
COPY --chown=airflow:root data/productos.csv /opt/airflow/data/productos.csv
