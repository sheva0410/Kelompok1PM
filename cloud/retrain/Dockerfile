# Dibangun dari folder Kelompok1PM (lihat cloud/docker-compose.yml), karena memakai export_onnx.py milik edge.
FROM python:3.13-slim
WORKDIR /app
# MLflow mencoba membaca info Git; di container tidak ada git, jadi matikan peringatannya
ENV GIT_PYTHON_REFRESH=quiet
COPY cloud/retrain/requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY edge/model-ai/export_onnx.py cloud/retrain/train.py cloud/retrain/retrain.py ./
CMD ["python", "-u", "retrain.py"]
