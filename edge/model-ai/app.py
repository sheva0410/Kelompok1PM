"""model-ai di Pi: tingkat bau K-Means (ONNX) untuk setiap pesan sensor, dan pemasang model baru (tahap 8).

Berlangganan smarttps/+/data di Mosquitto lokal, lalu mengirim
smarttps/<node>/level berisi {"node", "seq", "level", "model_ver"}.
Masukan model (urutan dan cara) dibaca dari metadata ONNX: ["log", "mq135"] berarti ln(rsr0.mq135),
["raw", "suhu"] berarti nilai suhu apa adanya. Pesan tanpa suhu/kelembapan (DHT22 gagal baca)
tidak diberi level.
Pesan level ikut bridge ke cloud dan disimpan Node-RED ke kolom level.
Pemeriksaan pesan lengkap tetap dilakukan di cloud; di sini cukup yang dibutuhkan model.

Model baru datang dari model-manager di cloud lewat smarttps/cmd/model (pesan retained):
{"version", "mlflow_version", "sha256", "signature", "onnx" (base64)}. Model hanya dipasang bila
sha256 cocok, tanda tangan HMAC-SHA256 dengan MODEL_SIGNING_KEY cocok, dan model bisa dimuat serta
menjalankan satu prediksi. Bila salah satu gagal, model lama tetap dipakai. Hasilnya dikirim ke
smarttps/ack/model. Model terpasang disimpan di MODEL_DIR (volume), jadi tetap dipakai setelah restart.
"""
import base64
import hashlib
import hmac
import json
import logging
import math
import os
from pathlib import Path
from types import SimpleNamespace

import numpy as np
import onnxruntime as ort
import paho.mqtt.client as mqtt

logging.basicConfig(level=logging.INFO, format='%(asctime)s %(levelname)s %(message)s')
log = logging.getLogger('model-ai')

CMD_TOPIC = 'smarttps/cmd/model'
ACK_TOPIC = 'smarttps/ack/model'
MODEL_DIR = Path(os.environ.get('MODEL_DIR', '/models'))
SIGNING_KEY = os.environ.get('MODEL_SIGNING_KEY', '').encode()
EDGE_ID = os.environ.get('EDGE_ID', 'pi-tps-1')


def load_model(source):
    """Muat ONNX dari path atau bytes, lalu cek satu prediksi. Gagal = exception."""
    session = ort.InferenceSession(source, providers=['CPUExecutionProvider'])
    meta = session.get_modelmeta().custom_metadata_map
    model = SimpleNamespace(session=session, inputs=json.loads(meta['inputs']),
                            cluster_to_level=json.loads(meta['cluster_to_level']),
                            version=meta['version'], input=session.get_inputs()[0].name)
    cluster = int(session.run(None, {model.input: np.zeros((1, len(model.inputs)))})[0][0])
    if not 0 <= cluster < len(model.cluster_to_level):
        raise ValueError(f'cluster {cluster} tidak ada di peta level')
    return model


def load_initial():
    stored = MODEL_DIR / 'model.onnx'
    if stored.exists():
        try:
            return load_model(str(stored))
        except Exception as e:
            log.error('Model tersimpan %s rusak (%r), kembali ke model bawaan', stored, e)
    return load_model(os.environ.get('MODEL_PATH', 'kmeans.onnx'))


model = load_initial()


def predict(topic, payload):
    """Kembalikan (topik level, payload level), atau None bila pesan tidak bisa dipakai."""
    parts = topic.split('/')
    try:
        data = json.loads(payload)
        node, seq = data['node'], data['seq']
        values = [data['rsr0'][key] if kind == 'log' else data.get(key) for kind, key in model.inputs]
    except (ValueError, TypeError, KeyError) as e:
        log.warning('Dilewati %s: %r', topic, e)
        return None
    if node != parts[1] or isinstance(seq, bool) or not isinstance(seq, int):
        log.warning('Dilewati %s: node atau seq tidak valid', topic)
        return None
    if any(v is None for v in values):
        log.info('Tanpa level %s seq=%s: suhu/kelembapan kosong', node, seq)
        return None
    if not all(isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(v) for v in values) or any(
            v <= 0 for v, (kind, _) in zip(values, model.inputs) if kind == 'log'):
        log.warning('Dilewati %s: nilai sensor tidak valid', topic)
        return None
    x = [math.log(v) if kind == 'log' else v for v, (kind, _) in zip(values, model.inputs)]
    cluster = int(model.session.run(None, {model.input: np.array([x], dtype=np.float64)})[0][0])
    level = model.cluster_to_level[cluster]
    return f'smarttps/{node}/level', json.dumps({'node': node, 'seq': seq, 'level': level, 'model_ver': model.version})


