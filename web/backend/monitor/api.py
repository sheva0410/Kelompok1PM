"""Endpoint REST untuk dashboard web (web/frontend/js/api.js memanggil semuanya).

Bentuk JSON mengikuti yang dipakai halaman frontend. Kesalahan selalu berbentuk
{"detail": "...", "fields": {"nama_isian": "pesan"}} supaya frontend bisa menampilkannya di bawah isian.
"""
import base64
import binascii
import io
import re
import uuid
from datetime import datetime, timedelta, timezone as dt_timezone

from django.contrib.auth import authenticate
from django.contrib.auth.password_validation import validate_password
from django.core.exceptions import ValidationError as DjangoValidationError
from django.core.files.base import ContentFile
from django.core.validators import validate_email
from django.db import connection
from django.db.models import Exists, OuterRef
from django.utils import timezone
from PIL import Image
from rest_framework import permissions
from rest_framework.authtoken.models import Token
from rest_framework.exceptions import APIException
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView, exception_handler as drf_exception_handler

from .models import SENSORS, Node, Reading, Report, SusResponse, User
from .views import IsManagerOrAdmin, parse_datetime_param

OFFLINE = timedelta(seconds=180)  # NFR-05: node tanpa data lebih dari 180 detik = tidak aktif
MAX_RANGE = timedelta(days=7)  # batas rentang riwayat per permintaan
MAX_PHOTO_BYTES = 2 * 1024 * 1024
ROLE_LABEL = {User.Role.WARGA: 'Warga', User.Role.PENGELOLA: 'Pengelola', User.Role.ADMIN: 'Admin'}
ROLE_VALUE = {label: value for value, label in ROLE_LABEL.items()}


# ---------- kesalahan ----------
class ApiError(APIException):
    status_code = 400

    def __init__(self, detail, fields=None, status_code=None):
        super().__init__(detail)
        self.fields = fields or {}
        if status_code:
            self.status_code = status_code


def api_exception_handler(exc, context):
    resp = drf_exception_handler(exc, context)
    if resp is None:
        return None
    if isinstance(exc, ApiError):
        resp.data = {'detail': str(exc.detail), 'fields': exc.fields}
    elif resp.status_code == 401:
        resp.data = {'detail': 'Sesi berakhir. Silakan masuk lagi.'}
    elif resp.status_code == 403:
        resp.data = {'detail': 'Anda tidak punya akses untuk tindakan ini.'}
    elif resp.status_code == 404:
        resp.data = {'detail': 'Data tidak ditemukan.'}
    elif resp.status_code == 429:
        resp.data = {'detail': 'Terlalu banyak percobaan. Coba lagi sebentar lagi.'}
    elif resp.status_code == 400 and isinstance(resp.data, dict):
        fields = {k: (v[0] if isinstance(v, list) and v else v) for k, v in resp.data.items()}
        resp.data = {'detail': 'Data belum valid.', 'fields': fields}
    return resp


# ---------- izin dan util ----------
class IsAdmin(permissions.BasePermission):
    def has_permission(self, request, view):
        u = request.user
        return bool(u and u.is_authenticated and (u.is_superuser or u.role == User.Role.ADMIN))


def role_label(user):
    return 'Admin' if user.is_superuser else ROLE_LABEL[user.role]


def ms(dt):
    return int(dt.timestamp() * 1000) if dt else None


def node_sort_key(node_id):
    return int(node_id[1:]) if node_id[1:].isdigit() else 0


def parse_time(value, name, end_of_day=False):
    """Epoch milidetik (dari frontend), tanggal YYYY-MM-DD, atau ISO 8601."""
    if not value:
        return None
    if re.fullmatch(r'\d{10,}', value):
        try:
            return datetime.fromtimestamp(int(value) / 1000, tz=dt_timezone.utc)
        except (OverflowError, OSError, ValueError):  # angka di luar jangkauan tanggal
            raise ApiError('Format waktu salah.', {name: 'Waktu di luar jangkauan.'})
    return parse_datetime_param(value, name, end_of_day)


