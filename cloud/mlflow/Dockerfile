# MLflow cloud, dipakai docker compose dan Railway.
# Metadata di SQLite, file model di volume yang sama; diakses klien lewat server (proxy artefak).
# Hemat RAM: job runner (huey) untuk fitur GenAI tidak dipakai, dan 1 worker cukup. Bawaannya ada
# 10 proses job runner dan 4 worker, sekitar 230 MiB masing-masing (total sekitar 2,4 GiB).
FROM ghcr.io/mlflow/mlflow:v3.18.0
# MLFLOW_ALLOWED_HOSTS: alamat yang boleh dipakai klien; di Railway mlflow.railway.internal:5000
ENV MLFLOW_SERVER_ENABLE_JOB_EXECUTION=false \
    MLFLOW_ALLOWED_HOSTS=mlflow:5000,localhost:15000,127.0.0.1:15000
CMD exec mlflow server --host 0.0.0.0 --port 5000 --workers 1 \
    --backend-store-uri sqlite:////mlflow/mlflow.db \
    --artifacts-destination /mlflow/artifacts \
    --allowed-hosts "$MLFLOW_ALLOWED_HOSTS"
