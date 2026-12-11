FROM python:3.13-slim
WORKDIR /app
# MLflow mencoba membaca info Git; di container tidak ada git, jadi matikan peringatannya
ENV GIT_PYTHON_REFRESH=quiet
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY manager.py .
CMD ["python", "-u", "manager.py"]