def signature(version, mlflow_version, sha256):
    """Tanda tangan perintah model; sama dengan cloud/model-manager/manager.py."""
    text = f'{version}|{mlflow_version}|{sha256}'.encode()
    return hmac.new(SIGNING_KEY, text, hashlib.sha256).hexdigest()


def install(payload):
    """Pasang model dari perintah smarttps/cmd/model. Kembalikan isi ack, atau None bila sudah pernah dicoba."""
    global model
    last_file = MODEL_DIR / 'last_sha256'
    try:
        cmd = json.loads(payload)
        version, mlflow_version, sha = cmd['version'], cmd['mlflow_version'], cmd['sha256']
        signed, onnx = cmd['signature'], base64.b64decode(cmd['onnx'], validate=True)
    except (ValueError, TypeError, KeyError) as e:
        log.warning('Perintah model tidak valid: %r', e)
        return {'edge': EDGE_ID, 'version': None, 'mlflow_version': None, 'ok': False,
                'error': 'format perintah tidak valid', 'active': model.version}
    # pesan retained dikirim ulang setiap kali tersambung; versi yang sudah dicoba tidak diulang
    if last_file.exists() and last_file.read_text().strip() == sha:
        return None
    ack = {'edge': EDGE_ID, 'version': version, 'mlflow_version': mlflow_version, 'ok': False, 'error': None}
    if hashlib.sha256(onnx).hexdigest() != sha:
        ack['error'] = 'sha256 tidak cocok'
    elif not SIGNING_KEY or not hmac.compare_digest(signature(version, mlflow_version, sha), str(signed)):
        ack['error'] = 'tanda tangan tidak cocok' if SIGNING_KEY else 'MODEL_SIGNING_KEY belum diisi di Pi'
    else:
        try:
            new = load_model(onnx)
            MODEL_DIR.mkdir(parents=True, exist_ok=True)
            tmp = MODEL_DIR / 'model.onnx.tmp'
            tmp.write_bytes(onnx)
            os.replace(tmp, MODEL_DIR / 'model.onnx')   # atomik: tidak ada file setengah jadi
            model, ack['ok'] = new, True
        except Exception as e:
            ack['error'] = f'model tidak bisa dimuat: {e}'[:300]
    MODEL_DIR.mkdir(parents=True, exist_ok=True)
    last_file.write_text(sha)
    ack['active'] = model.version
    log.log(logging.INFO if ack['ok'] else logging.WARNING, 'Pemasangan model %s: %s', version, ack)
    return ack


def on_connect(client, userdata, flags, reason_code, properties):
    if reason_code.is_failure:
        log.error('Gagal terhubung ke broker: %s', reason_code)
        return
    client.subscribe([('smarttps/+/data', 1), (CMD_TOPIC, 1)])
    log.info('Terhubung, berlangganan smarttps/+/data dan %s', CMD_TOPIC)


def on_message(client, userdata, msg):
    if msg.topic == CMD_TOPIC:
        ack = install(msg.payload)
        if ack:
            client.publish(ACK_TOPIC, json.dumps(ack), qos=1)
        return
    result = predict(msg.topic, msg.payload)
    if result:
        client.publish(*result, qos=1)
        log.info('%s %s', *result)


def main():
    log.info('Model %s, masukan %s', model.version, model.inputs)
    if not SIGNING_KEY:
        log.warning('MODEL_SIGNING_KEY kosong: model baru dari cloud akan ditolak')
    # client id tetap dan clean_session False: Mosquitto menahan pesan selama model-ai mati
    client = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2, client_id='smarttps-model-ai', clean_session=False)
    client.on_connect = on_connect
    client.on_message = on_message
    client.reconnect_delay_set(min_delay=1, max_delay=30)
    client.connect_async(os.environ.get('MQTT_HOST', 'mosquitto'), int(os.environ.get('MQTT_PORT', '1883')))
    client.loop_forever(retry_first_connection=True)


if __name__ == '__main__':
    main()