def get_node(node_id):
    try:
        return Node.objects.get(pk=node_id)
    except Node.DoesNotExist:
        raise ApiError(f'Node {node_id} tidak ditemukan.', status_code=404)


def body(request):
    return request.data if isinstance(request.data, dict) else {}


def text(data, key):
    v = data.get(key)
    return v.strip() if isinstance(v, str) else ''


def sus_score(answers):
    """Lampiran F: butir ganjil (skor - 1), genap (5 - skor), jumlah x 2,5 = 0..100."""
    return sum((a - 1) if i % 2 == 0 else (5 - a) for i, a in enumerate(answers)) * 2.5


# ---------- akun ----------
def check_account(data, current=None):
    """Aturan sama dengan formulir daftar dan tambah akun. `current` = akun yang sedang diubah."""
    username, email, password = text(data, 'username'), text(data, 'email'), data.get('password') or ''
    errors = {}
    if current is None:
        if not re.fullmatch(r'[A-Za-z0-9._]{3,30}', username):
            errors['username'] = 'Username 3–30 karakter: huruf, angka, titik, atau garis bawah.'
        elif User.objects.filter(username__iexact=username).exists():
            errors['username'] = 'Username sudah dipakai.'
        if len(password) < 8:
            errors['password'] = 'Password minimal 8 karakter.'
        else:
            try:
                validate_password(password)
            except DjangoValidationError as e:
                errors['password'] = e.messages[0]
    try:
        validate_email(email)
    except DjangoValidationError:
        errors['email'] = 'Format email belum benar.'
    else:
        taken = User.objects.filter(email__iexact=email)
        if current is not None:
            taken = taken.exclude(pk=current.pk)
        if taken.exists():
            errors['email'] = 'Email sudah dipakai akun lain.' if current else 'Email sudah terdaftar.'
    return errors


class LoginView(APIView):
    authentication_classes = []
    permission_classes = [permissions.AllowAny]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = 'auth'

    def post(self, request):
        data = body(request)
        user = authenticate(username=text(data, 'username'), password=data.get('password') or '')
        if user is None:
            raise ApiError('Username atau password salah.')
        token, _ = Token.objects.get_or_create(user=user)
        return Response({'token': token.key, 'username': user.username, 'role': role_label(user)})


class RegisterView(APIView):
    authentication_classes = []
    permission_classes = [permissions.AllowAny]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = 'auth'

    def post(self, request):
        data = body(request)
        errors = check_account(data)
        if errors:
            raise ApiError('Data belum valid.', errors)
        user = User.objects.create_user(username=text(data, 'username'), email=text(data, 'email'),
                                        password=data['password'], role=User.Role.WARGA)
        return Response({'username': user.username, 'role': 'Warga'}, status=201)


class LogoutView(APIView):
    def post(self, request):
        Token.objects.filter(user=request.user).delete()
        return Response(status=204)


class ProfileView(APIView):
    def get(self, request):
        u = request.user
        return Response({'username': u.username, 'role': role_label(u), 'email': u.email})

    def put(self, request):
        email = text(body(request), 'email')
        errors = check_account({'email': email}, current=request.user)
        if errors:
            raise ApiError(errors['email'], errors)
        request.user.email = email
        request.user.save(update_fields=['email'])
        return Response({'ok': True})


class PasswordView(APIView):
    def put(self, request):
        data, user, errors = body(request), request.user, {}
        old, new = data.get('old') or '', data.get('new') or ''
        if not user.check_password(old):
            errors['old'] = 'Password lama tidak cocok.'
        if len(new) < 8:
            errors['new'] = 'Password baru minimal 8 karakter.'
        elif new == old:
            errors['new'] = 'Password baru harus berbeda dari password lama.'
        else:
            try:
                validate_password(new, user)
            except DjangoValidationError as e:
                errors['new'] = e.messages[0]
        if errors:
            raise ApiError('Password belum diganti.', errors)
        user.set_password(new)
        user.save(update_fields=['password'])
        return Response({'ok': True})


