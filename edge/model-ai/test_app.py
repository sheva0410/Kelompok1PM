"""Uji pemasang model (tahap 8). Jalankan: docker compose run --rm model-ai python test_app.py"""
import base64
import hashlib
import json
import os
import tempfile
from pathlib import Path

os.environ['MODEL_DIR'] = tempfile.mkdtemp()
os.environ['MODEL_SIGNING_KEY'] = 'kunci-uji'
import app  # noqa: E402  (konfigurasi di atas harus ada sebelum app dimuat)

onnx = Path('kmeans.onnx').read_bytes()


def command(data, version='kmeans-uji', mlflow_version='7', sha=None, signed=None):
    sha = sha or hashlib.sha256(data).hexdigest()
    signed = signed or app.signature(version, mlflow_version, sha)
    return json.dumps({'version': version, 'mlflow_version': mlflow_version, 'sha256': sha,
                       'signature': signed, 'onnx': base64.b64encode(data).decode()})


original = app.model.version
sample = json.dumps({'node': 'N1', 'seq': 1, 'suhu': 30.0, 'kelembapan': 70.0,
                     'rsr0': {k: 1.0 for kind, k in app.model.inputs if kind == 'log'}})

ack = app.install(command(onnx, signed='0' * 64))
assert ack['ok'] is False and ack['error'] == 'tanda tangan tidak cocok', ack

ack = app.install(command(onnx, sha='a' * 64, version='lain'))
assert ack['ok'] is False and ack['error'] == 'sha256 tidak cocok', ack

broken = b'bukan model onnx'
ack = app.install(command(broken))
assert ack['ok'] is False and ack['error'].startswith('model tidak bisa dimuat'), ack
assert app.model.version == original and not (app.MODEL_DIR / 'model.onnx').exists()
assert app.predict('smarttps/N1/data', sample), 'model lama harus tetap jalan'

ack = app.install(command(onnx))
assert ack['ok'] is True and ack['active'] == original, ack
assert (app.MODEL_DIR / 'model.onnx').read_bytes() == onnx
assert app.install(command(onnx)) is None, 'pesan retained yang sama tidak boleh dipasang ulang'

assert app.load_initial().version == original   # setelah restart, model dari volume dipakai
print('OK: semua uji pemasang model lulus')
