"""Tes API untuk dashboard web (monitor/api.py)."""
import base64
import io
import os
import tempfile
from datetime import timedelta

from django.core.management import call_command
from django.test import TestCase, override_settings
from django.utils import timezone
from PIL import Image
from rest_framework.test import APIClient

from .models import SENSORS, Node, Reading, Report, User


def png_data_url(size=(4, 4)):
    buf = io.BytesIO()
    Image.new('RGB', size, 'red').save(buf, 'PNG')
    return 'data:image/png;base64,' + base64.b64encode(buf.getvalue()).decode()


# foto uji tidak masuk ke web/backend/media
@override_settings(MEDIA_ROOT=os.path.join(tempfile.gettempdir(), 'smarttps-test-media'))
class WebApiTest(TestCase):
    def setUp(self):
        self.n1 = Node.objects.create(node_id='N1', nama='Gerbang', pos_x=4, pos_y=3)
        self.n2 = Node.objects.create(node_id='N2', nama='Belakang')
        self.admin = User.objects.create_user('admin', 'admin@x.id', 'rahasia-admin-1', role=User.Role.ADMIN)
        self.manager = User.objects.create_user('pengelola', 'p@x.id', 'rahasia-pengelola-1', role=User.Role.PENGELOLA)
        self.warga = User.objects.create_user('warga', 'w@x.id', 'rahasia-warga-1', role=User.Role.WARGA)

    def as_user(self, user):
        c = APIClient()
        c.force_authenticate(user)
        return c

    def add_reading(self, node, seq, minutes_ago, level):
        vals = {s: 0.5 for s in SENSORS}
        return Reading.objects.create(node=node, seq=seq, waktu=timezone.now() - timedelta(minutes=minutes_ago),
                                      suhu=30.0, kelembapan=70.0, level=level, **vals)

    def test_login_register_profile_and_errors(self):
        c = APIClient()
        r = c.post('/api/auth/login', {'username': 'warga', 'password': 'salah'}, format='json')
        self.assertEqual(r.status_code, 400)
        self.assertEqual(r.json()['detail'], 'Username atau password salah.')
        r = c.post('/api/auth/login', {'username': 'warga', 'password': 'rahasia-warga-1'}, format='json')
        self.assertEqual(r.json()['role'], 'Warga')
        c.credentials(HTTP_AUTHORIZATION='Token ' + r.json()['token'])
        self.assertEqual(c.get('/api/auth/profile').json()['email'], 'w@x.id')
        # pendaftaran: akun Warga baru, dan kesalahan per isian
        c2 = APIClient()
        bad = c2.post('/api/auth/register', {'username': 'a', 'email': 'w@x.id', 'password': '123'}, format='json')
        self.assertEqual(sorted(bad.json()['fields']), ['email', 'password', 'username'])
        ok = c2.post('/api/auth/register', {'username': 'warga9', 'email': 'w9@x.id', 'password': 'rahasia-warga-9'}, format='json')
        self.assertEqual((ok.status_code, ok.json()['role']), (201, 'Warga'))
        self.assertEqual(APIClient().get('/api/status').status_code, 401)  # tanpa token

    def test_status_uses_highest_active_level_and_offline(self):
        self.add_reading(self.n1, 1, 1, 2)
        self.add_reading(self.n2, 1, 30, 0)  # terakhir mengirim 30 menit lalu = tidak aktif
        st = self.as_user(self.warga).get('/api/status').json()
        self.assertEqual((st['level'], st['counts'], st['offline'], st['worst']), (2, [0, 0, 1], 1, ['N1']))
        by_id = {n['id']: n for n in st['nodes']}
        self.assertTrue(by_id['N1']['active'])
        self.assertFalse(by_id['N2']['active'])
        self.assertEqual(by_id['N2']['level'], 0)

    def test_status_without_data_and_trend(self):
        st = self.as_user(self.warga).get('/api/status').json()
        self.assertIsNone(st['level'])
        self.assertTrue(all(n['noData'] for n in st['nodes']))
        for i, lv in enumerate([0, 0, 0, 0, 1, 1, 2, 2, 2, 2]):
            self.add_reading(self.n1, i + 1, 10 - i, lv)
        nodes = self.as_user(self.warga).get('/api/status').json()['nodes']
        self.assertEqual(next(n for n in nodes if n['id'] == 'N1')['trend'], 'naik')

    def test_readings_range_and_limits(self):
        self.add_reading(self.n1, 1, 5, 1)
        self.add_reading(self.n1, 2, 3, None)  # tanpa level: tidak ikut grafik
        now = timezone.now()
        c = self.as_user(self.warga)

        def ms(d):
            return int(d.timestamp() * 1000)

        r = c.get(f'/api/nodes/N1/readings?from={ms(now - timedelta(hours=1))}&to={ms(now)}').json()
        self.assertEqual(len(r), 1)
        self.assertEqual(set(r[0]), {'t', 'level', 'rel', 'suhu', 'rh'})
        self.assertEqual(len(r[0]['rel']), 9)
        too_long = c.get(f'/api/nodes/N1/readings?from={ms(now - timedelta(days=8))}&to={ms(now)}')
        self.assertEqual(too_long.json()['detail'], 'Rentang maksimal 7 hari.')
        self.assertEqual(c.get(f'/api/nodes/N9/readings?from=1&to={ms(now)}').status_code, 404)
        huge = c.get('/api/nodes/N1/readings?from=1796828293103244709&to=1796828293106844709')
        self.assertEqual((huge.status_code, huge.json()['detail']), (400, 'Format waktu salah.'))  # bukan 500
        self.assertEqual(c.delete('/api/nodes/N1/readings').status_code, 403)  # hapus histori hanya admin
        self.assertEqual(self.as_user(self.admin).delete('/api/nodes/N1/readings').json()['deleted'], 2)

    def test_node_management_admin_only(self):
        adm, mgr = self.as_user(self.admin), self.as_user(self.manager)
        new = {'id': 'N5', 'nama': 'Timur', 'x': 1, 'y': 1}
        self.assertEqual(mgr.post('/api/nodes', new, format='json').status_code, 403)
        bad = adm.post('/api/nodes', {'id': 'X5', 'nama': 'ab', 'x': 99, 'y': 1}, format='json')
        self.assertEqual(sorted(bad.json()['fields']), ['id', 'nama', 'x'])
        self.assertEqual(adm.post('/api/nodes', {**new, 'id': 'n5'}, format='json').status_code, 201)
        self.assertEqual(adm.put('/api/nodes/N5', {'x': 3, 'y': 4}, format='json').status_code, 200)
        self.assertEqual(Node.objects.get(pk='N5').pos_x, 3)
        self.assertEqual(adm.put('/api/nodes/N5/r0', {'r0': [1] * 9}, format='json').status_code, 200)
        self.assertEqual(adm.put('/api/nodes/N5/r0', {'r0': [1, 2]}, format='json').status_code, 400)
        listed = {n['id']: n for n in adm.get('/api/nodes').json()}
        self.assertEqual(listed['N5']['r0'], [1.0] * 9)
        self.assertFalse(listed['N5']['hasSignal'])
        self.assertEqual(adm.delete('/api/nodes/N5').status_code, 204)

    def test_reports_flow_and_roles(self):
        self.add_reading(self.n1, 1, 1, 2)
        warga, mgr = self.as_user(self.warga), self.as_user(self.manager)
        bad = warga.post('/api/reports', {'felt': 5, 'text': 'pendek'}, format='json')
        self.assertEqual(sorted(bad.json()['fields']), ['felt', 'text'])
        self.assertEqual(mgr.post('/api/reports', {'felt': 1, 'text': 'x' * 12}, format='json').status_code, 403)
        ok = warga.post('/api/reports', {'felt': 2, 'node': 'N1', 'text': 'Bau busuk sampai halte', 'photo': png_data_url()}, format='json')
        self.assertEqual(ok.status_code, 201)
        rep = ok.json()
        self.assertEqual((rep['status'], rep['pelapor'], rep['sensorLevel']), ('baru', 'warga', 2))
        self.assertTrue(rep['photo'].startswith('/media/laporan_img/'))
        broken = warga.post('/api/reports', {'felt': 1, 'text': 'x' * 12, 'photo': 'data:image/png;base64,AAAA'}, format='json')
        self.assertEqual(broken.status_code, 400)
        self.assertEqual(Report.objects.count(), 1)  # laporan dengan foto rusak dibatalkan
        # warga hanya melihat miliknya, pengelola melihat semua
        other = User.objects.create_user('warga2', 'w2@x.id', 'rahasia-warga-2')
        Report.objects.create(user=other, tingkat_dirasakan=0, description='laporan orang lain')
        self.assertEqual(len(warga.get('/api/reports').json()), 1)
        self.assertEqual(len(mgr.get('/api/reports').json()), 2)
        # ubah status
        url = f'/api/reports/{rep["id"]}'
        self.assertEqual(warga.patch(url, {'status': 'selesai'}, format='json').status_code, 403)
        done = mgr.patch(url, {'status': 'diproses'}, format='json').json()
        self.assertEqual((done['status'], done['by']), ('diproses', 'pengelola'))
        self.assertIsNone(mgr.patch(url, {'status': 'baru'}, format='json').json()['by'])
        self.assertEqual(mgr.patch(url, {'status': 'x'}, format='json').status_code, 400)

    def test_notifications_high_run_and_offline(self):
        for i in range(4):
            self.add_reading(self.n1, i + 1, 4 - i, 2)  # empat Tinggi berturut-turut, terakhir 1 menit lalu
        self.add_reading(self.n2, 1, 40, 0)  # sudah lama diam
        got = self.as_user(self.manager).get('/api/notifications?hours=6').json()
        self.assertEqual(sorted((n['node'], n['jenis']) for n in got), [('N1', 'tinggi'), ('N2', 'offline')])
        self.assertEqual(self.as_user(self.warga).get('/api/notifications').status_code, 200)  # untuk dashboard warga
        self.assertEqual(APIClient().get('/api/notifications').status_code, 401)

    def test_sus_score_and_admin_only(self):
        warga, adm = self.as_user(self.warga), self.as_user(self.admin)
        best = warga.post('/api/sus', {'kode': 'P01', 'peran': 'Warga', 'answers': [5, 1] * 5}, format='json').json()
        self.assertEqual(best['score'], 100.0)
        worst = warga.post('/api/sus', {'kode': 'P02', 'peran': 'Warga', 'answers': [1, 5] * 5}, format='json').json()
        self.assertEqual(worst['score'], 0.0)
        self.assertEqual(warga.post('/api/sus', {'kode': '', 'answers': [3]}, format='json').status_code, 400)
        self.assertEqual(warga.get('/api/sus').status_code, 403)
        self.assertEqual(len(adm.get('/api/sus').json()), 2)
        self.assertEqual(adm.delete(f'/api/sus/{best["id"]}').status_code, 204)

    def test_accounts_and_password(self):
        adm = self.as_user(self.admin)
        self.assertEqual(self.as_user(self.warga).get('/api/accounts').status_code, 403)
        new = {'username': 'kelola2', 'email': 'k2@x.id', 'password': 'rahasia-kelola-2', 'role': 'Pengelola'}
        self.assertEqual(adm.post('/api/accounts', new, format='json').status_code, 201)
        self.assertEqual(User.objects.get(username='kelola2').role, 'pengelola')
        self.assertEqual(adm.delete('/api/accounts/admin').status_code, 400)  # tidak bisa hapus diri sendiri
        self.assertEqual(adm.delete('/api/accounts/kelola2').status_code, 204)
        w = self.as_user(self.warga)
        bad = w.put('/api/auth/password', {'old': 'salah', 'new': '123'}, format='json')
        self.assertEqual(sorted(bad.json()['fields']), ['new', 'old'])
        ok = w.put('/api/auth/password', {'old': 'rahasia-warga-1', 'new': 'rahasia-baru-99'}, format='json')
        self.assertEqual(ok.status_code, 200)
        self.assertTrue(User.objects.get(username='warga').check_password('rahasia-baru-99'))
        self.assertEqual(w.put('/api/auth/profile', {'email': 'p@x.id'}, format='json').status_code, 400)  # milik pengelola

    def test_bootstrap_command_is_repeatable(self):
        Node.objects.all().delete()
        User.objects.filter(role=User.Role.ADMIN).delete()
        os.environ['WEB_ADMIN_PASSWORD'] = 'rahasia-awal-1'
        try:
            call_command('bootstrap', stdout=io.StringIO())
            call_command('bootstrap', stdout=io.StringIO())
        finally:
            del os.environ['WEB_ADMIN_PASSWORD']
        self.assertEqual(sorted(Node.objects.values_list('node_id', flat=True)), ['N1', 'N2', 'N3', 'N4'])
        admins = User.objects.filter(role=User.Role.ADMIN)
        self.assertEqual(admins.count(), 1)  # dua kali dijalankan, akun admin tidak dobel
        self.assertTrue(admins[0].check_password('rahasia-awal-1'))


