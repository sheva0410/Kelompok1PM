# EMQX cloud, dipakai docker compose dan Railway.
FROM emqx/emqx:6.3.3
USER root
COPY start.sh /usr/local/bin/smarttps-start.sh
RUN chmod 755 /usr/local/bin/smarttps-start.sh \
    && mkdir -p /opt/emqx/etc/smarttps/certs && chown -R emqx:emqx /opt/emqx/etc/smarttps
USER emqx
# Nama node tetap; data EMQX (akun MQTT, sesi) terikat ke nama node. docker compose menimpanya.
ENV EMQX_NODE__NAME=emqx@127.0.0.1 \
    # TLS dengan sertifikat sendiri (dibuat setup.sh)
    EMQX_LISTENERS__SSL__DEFAULT__SSL_OPTIONS__CERTFILE=/opt/emqx/etc/smarttps/certs/server.crt \
    EMQX_LISTENERS__SSL__DEFAULT__SSL_OPTIONS__KEYFILE=/opt/emqx/etc/smarttps/certs/server.key \
    EMQX_LISTENERS__SSL__DEFAULT__SSL_OPTIONS__CACERTFILE=/opt/emqx/etc/smarttps/certs/ca.crt \
    # wajib login; akun awal dimuat dari accounts.csv saat database akun masih kosong
    EMQX_AUTHENTICATION__1__MECHANISM=password_based \
    EMQX_AUTHENTICATION__1__BACKEND=built_in_database \
    EMQX_AUTHENTICATION__1__USER_ID_TYPE=username \
    EMQX_AUTHENTICATION__1__BOOTSTRAP_FILE=/opt/emqx/etc/smarttps/accounts.csv \
    EMQX_AUTHENTICATION__1__BOOTSTRAP_TYPE=plain \
    # sesi persisten Node-RED: pesan QoS 1 ditahan selama Node-RED mati, sampai 10.000 pesan
    # (sekitar 41 jam untuk 4 node) dan paling lama 2 hari
    EMQX_MQTT__MAX_MQUEUE_LEN=10000 \
    EMQX_MQTT__SESSION_EXPIRY_INTERVAL=2d \
    EMQX_DURABLE_SESSIONS__ENABLE=true \
    EMQX_DASHBOARD__DEFAULT_USERNAME=admin
ENTRYPOINT ["/usr/local/bin/smarttps-start.sh"]
CMD ["/opt/emqx/bin/emqx", "foreground"]