class AccountListView(APIView):
    permission_classes = [IsAdmin]

    def get(self, request):
        users = User.objects.order_by('username')
        return Response([{'username': u.username, 'role': role_label(u), 'email': u.email} for u in users])

    def post(self, request):
        data = body(request)
        errors = check_account(data)
        if data.get('role') not in ROLE_VALUE:
            errors['role'] = 'Pilih peran.'
        if errors:
            raise ApiError('Data akun belum valid.', errors)
        User.objects.create_user(username=text(data, 'username'), email=text(data, 'email'),
                                 password=data['password'], role=ROLE_VALUE[data['role']])
        return Response({'ok': True}, status=201)


class AccountDetailView(APIView):
    permission_classes = [IsAdmin]

    def delete(self, request, username):
        if username == request.user.username:
            raise ApiError('Akun yang sedang dipakai tidak bisa dihapus.')
        deleted, _ = User.objects.filter(username=username).delete()
        if not deleted:
            raise ApiError('Akun tidak ditemukan.', status_code=404)
        return Response(status=204)


# ---------- status dan node ----------
def node_status(node, now):
    # 15 pembacaan terakhir yang punya tingkat bau; pembacaan tanpa suhu/kelembapan tidak diberi level
    rows = list(node.readings.filter(level__isnull=False).order_by('-waktu')
                .values_list('waktu', 'level', 'suhu', 'kelembapan')[:15])
    out = {'id': node.node_id, 'nama': node.nama, 'x': node.pos_x, 'y': node.pos_y}
    if not rows:
        return {**out, 'active': False, 'noData': True, 'level': None, 'lastT': None,
                'trend': 'stabil', 'suhu': None, 'rh': None}
    waktu, level, suhu, rh = rows[0]
    return {**out, 'active': now - waktu <= OFFLINE, 'noData': False, 'level': level, 'lastT': ms(waktu),
            'trend': trend_of([r[1] for r in reversed(rows)]), 'suhu': suhu, 'rh': rh}


def trend_of(levels):
    """FR-07: kemiringan regresi linear 15 tingkat terakhir, ambang ±0,05."""
    n = len(levels)
    if n < 2:
        return 'stabil'
    mx, my = (n - 1) / 2, sum(levels) / n
    var = sum((i - mx) ** 2 for i in range(n))
    slope = sum((i - mx) * (v - my) for i, v in enumerate(levels)) / var
    return 'naik' if slope > 0.05 else 'turun' if slope < -0.05 else 'stabil'


class StatusView(APIView):
    def get(self, request):
        now = timezone.now()
        nodes = [node_status(n, now) for n in sorted(Node.objects.all(), key=lambda n: node_sort_key(n.node_id))]
        active = [n for n in nodes if n['active']]
        level = max((n['level'] for n in active), default=None)  # FR-06: tertinggi di antara node aktif
        counts = [0, 0, 0]
        for n in active:
            counts[n['level']] += 1
        return Response({'level': level, 'counts': counts, 'offline': len(nodes) - len(active),
                         'worst': [n['id'] for n in active if n['level'] == level],
                         'nodes': nodes, 'updatedAt': ms(now)})


def check_node_fields(data, need_all):
    errors, out = {}, {}
    if need_all or 'nama' in data:
        nama = text(data, 'nama')
        if len(nama) < 3:
            errors['nama'] = 'Tulis lokasi node minimal 3 karakter.'
        out['nama'] = nama
    for key, top, label in (('x', 26, 'x'), ('y', 15, 'y')):
        if need_all or key in data:
            try:
                v = float(data.get(key))
            except (TypeError, ValueError):
                v = None
            if v is None or not 0 <= v <= top:
                errors[key] = f'Posisi {label} antara 0 dan {top} m.'
            out[key] = v
    return errors, out


