import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'models.dart';

/// Data contoh, salinan logika web/frontend/js/mock-api.js.
///
/// Sinyal sensor adalah fungsi murni dari waktu, jadi grafik tetap konsisten
/// tanpa menyimpan ribuan pembacaan. Akun dan laporan disimpan di
/// SharedPreferences supaya tetap ada setelah aplikasi ditutup.
class MockApi implements SmartTpsApi {
  static const _dbKey = 'smarttps_mock_v1';
  static const _sessionKey = 'smarttps_session';
  static const _min = 60000;
  static const _offlineMs = 180000; // NFR-05: node tanpa data > 180 detik = tidak aktif

  static const _nodes = [
    (id: 'N1', nama: 'Pojok barat laut, dekat pos jaga', x: 4.0, y: 3.5),
    (id: 'N2', nama: 'Sisi selatan, dekat gerbang', x: 13.5, y: 13.0),
    (id: 'N3', nama: 'Sisi barat, dekat saluran air', x: 3.5, y: 11.5),
    (id: 'N4', nama: 'Sisi timur, dekat bak kontainer', x: 21.0, y: 7.0),
  ];

  // Seberapa kuat tiap sensor bereaksi terhadap bau (kolom `a` di web).
  static const _sensorGain = [0.45, 0.30, 0.55, 0.20, 0.22, 0.25, 0.40, 0.70, 0.65];

  // Skenario "Siang ramai": f = nilai awal, t = nilai saat data dibuat,
  // d = perubahan per menit, off = menit sejak node terputus.
  static const _scenario = {
    'N1': (f: .20, t: .22, d: 0.0, off: 0),
    'N2': (f: .30, t: .48, d: .002, off: 0),
    'N3': (f: .28, t: .30, d: 0.0, off: 9),
    'N4': (f: .50, t: .84, d: .001, off: 0),
  };

  static const _accounts = [
    (username: 'pengelola', password: 'pengelola123', role: 'pengelola', email: 'pengelola@contoh.id'),
    (username: 'admin', password: 'admin123', role: 'admin', email: 'admin@contoh.id'),
    (username: 'warga', password: 'warga123', role: 'warga', email: 'warga@contoh.id'),
  ];

  SharedPreferences? _prefs;
  late int _createdAt;
  late List<Report> _reports;
  String? _username;

