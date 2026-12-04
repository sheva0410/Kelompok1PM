"""serial-bridge di Pi: ESP32 yang tersambung lewat kabel USB -> MQTT lokal.

ESP32 mencetak pesan sensor ke Serial sebagai satu baris berawalan "DATA ", misalnya
  DATA {"node":"N1","seq":12,"ts":null,"rsr0":{...},"suhu":30.1,"kelembapan":70.2}
Baris lain (teks debug) diabaikan. Isi JSON diteruskan apa adanya ke smarttps/<node>/data,
jadi model-ai dan Node-RED memproses pesan USB sama seperti pesan Wi-Fi.
Pemeriksaan pesan lengkap tetap di Node-RED; di sini cukup memastikan JSON dan nama node.

Port dipindai tiap SCAN_SECONDS, jadi ESP32 boleh dicolok atau dicabut kapan saja.
"""
import glob
import json
import logging
import os
import re
import threading
import time

import paho.mqtt.client as mqtt
import serial

logging.basicConfig(level=logging.INFO, format='%(asctime)s %(levelname)s %(message)s')
log = logging.getLogger('serial-bridge')

PATTERNS = os.environ.get('SERIAL_PORTS', '/dev/ttyUSB*,/dev/ttyACM*').split(',')
BAUD = int(os.environ.get('SERIAL_BAUD', '115200'))
SCAN_SECONDS = 5
PREFIX = 'DATA '
NODE_ID = re.compile(r'^N\d{1,3}$')  # dipakai di topik, jadi tidak boleh berisi / + #


def to_message(line):
    """Satu baris serial ke (topik, payload), atau None bila bukan pesan data yang valid."""
    if not line.startswith(PREFIX):
        return None
    payload = line[len(PREFIX):].strip()
    try:
        data = json.loads(payload)
    except ValueError:
        log.warning('Dilewati, JSON rusak: %s', payload[:200])
        return None
    node = data.get('node') if isinstance(data, dict) else None
    if not isinstance(node, str) or not NODE_ID.match(node):
        log.warning('Dilewati, node tidak valid: %s', payload[:200])
        return None
    return f'smarttps/{node}/data', payload


def read_port(path, client, active):
    try:
        # DTR/RTS dimatikan supaya membuka port tidak me-reset ESP32
        port = serial.Serial()
        port.port, port.baudrate, port.timeout = path, BAUD, 1
        port.dtr = port.rts = False
        port.open()
        log.info('Membaca %s', path)
        buffer = b''
        while True:
            buffer += port.read(port.in_waiting or 1)
            while b'\n' in buffer:
                raw, buffer = buffer.split(b'\n', 1)
                message = to_message(raw.decode('utf-8', 'replace').strip())
                if message:
                    client.publish(*message, qos=1)
                    log.info('%s -> %s', path, message[0])
    except (serial.SerialException, OSError) as e:
        log.warning('%s terputus: %s', path, e)
    finally:
        active.discard(path)


def main():
    client = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2, client_id='smarttps-serial-bridge')
    client.reconnect_delay_set(min_delay=1, max_delay=30)
    client.connect_async(os.environ.get('MQTT_HOST', 'mosquitto'), int(os.environ.get('MQTT_PORT', '1883')))
    client.loop_start()  # paho mengirim ulang otomatis bila Mosquitto sempat terputus
    log.info('Memantau port %s, %d baud', PATTERNS, BAUD)
    active = set()
    while True:
        for path in sorted(p for pattern in PATTERNS for p in glob.glob(pattern.strip())):
            if path not in active:
                active.add(path)
                threading.Thread(target=read_port, args=(path, client, active), daemon=True).start()
        time.sleep(SCAN_SECONDS)


if __name__ == '__main__':
    main()
