# Node-RED cloud dengan pustaka PostgreSQL dan MinIO untuk node function.
FROM nodered/node-red:5.0.10
RUN npm install --no-fund --no-update-notifier pg@8.23.1 minio@8.0.7
# settings.js ada di /data (userDir) dan perlu menemukan pustaka di atas
ENV NODE_PATH=/usr/src/node-red/node_modules
# Alamat layanan lain; di Railway diganti <service>.railway.internal. EMQX_HOST dipakai flows.json.
ENV POSTGRES_HOST=postgres MINIO_HOST=minio EMQX_HOST=emqx
# Flow dan pengaturan ikut di image untuk Railway (tanpa volume). docker compose cloud dan edge
# memasang folder sendiri di /data, jadi salinan ini tertutup di sana.
COPY --chown=node-red:node-red settings.js flows.json flows_cred.json reading.js /data/
