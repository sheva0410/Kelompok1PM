# Grafana cloud dengan datasource, dashboard, dan alert bawaan, dipakai docker compose dan Railway.
# Dashboard di /etc/grafana, bukan /var/lib/grafana, karena folder itu tertutup volume data.
FROM grafana/grafana:13.3.1
ENV GF_SECURITY_ADMIN_USER=admin \
    GF_ANALYTICS_REPORTING_ENABLED=false \
    POSTGRES_HOST=postgres \
    # dari @BotFather dan chat tujuan; tanpa ini alert tetap dievaluasi tetapi gagal terkirim
    TELEGRAM_BOT_TOKEN=belum-diisi \
    TELEGRAM_CHAT_ID=0
COPY provisioning /etc/grafana/provisioning
COPY dashboards /etc/grafana/dashboards
