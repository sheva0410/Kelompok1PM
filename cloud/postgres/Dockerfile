# PostgreSQL cloud dengan skema awal, dipakai docker compose dan Railway.
FROM postgres:18.7-alpine
ENV POSTGRES_DB=smarttps \
    POSTGRES_USER=smarttps
COPY init.sql /docker-entrypoint-initdb.d/01-init.sql
COPY 02-grafana-user.sh /docker-entrypoint-initdb.d/
