"""model-manager (tahap 8): persetujuan model baru lewat Telegram, lalu pengiriman ke Pi lewat MQTT.

1. retrain mendaftarkan versi baru smarttps-kmeans di MLflow dengan alias "candidate".
2. model-manager mengirim pesan ke TELEGRAM_CHAT_ID berisi metrik dan tombol Setujui/Tolak.
3. Setujui: ONNX diunduh dari MLflow lalu dikirim ke smarttps/cmd/model (QoS 1, retained) bersama
   versi, sha256, dan tanda tangan HMAC-SHA256 (MODEL_SIGNING_KEY). Alias "production" dipindah ke versi itu.
4. model-ai di Pi memeriksa dan memasang model, lalu mengirim hasilnya ke smarttps/ack/model;
   hasil itu diteruskan ke Telegram.
Status disimpan sebagai tag versi model di MLflow (approval, pi_status), jadi aman bila container restart.
Hanya pesan dan tombol dari TELEGRAM_CHAT_ID yang dilayani. Perintah: /status.
Bot yang sama boleh dipakai alert Grafana, tetapi tidak boleh punya webhook atau pembaca getUpdates lain.
"""
import base64
import hashlib
import hmac
import json
import logging
import os
import tempfile
import time
import urllib.error
import urllib.request
from pathlib import Path

import paho.mqtt.client as mqtt
from mlflow import MlflowClient
from mlflow.artifacts import download_artifacts
from mlflow.exceptions import MlflowException

logging.basicConfig(level=logging.INFO, format='%(asctime)s %(levelname)s %(message)s')
log = logging.getLogger('model-manager')

env = os.environ
MODEL_NAME = 'smarttps-kmeans'
CMD_TOPIC = 'smarttps/cmd/model'
ACK_TOPIC = 'smarttps/ack/model'
TOKEN = env.get('TELEGRAM_BOT_TOKEN', '')
CHAT_ID = env.get('TELEGRAM_CHAT_ID', '')
API = f"{env.get('TELEGRAM_API', 'https://api.telegram.org')}/bot{TOKEN}"
SIGNING_KEY = env.get('MODEL_SIGNING_KEY', '').encode()
CHECK_EVERY = int(env.get('CHECK_INTERVAL_SECONDS', '300'))

registry = MlflowClient()   # alamat dari MLFLOW_TRACKING_URI


