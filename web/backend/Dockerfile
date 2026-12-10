# Backend web SMART-TPS (Django + gunicorn). Dibangun oleh cloud/docker-compose.yml.
FROM python:3.13-slim
ENV PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1 DEBUG=0
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY . .
# Foto laporan warga disimpan di /app/media (volume)
RUN useradd --uid 1000 --create-home app && mkdir -p media && chown app:app media
USER app
EXPOSE 8000
# migrate dan bootstrap aman diulang; bootstrap membuat N1-N4, akun admin pertama, dan izin baca Grafana
CMD ["sh", "-c", "python manage.py migrate --noinput && python manage.py bootstrap && exec gunicorn smart_tps.wsgi:application --bind 0.0.0.0:8000 --workers 2 --access-logfile -"]