  Future<void> _ensure() async {
    if (_prefs != null) return;
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_dbKey);
    if (raw != null) {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      _createdAt = j['createdAt'] as int;
      _reports = (j['reports'] as List).map((e) => Report.fromJson(e as Map<String, dynamic>)).toList();
    } else {
      _fresh();
      await p.setString(_dbKey, _encode());
    }
    _username = p.getString(_sessionKey);
    _prefs = p;
  }

  void _fresh() {
    final t0 = DateTime.now().millisecondsSinceEpoch ~/ _min * _min;
    _createdAt = t0;
    DateTime ago(int m) => DateTime.fromMillisecondsSinceEpoch(t0 - m * _min);
    _reports = [
      Report(id: 147, t: ago(12), node: 'N4', felt: 2, text: 'Bau busuk sampai ke halte angkot di depan terminal, sudah dari jam satu siang.', status: ReportStatus.baru, by: null, pelapor: 'warga'),
      Report(id: 146, t: ago(38), node: 'N2', felt: 1, text: 'Air lindi menggenang di dekat gerbang, baunya terbawa angin ke warung.', status: ReportStatus.baru, by: null, pelapor: 'warga2'),
      Report(id: 145, t: ago(132), node: null, felt: 2, text: 'Ada pembakaran sampah plastik di belakang TPS, asapnya masuk ke rumah.', status: ReportStatus.diproses, by: 'pengelola', pelapor: 'warga3'),
      Report(id: 144, t: ago(300), node: 'N4', felt: 1, text: 'Bak kontainer penuh dan belum diangkut sejak Senin.', status: ReportStatus.diproses, by: 'pengelola', pelapor: 'warga'),
      Report(id: 143, t: ago(1200), node: 'N1', felt: 0, text: 'Bau mulai tercium sejak pagi, belum terlalu parah.', status: ReportStatus.selesai, by: 'pengelola', pelapor: 'warga2'),
      Report(id: 142, t: ago(1500), node: 'N3', felt: 1, text: 'Saluran air di sisi barat mampet, bau saat sore hari.', status: ReportStatus.selesai, by: 'pengelola', pelapor: 'warga3'),
    ];
  }

  String _encode() => jsonEncode({'createdAt': _createdAt, 'reports': _reports.map((r) => r.toJson()).toList()});

  // Jeda kecil supaya tampilan memuat (skeleton) ikut teruji.
  Future<T> _delay<T>(T v) => Future.delayed(const Duration(milliseconds: 250), () => v);

  User? _currentUser() {
    for (final a in _accounts) {
      if (a.username == _username) return User(username: a.username, role: Role.parse(a.role), email: a.email);
    }
    return null;
  }

  User _needUser() => _currentUser() ?? (throw const ApiException('Sesi berakhir. Silakan masuk lagi.', auth: true));

  /* ---------- sesi ---------- */

  @override
  Future<User?> restoreSession() async {
    await _ensure();
    return _currentUser();
  }

  @override
  Future<User> login(String username, String password) async {
    await _ensure();
    for (final a in _accounts) {
      if (a.username == username.trim() && a.password == password) {
        _username = a.username;
        await _prefs!.setString(_sessionKey, a.username);
        return _delay(_currentUser()!);
      }
    }
    await _delay(null);
    throw const ApiException('Username atau password salah.');
  }

  @override
  Future<void> logout() async {
    await _ensure();
    _username = null;
    await _prefs!.remove(_sessionKey);
  }

  /* ---------- data ---------- */

  @override
  Future<TpsStatus> getStatus() async {
    await _ensure();
    final nodes = [for (var i = 0; i < _nodes.length; i++) _nodeStatus(i)];
    final act = nodes.where((n) => n.active).toList();
    final level = act.isEmpty ? null : act.map((n) => n.level!).reduce(math.max);
    final counts = [0, 0, 0];
    var off = 0;
    for (final n in nodes) {
      if (n.active) {
        counts[n.level!]++;
      } else {
        off++;
      }
    }
    return _delay(TpsStatus(
      level: level,
      counts: counts,
      offline: off,
      worst: [for (final n in act) if (n.level == level) n.id],
      nodes: nodes,
      updatedAt: DateTime.now(),
    ));
  }

  @override
  Future<List<Reading>> getReadings(String nodeId, DateTime from, DateTime to) async {
    await _ensure();
    final ni = _nodes.indexWhere((n) => n.id == nodeId);
    if (ni < 0) throw ApiException('Node $nodeId tidak ditemukan.');
    if (!to.isAfter(from)) throw const ApiException('Waktu akhir harus setelah waktu awal.');
    if (to.difference(from).inDays > 7) throw const ApiException('Rentang maksimal 7 hari.');
    final kl = math.min(_lastMinute(ni), to.millisecondsSinceEpoch ~/ _min);
    final k0 = (from.millisecondsSinceEpoch / _min).ceil();
    return _delay([for (var k = k0; k <= kl; k++) _reading(ni, k)]);
  }

  @override
  Future<List<AppNotification>> getNotifications({int hours = 6}) async {
    await _ensure();
    _needUser();
    // FR-10: Tinggi 3x berturut-turut (tidak diulang 30 menit) atau node berhenti mengirim data
    final out = <AppNotification>[];
    final span = hours * 60;
    final now = DateTime.now().millisecondsSinceEpoch;
    for (var ni = 0; ni < _nodes.length; ni++) {
      final id = _nodes[ni].id;
      final kl = _lastMinute(ni);
      var run = 0, last = -1 << 52;
      for (var k = kl - span; k <= kl; k++) {
        final t = k * _min;
        run = _lvOf(_intensity(ni, k)) == 2 ? run + 1 : 0;
        if (run >= 3 && t - last >= 30 * _min) {
          out.add(AppNotification(id: '$id-t-$k', node: id, level: 2, t: DateTime.fromMillisecondsSinceEpoch(t), jenis: 'tinggi', pesan: '$id berstatus Tinggi 3 kali berturut-turut'));
          last = t;
        }
      }
      if (now - kl * _min > _offlineMs) {
        final lastT = DateTime.fromMillisecondsSinceEpoch(kl * _min);
        out.add(AppNotification(
          id: '$id-o-$kl',
          node: id,
          level: null,
          t: DateTime.fromMillisecondsSinceEpoch((kl + 3) * _min),
          jenis: 'offline',
          pesan: '$id tidak mengirim data sejak ${_hhmm(lastT)}',
        ));
      }
    }
    out.sort((a, b) => b.t.compareTo(a.t));
    return _delay(out);
  }

  @override
  Future<List<Report>> getReports() async {
    await _ensure();
    final u = _needUser();
    final list = [..._reports]..sort((a, b) => b.t.compareTo(a.t));
    return _delay(u.role == Role.warga ? list.where((r) => r.pelapor == u.username).toList() : list);
  }

  /* ---------- sinyal sensor contoh ---------- */

  static const _ramp = 25, _blend = 60;

  NodeStatus _nodeStatus(int ni) {
    final n = _nodes[ni];
    final kl = _lastMinute(ni);
    final lastT = kl * _min;
    final r = _reading(ni, kl);
    final first = math.max(0, kl - 14);
    return NodeStatus(
      id: n.id,
      nama: n.nama,
      x: n.x,
      y: n.y,
      active: DateTime.now().millisecondsSinceEpoch - lastT <= _offlineMs,
      noData: false,
      level: r.level,
      lastT: DateTime.fromMillisecondsSinceEpoch(lastT),
      trend: _trendOf([for (var k = first; k <= kl; k++) _lvOf(_intensity(ni, k))]),
      suhu: r.suhu,
      rh: r.rh,
    );
  }

  int _lastMinute(int ni) {
    final off = _scenario[_nodes[ni].id]!.off;
    if (off > 0) return _createdAt ~/ _min - off;
    return DateTime.now().millisecondsSinceEpoch ~/ _min;
  }

  double _intensity(int ni, int k) {
    final c = _scenario[_nodes[ni].id]!;
    final h = _hourOf(k * _min);
    final ph = ni * 1.7;
    final e = 0.055 * math.sin(k / 37 + ph) + 0.035 * math.sin(k / 11.3 + ph * 2) + 0.02 * _hn(ni + 1, k, 1);
    const offs = [-0.08, 0.0, -0.05, 0.18];
    final v = 0.2 + 0.28 * math.max(0, math.sin((h - 7) / 12 * math.pi)) + offs[ni] + e;
    final kEnd = _createdAt ~/ _min - c.off;
    final fe = kEnd - k;
    double target, w;
    if (fe < 0) {
      target = c.t + c.d * (-fe);
      w = 1;
    } else {
      target = fe < _ramp ? c.t + (c.f - c.t) * (fe / (_ramp - 1)) : c.f;
      w = fe < _ramp ? 1 : (fe < _ramp + _blend ? 1 - (fe - _ramp) / _blend : 0);
      w = w * w * (3 - 2 * w);
    }
    return (v * (1 - w) + (target + e * 0.1) * w).clamp(0.05, 0.98);
  }

  Reading _reading(int ni, int k) {
    final s = _intensity(ni, k);
    final h = _hourOf(k * _min);
    final ph = math.sin(2 * math.pi * (h - 9) / 24);
    return Reading(
      t: DateTime.fromMillisecondsSinceEpoch(k * _min),
      level: _lvOf(s),
      rel: [
        for (var j = 0; j < 9; j++)
          (1 - _sensorGain[j] * s * (1 + 0.06 * _hn(ni + 11, k, j)) + 0.012 * _hn(ni + 21, k, j)).clamp(0.12, 1.2).toDouble(),
      ],
      suhu: 28.6 + 3.4 * ph + const [0, 0.6, -0.4, 0.9][ni] + 0.12 * _hn(ni + 31, k, 0),
      rh: (76 - 11 * ph + const [0, -1.5, 2.5, -2][ni] + 0.5 * _hn(ni + 41, k, 0)).clamp(35, 99).toDouble(),
    );
  }

  /// FR-07: kemiringan regresi linear 15 prediksi terakhir, ambang ±0,05.
  static Trend _trendOf(List<int> all) {
    final a = all.length > 15 ? all.sublist(all.length - 15) : all;
    final m = a.length;
    if (m < 2) return Trend.stabil;
    final mx = (m - 1) / 2;
    final my = a.reduce((x, y) => x + y) / m;
    var cov = 0.0, vr = 0.0;
    for (var i = 0; i < m; i++) {
      cov += (i - mx) * (a[i] - my);
      vr += (i - mx) * (i - mx);
    }
    final sl = cov / vr;
    return sl > 0.05 ? Trend.naik : (sl < -0.05 ? Trend.turun : Trend.stabil);
  }

  static int _lvOf(double s) => s < 0.40 ? 0 : (s < 0.68 ? 1 : 2);

  static double _hourOf(int t) {
    final d = DateTime.fromMillisecondsSinceEpoch(t);
    return d.hour + d.minute / 60;
  }

  static String _hhmm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}.${d.minute.toString().padLeft(2, '0')}';

  // Hash 32-bit, sama dengan h32() di web, supaya data contoh sama di web dan aplikasi.
  static int _imul(int a, int b) => (a * b) & 0xFFFFFFFF;

  static double _h32(int a, int b, int c) {
    var x = _imul(a, 0x27d4eb2d) ^ _imul(b, 0x165667b1) ^ _imul(c, 0x1b873593);
    x ^= x >>> 15;
    x = _imul(x, 0x85ebca6b);
    x ^= x >>> 13;
    x = _imul(x, 0xc2b2ae35);
    x ^= x >>> 16;
    return (x & 0xFFFFFFFF) / 4294967296;
  }

  // Noise acak berdistribusi normal yang selalu sama untuk masukan yang sama.
  static double _hn(int a, int b, int c) {
    final u = _h32(a, b, c * 2 + 1) + 1e-9, v = _h32(a, b, c * 2 + 2);
    return math.sqrt(-2 * math.log(u)) * math.cos(2 * math.pi * v);
  }
}