class NodeRedSqlTest(TestCase):
    """SQL yang sama dengan cloud/nodered/reading.js, terhadap tabel buatan migrasi Django.

    Di server: docker compose exec web python manage.py test monitor.test_api.NodeRedSqlTest (PostgreSQL).
    """
    def test_insert_without_model_ver_then_level_update(self):
        from django.db import connection
        Node.objects.create(node_id='N1', nama='Gerbang')
        cols = ['node_id', 'seq', 'waktu', *SENSORS, 'suhu', 'kelembapan']
        ph = ', '.join(['%s'] * len(cols))
        sql = f'INSERT INTO monitor_reading ({", ".join(cols)}) VALUES ({ph}) ON CONFLICT (node_id, seq) DO NOTHING'
        row = ['N1', 7, timezone.now(), *[0.5] * len(SENSORS), 30.1, None]
        with connection.cursor() as cur:
            cur.execute(sql, row)
            cur.execute(sql, row)  # QoS 1 bisa mengirim dua kali: dilewati
            cur.execute('UPDATE monitor_reading SET level = %s, model_ver = %s WHERE node_id = %s AND seq = %s',
                        [2, 'kmeans-c3b1a99c', 'N1', 7])
        r = Reading.objects.get()
        self.assertEqual((r.level, r.model_ver, r.kelembapan), (2, 'kmeans-c3b1a99c', None))
