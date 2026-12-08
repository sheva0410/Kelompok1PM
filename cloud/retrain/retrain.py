"""Latih ulang terjadwal (tahap 7): data mentah MinIO -> train() -> ONNX -> MLflow.

Jalan terus: python retrain.py        (latih ulang tiap RETRAIN_INTERVAL_HOURS sejak run terakhir di MLflow)
Sekali saja: python retrain.py --once

Hasilnya didaftarkan di MLflow sebagai versi baru model smarttps-kmeans dengan alias "candidate".
Model belum dipasang ke Pi; persetujuan dan pemasangan ada di tahap 8.
"""
import io
import json
import logging
import math
import os
import sys
import tempfile
import time
from datetime import datetime, timedelta, timezone
from pathlib import Path

import joblib
import mlflow
import pandas as pd
from minio import Minio
from mlflow import MlflowClient

from export_onnx import build_onnx, check_onnx, model_version
from train import FEATURE_NAMES, SENSORS, train

logging.basicConfig(level=logging.INFO, format='%(asctime)s %(levelname)s %(message)s')
log = logging.getLogger('retrain')

env = os.environ
BUCKET = env.get('RAW_BUCKET', 'smarttps-raw')
DAYS = int(env.get('RETRAIN_DAYS', '30'))                  # data mentah berapa hari terakhir
MIN_SAMPLES = int(env.get('RETRAIN_MIN_SAMPLES', '1000'))  # di bawah ini latih ulang dilewati
INTERVAL = timedelta(hours=float(env.get('RETRAIN_INTERVAL_HOURS', '168')))
EXPERIMENT = 'smarttps-retrain'
MODEL_NAME = 'smarttps-kmeans'


def load_messages(days):
    """Ambil pesan mentah dari MinIO untuk `days` hari terakhir. Nama objek: <node>/<tanggal UTC>/..."""
    client = Minio(env.get('MINIO_HOST', 'minio') + ':9000', access_key=env['MINIO_ROOT_USER'], secret_key=env['MINIO_ROOT_PASSWORD'], secure=False)
    since = (datetime.now(timezone.utc) - timedelta(days=days)).strftime('%Y-%m-%d')
    messages = []
    # ponytail: satu GET per pesan (~5.760/hari); baca per jam/JSONL bila latih ulang jadi terlalu lama
    for obj in client.list_objects(BUCKET, recursive=True):
        parts = obj.object_name.split('/')
        if len(parts) == 3 and parts[1] >= since:
            response = client.get_object(BUCKET, obj.object_name)
            try:
                messages.append(response.read())
            finally:
                response.close()
                response.release_conn()
    return messages


def is_number(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(v)


def to_frame(messages):
    """Pesan mentah ke tabel fitur. Pesan rusak, tanpa suhu/kelembapan, atau duplikat (node, seq) dibuang."""
    rows, seen, invalid = [], set(), 0
    for raw in messages:
        try:
            data = json.loads(raw)
            key = (data['node'], data['seq'])
            values = [data['rsr0'][s.lower()] for s in SENSORS]
            suhu, kelembapan = data.get('suhu'), data.get('kelembapan')
        except (ValueError, TypeError, KeyError):
            invalid += 1
            continue
        if not (all(is_number(v) and v > 0 for v in values) and is_number(suhu) and is_number(kelembapan)):
            invalid += 1
            continue
        if key in seen:
            continue
        seen.add(key)
        rows.append([math.log(v) for v in values] + [suhu, kelembapan])
    stats = {'n_messages': len(messages), 'n_invalid': invalid, 'n_duplicate': len(messages) - invalid - len(rows)}
    return pd.DataFrame(rows, columns=FEATURE_NAMES), stats


def run_once():
    messages = load_messages(DAYS)
    X, stats = to_frame(messages)
    log.info('Data %d hari: %s, dipakai %d baris', DAYS, stats, len(X))
    if len(X) < MIN_SAMPLES:
        log.warning('Latih ulang dilewati: %d baris, minimal %d', len(X), MIN_SAMPLES)
        return None

    scaler, km, label_map, metrics = train(X)
    assert list(scaler.feature_names_in_) == FEATURE_NAMES, scaler.feature_names_in_
    files = {}
    for name, obj in {'scaler.joblib': scaler, 'kmeans_model.joblib': km, 'label_map.joblib': label_map}.items():
        buf = io.BytesIO()
        joblib.dump(obj, buf)
        files[name] = buf.getvalue()
    version = model_version(files['kmeans_model.joblib'])
    onx = build_onnx(scaler, km, label_map, version)
    mismatch, total = check_onnx(onx.SerializeToString(), scaler, km)
    if mismatch:
        raise RuntimeError(f'ONNX beda dengan scikit-learn di {mismatch} dari {total} titik')

    mlflow.set_experiment(EXPERIMENT)
    with mlflow.start_run(run_name=version) as run:
        mlflow.log_params({'days': DAYS, 'features': ','.join(FEATURE_NAMES), 'version': version,
                           'label_map': json.dumps(label_map), **stats})
        mlflow.log_metrics(metrics)
        with tempfile.TemporaryDirectory() as tmp:
            # format sama dengan web/backend/monitor/ml_models, bisa langsung dipakai Django
            for name, content in files.items():
                Path(tmp, name).write_bytes(content)
            mlflow.log_artifacts(tmp, 'ml_models')
        info = mlflow.onnx.log_model(onx, name='model', registered_model_name=MODEL_NAME)

    client = MlflowClient()
    mv = info.registered_model_version
    client.set_model_version_tag(MODEL_NAME, mv, 'model_ver', version)
    client.set_registered_model_alias(MODEL_NAME, 'candidate', mv)
    log.info('Selesai: %s, run %s, %s versi %s (alias candidate), metrik %s',
             version, run.info.run_id, MODEL_NAME, mv, metrics)
    return mv


def last_run_time():
    exp = mlflow.get_experiment_by_name(EXPERIMENT)
    if exp is None:
        return None
    runs = mlflow.search_runs([exp.experiment_id], max_results=1, order_by=['start_time DESC'], output_format='list')
    return datetime.fromtimestamp(runs[0].info.start_time / 1000, timezone.utc) if runs else None


def main():
    if '--once' in sys.argv:
        run_once()
        return
    while True:
        try:
            last = last_run_time()
            due = last + INTERVAL if last else datetime.now(timezone.utc)
            wait = (due - datetime.now(timezone.utc)).total_seconds()
            if wait > 0:
                log.info('Latih ulang berikutnya %s', due.isoformat(timespec='minutes'))
                time.sleep(min(wait, 3600))  # cek ulang tiap jam, siapa tahu ada run manual
                continue
            if run_once() is None:
                time.sleep(INTERVAL.total_seconds() / 7)  # data kurang: coba lagi nanti, bukan terus-menerus
        except Exception:
            log.exception('Latih ulang gagal, dicoba lagi 10 menit lagi')
            time.sleep(600)


if __name__ == '__main__':
    main()