class NodeListView(APIView):
    def get(self, request):
        nodes = Node.objects.annotate(has_signal=Exists(Reading.objects.filter(node=OuterRef('pk'))))
        return Response([{'id': n.node_id, 'nama': n.nama, 'x': n.pos_x, 'y': n.pos_y, 'r0': n.r0,
                          'r0At': ms(n.r0_at), 'hasSignal': n.has_signal}
                         for n in sorted(nodes, key=lambda n: node_sort_key(n.node_id))])

    def post(self, request):
        if not IsAdmin().has_permission(request, self):
            self.permission_denied(request)
        data = body(request)
        node_id = text(data, 'id').upper()
        errors, fields = check_node_fields(data, need_all=True)
        if not re.fullmatch(r'N\d{1,3}', node_id):
            errors['id'] = 'ID node berformat N diikuti angka, misalnya N5.'
        elif Node.objects.filter(pk=node_id).exists():
            errors['id'] = f'ID {node_id} sudah dipakai.'
        if errors:
            raise ApiError('Data node belum valid.', errors)
        Node.objects.create(node_id=node_id, nama=fields['nama'], pos_x=fields['x'], pos_y=fields['y'])
        return Response({'id': node_id}, status=201)


class NodeDetailView(APIView):
    permission_classes = [IsAdmin]

    def put(self, request, node_id):
        node = get_node(node_id)
        errors, fields = check_node_fields(body(request), need_all=False)
        if errors:
            raise ApiError(next(iter(errors.values())), errors)
        node.nama = fields.get('nama', node.nama)
        node.pos_x = fields.get('x', node.pos_x)
        node.pos_y = fields.get('y', node.pos_y)
        node.save()
        return Response({'ok': True})

    def delete(self, request, node_id):
        node = get_node(node_id)
        if Node.objects.count() <= 1:
            raise ApiError('Minimal harus ada satu node.')
        node.delete()  # pembacaan node ini ikut terhapus
        return Response(status=204)


class NodeR0View(APIView):
    permission_classes = [IsAdmin]

    def put(self, request, node_id):
        node = get_node(node_id)
        values = body(request).get('r0')
        ok = isinstance(values, list) and len(values) == len(SENSORS) and all(
            isinstance(v, (int, float)) and not isinstance(v, bool) and v > 0 for v in values)
        if not ok:
            raise ApiError(f'Isi {len(SENSORS)} angka R0 (kOhm), semuanya lebih dari 0.', {'r0': 'Format R0 salah.'})
        node.r0, node.r0_at = [round(float(v), 1) for v in values], timezone.now()
        node.save(update_fields=['r0', 'r0_at'])
        return Response({'ok': True})


class NodeReadingsView(APIView):
    def get(self, request, node_id):
        node = get_node(node_id)
        start = parse_time(request.query_params.get('from'), 'from')
        end = parse_time(request.query_params.get('to'), 'to')
        if not start or not end or end <= start:
            raise ApiError('Waktu akhir harus setelah waktu awal.')
        if end - start > MAX_RANGE + timedelta(minutes=1):
            raise ApiError('Rentang maksimal 7 hari.')
        rows = (Reading.objects.filter(node=node, waktu__gte=start, waktu__lte=end, level__isnull=False,
                                       suhu__isnull=False, kelembapan__isnull=False)
                .order_by('waktu').values_list('waktu', 'level', *SENSORS, 'suhu', 'kelembapan'))
        return Response([{'t': ms(r[0]), 'level': r[1], 'rel': list(r[2:2 + len(SENSORS)]),
                          'suhu': r[-2], 'rh': r[-1]} for r in rows])

    def delete(self, request, node_id):
        if not IsAdmin().has_permission(request, self):
            self.permission_denied(request)
        deleted, _ = Reading.objects.filter(node=get_node(node_id)).delete()
        return Response({'deleted': deleted})