def telegram(method, **params):
    req = urllib.request.Request(f'{API}/{method}', json.dumps(params).encode(),
                                 {'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(req, timeout=params.get('timeout', 0) + 20) as r:
            return json.load(r)['result']
    except urllib.error.HTTPError as e:
        raise RuntimeError(f'Telegram {method}: {e.code} {e.read().decode(errors="replace")[:300]}') from None


def say(text):
    telegram('sendMessage', chat_id=CHAT_ID, text=text)


def signature(version, mlflow_version, sha256):
    """Tanda tangan perintah model; sama dengan edge/model-ai/app.py."""
    text = f'{version}|{mlflow_version}|{sha256}'.encode()
    return hmac.new(SIGNING_KEY, text, hashlib.sha256).hexdigest()


def by_alias(alias):
    try:
        return registry.get_model_version_by_alias(MODEL_NAME, alias)
    except MlflowException:   # model atau alias belum ada
        return None


def num(value, digits=3):
    return f'{value:.{digits}f}'.replace('.', ',') if isinstance(value, float) else '-'


def check_candidate():
    """Kirim permintaan persetujuan untuk candidate yang belum pernah ditanyakan."""
    mv = by_alias('candidate')
    if mv is None or mv.tags.get('approval'):
        return
    m = registry.get_run(mv.run_id).data.metrics
    text = (f'Model baru siap dipasang ke Pi\n'
            f'{MODEL_NAME} versi {mv.version} ({mv.tags.get("model_ver", "-")})\n'
            f'Data latih: {int(m.get("n_samples", 0))} baris\n'
            f'Silhouette {num(m.get("silhouette"))}, Davies-Bouldin {num(m.get("davies_bouldin"))}\n'
            f'Hasil: Normal {int(m.get("n_normal", 0))}, Sedang {int(m.get("n_sedang", 0))}, '
            f'Tinggi {int(m.get("n_tinggi", 0))}')
    telegram('sendMessage', chat_id=CHAT_ID, text=text, reply_markup={'inline_keyboard': [[
        {'text': 'Setujui', 'callback_data': f'approve:{mv.version}'},
        {'text': 'Tolak', 'callback_data': f'reject:{mv.version}'}]]})
    registry.set_model_version_tag(MODEL_NAME, mv.version, 'approval', 'pending')
    log.info('Minta persetujuan versi %s', mv.version)


def deploy(mv):
    """Kirim ONNX versi `mv` ke Pi (retained), lalu jadikan production."""
    with tempfile.TemporaryDirectory() as tmp:
        path = download_artifacts(artifact_uri=f'models:/{MODEL_NAME}/{mv.version}', dst_path=tmp)
        onnx = next(Path(path).rglob('*.onnx')).read_bytes()
    version, sha = mv.tags.get('model_ver', ''), hashlib.sha256(onnx).hexdigest()
    payload = {'version': version, 'mlflow_version': mv.version, 'sha256': sha,
               'signature': signature(version, mv.version, sha), 'onnx': base64.b64encode(onnx).decode()}
    info = mqttc.publish(CMD_TOPIC, json.dumps(payload), qos=1, retain=True)
    info.wait_for_publish(timeout=30)
    if not info.is_published():
        raise RuntimeError('pesan model tidak sampai ke EMQX')
    registry.set_registered_model_alias(MODEL_NAME, 'production', mv.version)
    registry.set_model_version_tag(MODEL_NAME, mv.version, 'approval', 'approved')
    log.info('Versi %s (%s, sha256 %s) dikirim ke Pi', mv.version, version, sha[:12])


def on_callback(q):
    msg = q.get('message') or {}
    if str(msg.get('chat', {}).get('id')) != CHAT_ID:
        telegram('answerCallbackQuery', callback_query_id=q['id'], text='Tidak diizinkan')
        return
    action, _, number = q.get('data', '').partition(':')
    candidate = by_alias('candidate')
    try:
        mv = registry.get_model_version(MODEL_NAME, number)
        if mv.tags.get('approval') != 'pending':
            reply = f'Versi {number} sudah diproses ({mv.tags.get("approval", "-")}).'
        elif candidate is None or candidate.version != mv.version:
            reply = f'Versi {number} bukan candidate terbaru, tidak dipasang.'
        elif action == 'approve':
            deploy(mv)
            reply = f'Disetujui. Versi {number} dikirim ke Pi, menunggu konfirmasi.'
        elif action == 'reject':
            registry.set_model_version_tag(MODEL_NAME, number, 'approval', 'rejected')
            reply = f'Ditolak. Versi {number} tidak dipasang.'
        else:
            return
    except Exception as e:
        log.exception('Gagal memproses %s', q.get('data'))
        reply = f'Gagal memproses versi {number}: {e}'[:300]
    telegram('answerCallbackQuery', callback_query_id=q['id'])
    telegram('editMessageText', chat_id=msg['chat']['id'], message_id=msg['message_id'],
             text=f"{msg.get('text', '')}\n\n{reply}")


def status_text():
    lines = []
    for alias in ('production', 'candidate'):
        mv = by_alias(alias)
        lines.append(f'{alias}: belum ada' if mv is None else
                     f'{alias}: versi {mv.version} ({mv.tags.get("model_ver", "-")}), '
                     f'persetujuan {mv.tags.get("approval", "-")}, Pi {mv.tags.get("pi_status", "-")}')
    return '\n'.join(lines)


def on_update(update):
    if 'callback_query' in update:
        on_callback(update['callback_query'])
        return
    msg = update.get('message') or {}
    if str(msg.get('chat', {}).get('id')) != CHAT_ID:
        return
    if msg.get('text', '').split('@')[0] in ('/status', '/start'):
        say(status_text())


def on_connect(client, userdata, flags, reason_code, properties):
    if reason_code.is_failure:
        log.error('Gagal terhubung ke EMQX: %s', reason_code)
        return
    client.subscribe(ACK_TOPIC, qos=1)
    log.info('Terhubung ke EMQX, berlangganan %s', ACK_TOPIC)


def on_ack(client, userdata, msg):
    try:
        ack = json.loads(msg.payload)
        number, ok = str(ack['mlflow_version']), ack.get('ok') is True
    except (ValueError, TypeError, KeyError):
        log.warning('Ack tidak valid: %r', msg.payload[:200])
        return
    try:
        registry.set_model_version_tag(MODEL_NAME, number, 'pi_status', 'ok' if ok else 'gagal')
    except Exception as e:   # versi tidak dikenal MLflow (misalnya perintah palsu): tetap dilaporkan
        log.warning('Tag pi_status versi %s gagal: %r', number, e)
    try:
        say(f"Pi {ack.get('edge', '-')}: versi {number} ({ack.get('version')}) terpasang." if ok else
            f"Pi {ack.get('edge', '-')}: versi {number} GAGAL dipasang ({ack.get('error')}). "
            f"Model yang dipakai tetap {ack.get('active')}.")
    except Exception:
        log.exception('Laporan ack ke Telegram gagal')


mqttc = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2, client_id='smarttps-model-manager', clean_session=False)
mqttc.username_pw_set('model-manager', env.get('MQTT_PASSWORD'))
mqttc.on_connect = on_connect
mqttc.on_message = on_ack


def main():
    if not TOKEN or not CHAT_ID or not SIGNING_KEY:
        log.warning('TELEGRAM_BOT_TOKEN, TELEGRAM_CHAT_ID, atau MODEL_SIGNING_KEY kosong: model-manager tidak aktif')
        while True:
            time.sleep(3600)
    mqttc.reconnect_delay_set(min_delay=1, max_delay=30)
    mqttc.connect_async(env.get('MQTT_HOST', 'emqx'), int(env.get('MQTT_PORT', '1883')))
    mqttc.loop_start()
    offset, next_check = None, 0.0
    while True:
        try:
            if time.monotonic() >= next_check:
                next_check = time.monotonic() + CHECK_EVERY
                check_candidate()
            for update in telegram('getUpdates', offset=offset, timeout=50,
                                   allowed_updates=['message', 'callback_query']):
                offset = update['update_id'] + 1
                on_update(update)
        except Exception:
            log.exception('Putaran gagal, dicoba lagi 10 detik lagi')
            time.sleep(10)


if __name__ == '__main__':
    main()
