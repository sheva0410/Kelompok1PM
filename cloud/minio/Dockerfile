# MinIO cloud, dipakai docker compose dan Railway.
# MinIO berhenti merilis image Docker resmi sejak Oktober 2025. Image Chainguard dibangun
# dari kode sumber MinIO; hanya tag latest yang gratis, jadi dipatok dengan digest.
FROM cgr.dev/chainguard/minio@sha256:e9cf6b99c226e9539ed0f14b6f00e37b07da153c7ba1f4f8709c807574b471ec
# RELEASE.2026-11-16T00-11-40Z
ENV MINIO_ROOT_USER=smarttps
CMD ["server", "/data", "--console-address", ":9001"]