# ---------- notifikasi ----------
class NotificationsView(APIView):
    """Kejadian FR-10 yang dihitung dari pembacaan (bukan catatan pengiriman Telegram).

    Peringatan yang benar-benar terkirim dikelola Grafana; di sini hanya kejadiannya.
    Dashboard warga juga menampilkannya sebagai pemberitahuan, jadi semua yang sudah masuk boleh membaca.
    """

    def get(self, request):
        try:
            hours = min(max(float(request.query_params.get('hours', 6)), 1), 168)
        except ValueError:
            hours = 6
        now = timezone.now()
        since = now - timedelta(hours=hours)
        out = []
        for node in Node.objects.all():
            rows = list(Reading.objects.filter(node=node, waktu__gte=since, level__isnull=False)
                        .order_by('waktu').values_list('waktu', 'level'))
            run, last = 0, None
            for waktu, level in rows:
                run = run + 1 if level == 2 else 0
                if run >= 3 and (last is None or waktu - last >= timedelta(minutes=30)):
                    out.append({'id': f'{node.node_id}-t-{ms(waktu)}', 'node': node.node_id, 'level': 2, 't': ms(waktu),
                                'jenis': 'tinggi', 'kanal': 'Dihitung dari data',
                                'pesan': f'{node.node_id} berstatus Tinggi 3 kali berturut-turut'})
                    last = waktu
            if rows and now - rows[-1][0] > OFFLINE:
                seen = timezone.localtime(rows[-1][0]).strftime('%H:%M')
                out.append({'id': f'{node.node_id}-o-{ms(rows[-1][0])}', 'node': node.node_id, 'level': None,
                            't': ms(rows[-1][0] + OFFLINE), 'jenis': 'offline', 'kanal': 'Dihitung dari data',
                            'pesan': f'{node.node_id} tidak mengirim data sejak {seen}'})
        out.sort(key=lambda n: n['t'], reverse=True)
        return Response(out)


# ---------- laporan warga ----------
def report_json(r):
    level = None
    if r.node_id:  # tingkat dari sensor saat laporan dibuat: pembacaan terakhir dalam 15 menit sebelumnya
        level = (Reading.objects.filter(node_id=r.node_id, level__isnull=False, waktu__lte=r.created_at,
                                        waktu__gte=r.created_at - timedelta(minutes=15))
                 .order_by('-waktu').values_list('level', flat=True).first())
    return {'id': r.id, 't': ms(r.created_at), 'node': r.node_id, 'felt': r.tingkat_dirasakan,
            'text': r.description, 'status': r.status, 'by': r.handled_by.username if r.handled_by else None,
            'pelapor': r.user.username, 'photo': r.image.url if r.image else None, 'sensorLevel': level}


def save_photo(report, data_url):
    m = re.fullmatch(r'data:image/(?:jpeg|png);base64,([A-Za-z0-9+/=\s]+)', data_url or '')
    if not m:
        raise ApiError('Foto harus berupa gambar JPEG atau PNG.', {'photo': 'Format foto salah.'})
    try:
        raw = base64.b64decode(m.group(1), validate=False)
        if len(raw) > MAX_PHOTO_BYTES:
            raise ApiError('Foto terlalu besar (maksimal 2 MB).', {'photo': 'Foto terlalu besar.'})
        img = Image.open(io.BytesIO(raw))
        img.verify()
        ext = 'png' if img.format == 'PNG' else 'jpg'
    except (binascii.Error, OSError, ValueError, Image.DecompressionBombError):
        raise ApiError('Foto tidak bisa dibaca.', {'photo': 'Foto rusak.'})
    report.image.save(f'{uuid.uuid4().hex}.{ext}', ContentFile(raw), save=True)


