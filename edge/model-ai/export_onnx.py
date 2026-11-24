"""Ubah model K-Means hasil pelatihan ke ONNX untuk model-ai di Pi.

Dipakai dua cara:
- dijalankan langsung: web/backend/monitor/ml_models -> edge/model-ai/kmeans.onnx (model yang terpasang)
- di-import oleh cloud/retrain/retrain.py untuk model hasil latih ulang (build_onnx, check_onnx)

Jalankan dari folder Kelompok1PM (butuh Docker):
  docker run --rm -v "$PWD:/repo" -w /repo python:3.13-slim sh -c "pip install -q \
    scikit-learn==1.9.1 joblib==1.5.2 skl2onnx==1.20.0 onnx==1.23.2 onnxruntime==1.32.0 \
    && python edge/model-ai/export_onnx.py"

Isi ONNX: StandardScaler + KMeans. Masukannya fitur sesuai urutan scaler: ln(Rs/R0) untuk kolom
lr_<SENSOR>, lalu suhu dan kelembapan apa adanya. Cara menyusun masukan dari pesan MQTT, peta
cluster ke level, dan versi model disimpan di metadata ONNX.
"""
import hashlib
import json
from pathlib import Path

import joblib
import numpy as np
import onnxruntime as ort
from skl2onnx import to_onnx
from skl2onnx.common.data_types import DoubleTensorType
from sklearn.pipeline import Pipeline

LEVELS = {'Normal': 0, 'Sedang': 1, 'Tinggi': 2}  # nilai kolom level
RAW = {'Temperature': 'suhu', 'Humidity': 'kelembapan'}  # nama kolom notebook ke kunci payload


def message_input(name):
    """Nama kolom notebook ke [cara, kunci payload]: lr_MQ135 -> ["log", "mq135"], Temperature -> ["raw", "suhu"]."""
    if name.startswith('lr_'):
        return ['log', name[3:].lower()]
    return ['raw', RAW[name]]


def model_version(kmeans_joblib_bytes):
    """Versi model: sama dengan monitor/ai.py di Django, supaya hasil Pi dan backend bisa dibandingkan."""
    return 'kmeans-' + hashlib.sha256(kmeans_joblib_bytes).hexdigest()[:8]


def build_onnx(scaler, km, label_map, version):
    inputs = [message_input(n) for n in scaler.feature_names_in_]
    pipeline = Pipeline([('scaler', scaler), ('kmeans', km)])
    # double, bukan float32, supaya titik di dekat batas cluster tidak berpindah cluster
    onx = to_onnx(pipeline, initial_types=[('features', DoubleTensorType([None, len(inputs)]))])
    meta = {'inputs': json.dumps(inputs), 'version': version,
            'cluster_to_level': json.dumps([LEVELS[label_map[c]] for c in range(km.n_clusters)])}
    for key, value in meta.items():
        onx.metadata_props.add(key=key, value=value)
    return onx


def check_onnx(onnx_bytes, scaler, km, n=200_000):
    """Jumlah titik yang cluster-nya beda antara ONNX dan scikit-learn (harus 0)."""
    rng = np.random.default_rng(0)
    x = scaler.mean_ + scaler.scale_ * rng.normal(0, 2, (n, len(scaler.mean_)))
    x = np.vstack([x, scaler.inverse_transform(km.cluster_centers_)])
    expected = km.predict(scaler.transform(x))
    got = ort.InferenceSession(onnx_bytes, providers=['CPUExecutionProvider']).run(None, {'features': x})[0]
    return int((got != expected).sum()), len(x)


if __name__ == '__main__':
    model_dir = Path(__file__).resolve().parents[2] / 'web/backend/monitor/ml_models'
    output = Path(__file__).resolve().parent / 'kmeans.onnx'
    scaler = joblib.load(model_dir / 'scaler.joblib')
    km = joblib.load(model_dir / 'kmeans_model.joblib')
    label_map = joblib.load(model_dir / 'label_map.joblib')
    version = model_version((model_dir / 'kmeans_model.joblib').read_bytes())
    onx = build_onnx(scaler, km, label_map, version)
    output.write_bytes(onx.SerializeToString())
    mismatch, total = check_onnx(output.read_bytes(), scaler, km)
    print(f'{output.name}: {output.stat().st_size} byte, versi {version}')
    print('metadata:', {p.key: p.value for p in onx.metadata_props})
    print(f'cek {total} titik: {total - mismatch} sama, {mismatch} beda')
    assert mismatch == 0