class ReportListView(APIView):
    def get(self, request):
        qs = Report.objects.select_related('user', 'handled_by')
        if not IsManagerOrAdmin().has_permission(request, self):
            qs = qs.filter(user=request.user)
        return Response([report_json(r) for r in qs[:200]])

    def post(self, request):
        if request.user.role != User.Role.WARGA or request.user.is_superuser:
            self.permission_denied(request)
        data, errors = body(request), {}
        felt, desc = data.get('felt'), text(data, 'text')
        if isinstance(felt, bool) or felt not in (0, 1, 2):
            errors['felt'] = 'Pilih tingkat bau yang Anda rasakan.'
        if len(desc) < 10:
            errors['text'] = 'Tulis deskripsi minimal 10 karakter.'
        node_id = data.get('node') or None
        if node_id and not Node.objects.filter(pk=node_id).exists():
            errors['node'] = 'Node tidak ditemukan.'
        if errors:
            raise ApiError('Laporan belum lengkap.', errors)
        report = Report.objects.create(user=request.user, node_id=node_id, tingkat_dirasakan=felt, description=desc)
        if data.get('photo'):
            try:
                save_photo(report, data['photo'])
            except ApiError:
                report.delete()
                raise
        return Response(report_json(report), status=201)


class ReportDetailView(APIView):
    permission_classes = [IsManagerOrAdmin]

    def patch(self, request, pk):
        try:
            report = Report.objects.select_related('user', 'handled_by').get(pk=pk)
        except Report.DoesNotExist:
            raise ApiError('Laporan tidak ditemukan.', status_code=404)
        status = body(request).get('status')
        if status not in Report.Status.values:
            raise ApiError('Status harus baru, diproses, atau selesai.', {'status': 'Status salah.'})
        report.status = status
        report.handled_by = None if status == Report.Status.BARU else request.user
        report.save(update_fields=['status', 'handled_by'])
        return Response(report_json(report))


# ---------- kuesioner SUS ----------
def sus_json(r):
    return {'id': r.id, 't': ms(r.created_at), 'kode': r.kode, 'peran': r.peran, 'platform': r.platform,
            'answers': r.answers, 'score': r.score, 'by': r.by.username if r.by else None}


class SusListView(APIView):
    def get(self, request):
        if not IsAdmin().has_permission(request, self):
            self.permission_denied(request)
        return Response([sus_json(r) for r in SusResponse.objects.select_related('by')])

    def post(self, request):
        data, errors = body(request), {}
        kode, peran, answers = text(data, 'kode'), text(data, 'peran'), data.get('answers')
        if not kode:
            errors['kode'] = 'Isi nama atau kode partisipan.'
        if not peran:
            errors['peran'] = 'Pilih peran saat pengujian.'
        if not (isinstance(answers, list) and len(answers) == 10 and all(
                isinstance(a, int) and not isinstance(a, bool) and 1 <= a <= 5 for a in answers)):
            errors['answers'] = 'Jawab kesepuluh pernyataan.'
        if errors:
            raise ApiError('Kuesioner belum lengkap.', errors)
        rec = SusResponse.objects.create(kode=kode[:50], peran=peran[:50], platform=text(data, 'platform')[:50] or 'Dashboard web',
                                         answers=answers, score=sus_score(answers), by=request.user)
        return Response(sus_json(rec), status=201)


class SusDetailView(APIView):
    permission_classes = [IsAdmin]

    def delete(self, request, pk):
        deleted, _ = SusResponse.objects.filter(pk=pk).delete()
        if not deleted:
            raise ApiError('Jawaban tidak ditemukan.', status_code=404)
        return Response(status=204)


# ---------- pemeriksaan hidup (untuk docker compose) ----------
class HealthView(APIView):
    authentication_classes = []
    permission_classes = [permissions.AllowAny]

    def get(self, request):
        connection.ensure_connection()
        return Response({'ok': True})
