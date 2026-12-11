import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'models.dart';

/// Data contoh, salinan logika web/frontend/js/mock-api.js.
///
/// Sinyal sensor adalah fungsi murni dari waktu, jadi grafik tetap konsisten
/// tanpa menyimpan ribuan pembacaan. Node, akun, laporan, R0, dan jawaban SUS
/// disimpan di SharedPreferences supaya tetap ada setelah aplikasi ditutup.
class MockApi implements SmartTpsApi, MockControls {
  static const _dbKey = 'smarttps_mock_v1';
  static const _sessionKey = 'smarttps_session';
  static const _min = 60000;
  static const _offlineMs = 180000; // NFR-05: node tanpa data > 180 detik = tidak aktif
  static const _maxRangeMs = 7 * 24 * 60 * _min; // batas rentang riwayat per permintaan

  // Empat node bawaan punya sinyal contoh. Node yang didaftarkan admin belum punya data.
  static const _defaultNodes = [
    (id: 'N1', nama: 'Pojok barat laut, dekat pos jaga', x: 4.0, y: 3.5),
    (id: 'N2', nama: 'Sisi selatan, dekat gerbang', x: 13.5, y: 13.0),
    (id: 'N3', nama: 'Sisi barat, dekat saluran air', x: 3.5, y: 11.5),
    (id: 'N4', nama: 'Sisi timur, dekat bak kontainer', x: 21.0, y: 7.0),
  ];

  // Seberapa kuat tiap sensor bereaksi terhadap bau (kolom `a` di web) dan R0 rujukan (kΩ).
  static const _sensorGain = [0.45, 0.30, 0.55, 0.20, 0.22, 0.25, 0.40, 0.70, 0.65];
  static const _sensorR0 = [9.8, 61.2, 20.4, 6.6, 10.1, 70.3, 9.6, 76.5, 34.8];

  // f = nilai awal, t = nilai saat data contoh dibuat, d = perubahan per menit setelahnya,
  // off = menit sejak node terputus.
  static const _scenarioNames = ['Siang ramai', 'Pagi normal', 'Setelah pengangkutan'];
  static const _scenarios = [
    {
      'N1': (f: .20, t: .22, d: 0.0, off: 0),
      'N2': (f: .30, t: .48, d: .002, off: 0),
      'N3': (f: .28, t: .30, d: 0.0, off: 9),
      'N4': (f: .50, t: .84, d: .001, off: 0),
    },
    {
      'N1': (f: .15, t: .16, d: 0.0, off: 0),
      'N2': (f: .22, t: .24, d: 0.0, off: 0),
      'N3': (f: .20, t: .19, d: 0.0, off: 0),
      'N4': (f: .30, t: .31, d: 0.0, off: 0),
    },
    {
      'N1': (f: .30, t: .18, d: 0.0, off: 0),
      'N2': (f: .55, t: .30, d: -.001, off: 0),
      'N3': (f: .35, t: .22, d: 0.0, off: 0),
      'N4': (f: .82, t: .33, d: -.002, off: 0),
    },
  ];

  static List<_Account> _defaultAccounts() => [
        _Account('pengelola', 'pengelola123', 'pengelola', 'pengelola@contoh.id'),
        _Account('admin', 'admin123', 'admin', 'admin@contoh.id'),
        _Account('warga', 'warga123', 'warga', 'warga@contoh.id'),
      ];

  SharedPreferences? _prefs;
  late int _createdAt;
  late int _scen;
  late List<_Node> _nodes;
  late List<Report> _reports;
  late List<_Account> _accounts;
  late List<SusResponse> _sus;
  late Map<String, int> _deletedBefore;
  String? _username;
  bool _simError = false;

  Future<void> _ensure() async {
    if (_prefs != null) return;
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_dbKey);
    if (raw != null) {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      _createdAt = j['createdAt'] as int;
      _reports = (j['reports'] as List).map((e) => Report.fromJson(e as Map<String, dynamic>)).toList();
      // Data dari versi aplikasi sebelumnya belum menyimpan bagian di bawah ini
      _scen = j['scen'] as int? ?? 0;
      _accounts = (j['accounts'] as List?)?.map((e) => _Account.fromJson(e as Map<String, dynamic>)).toList() ?? _defaultAccounts();
      _sus = ((j['sus'] as List?) ?? []).map((e) => SusResponse.fromJson(e as Map<String, dynamic>)).toList();
      _nodes = (j['nodes'] as List?)?.map((e) => _Node.fromJson(e as Map<String, dynamic>)).toList() ?? _freshNodes(_createdAt);
      _deletedBefore = ((j['deletedBefore'] as Map?) ?? {}).cast<String, int>();
    } else {
      _fresh(0);
      await p.setString(_dbKey, _encode());
    }
    _username = p.getString(_sessionKey);
    _prefs = p;
  }

  Future<void> _save() => _prefs!.setString(_dbKey, _encode());

  static double _round1(double v) => (v * 10).round() / 10;

  static List<_Node> _freshNodes(int t0) => [
        for (var i = 0; i < _defaultNodes.length; i++)
          _Node(
            _defaultNodes[i].id,
            _defaultNodes[i].nama,
            _defaultNodes[i].x,
            _defaultNodes[i].y,
            r0: [for (var j = 0; j < 9; j++) _round1(_sensorR0[j] * (1 + 0.18 * (_h32(i + 1, j + 1, 7) - 0.5)))],
            r0At: t0 - (2 * 24 + i * 3) * 60 * _min,
          ),
      ];

  void _fresh(int scen) {
    final t0 = DateTime.now().millisecondsSinceEpoch ~/ _min * _min;
    _createdAt = t0;
    _scen = scen;
    _nodes = _freshNodes(t0);
    _accounts = _defaultAccounts();
    _sus = [];
    _deletedBefore = {};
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

  String _encode() => jsonEncode({
        'createdAt': _createdAt,
        'scen': _scen,
        'nodes': _nodes.map((n) => n.toJson()).toList(),
        'reports': _reports.map((r) => r.toJson()).toList(),
        'accounts': _accounts.map((a) => a.toJson()).toList(),
        'sus': _sus.map((r) => r.toJson()).toList(),
        'deletedBefore': _deletedBefore,
      });

  // Jeda kecil supaya tampilan memuat (skeleton) ikut teruji.
  Future<T> _delay<T>(T v) => Future.delayed(const Duration(milliseconds: 250), () => v);

  /// Simulasi server mati: semua permintaan data gagal.
  Future<void> _guard() async {
    await _ensure();
    if (_simError) {
      await _delay(null);
      throw const ApiException('Server tidak merespons. Periksa koneksi, lalu coba lagi.', network: true);
    }
  }

  _Account? _account(String? username) {
    for (final a in _accounts) {
      if (a.username == username) return a;
    }
    return null;
  }

  _Node? _node(String id) {
    for (final n in _nodes) {
      if (n.id == id) return n;
    }
    return null;
  }

  User? _currentUser() => _account(_username)?.toUser();

  User _needUser([List<Role>? roles]) {
    final u = _currentUser();
    if (u == null) throw const ApiException('Sesi berakhir. Silakan masuk lagi.', auth: true);
    if (roles != null && !roles.contains(u.role)) throw const ApiException('Anda tidak punya akses untuk tindakan ini.', forbidden: true);
    return u;
  }

  static bool _validEmail(String e) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e);

  static void _throwIfErrors(Map<String, String> errors, String message) {
    if (errors.isNotEmpty) throw ApiException(message, fields: errors);
  }

  Map<String, String> _checkAccount(String u, String e, String password) {
    final errors = <String, String>{};
    if (!RegExp(r'^[a-z0-9._]{3,30}$', caseSensitive: false).hasMatch(u)) {
      errors['username'] = 'Username 3–30 karakter: huruf, angka, titik, atau garis bawah.';
    } else if (_accounts.any((a) => a.username.toLowerCase() == u.toLowerCase())) {
      errors['username'] = 'Username sudah dipakai.';
    }
    if (!_validEmail(e)) {
      errors['email'] = 'Format email belum benar.';
    } else if (_accounts.any((a) => a.email.toLowerCase() == e.toLowerCase())) {
      errors['email'] = 'Email sudah terdaftar.';
    }
    if (password.length < 8) errors['password'] = 'Password minimal 8 karakter.';
    return errors;
  }

  /* ---------- data contoh (MockControls) ---------- */

  @override
  List<String> get scenarios => _scenarioNames;

  @override
  int get scenario => _prefs == null ? 0 : _scen;

  @override
  Future<void> setScenario(int i) async {
    await _ensure();
    final keep = _accounts, sus = _sus;
    _fresh(i);
    _accounts = keep;
    _sus = sus;
    await _save();
  }

  @override
  Future<void> reset() async {
    await _ensure();
    _fresh(0);
    _username = null;
    await _save();
    await _prefs!.remove(_sessionKey);
  }

  @override
  bool get simError => _simError;

  @override
  set simError(bool on) => _simError = on;

  /* ---------- sesi ---------- */

  @override
  Future<User?> restoreSession() async {
    await _ensure();
    return _currentUser();
  }

  @override
  Future<User> login(String username, String password) async {
    await _ensure();
    final a = _account(username.trim());
    await _delay(null);
    if (a == null || a.password != password) throw const ApiException('Username atau password salah.');
    _username = a.username;
    await _prefs!.setString(_sessionKey, a.username);
    return a.toUser();
  }

  @override
  Future<User> register({required String username, required String email, required String password}) async {
    await _guard();
    final u = username.trim(), e = email.trim();
    final errors = _checkAccount(u, e, password);
    await _delay(null);
    _throwIfErrors(errors, 'Data belum valid.');
    _accounts.add(_Account(u, password, 'warga', e));
    _username = u;
    await _save();
    await _prefs!.setString(_sessionKey, u);
    return _currentUser()!;
  }

  @override
  Future<void> logout() async {
    await _ensure();
    _username = null;
    await _prefs!.remove(_sessionKey);
  }

  @override
  Future<void> changePassword(String oldPassword, String newPassword) async {
    await _guard();
    final acc = _account(_needUser().username)!;
    final errors = <String, String>{};
    if (acc.password != oldPassword) errors['old'] = 'Password lama tidak cocok.';
    if (newPassword.length < 8) {
      errors['new'] = 'Password baru minimal 8 karakter.';
    } else if (newPassword == oldPassword) {
      errors['new'] = 'Password baru harus berbeda dari password lama.';
    }
    await _delay(null);
    _throwIfErrors(errors, 'Password belum diganti.');
    acc.password = newPassword;
    await _save();
  }

  @override
  Future<User> updateEmail(String email) async {
    await _guard();
    final acc = _account(_needUser().username)!;
    final e = email.trim();
    String? msg;
    if (!_validEmail(e)) {
      msg = 'Format email belum benar.';
    } else if (_accounts.any((a) => a != acc && a.email.toLowerCase() == e.toLowerCase())) {
      msg = 'Email sudah dipakai akun lain.';
    }
    await _delay(null);
    if (msg != null) throw ApiException(msg, fields: {'email': msg});
    acc.email = e;
    await _save();
    return acc.toUser();
  }

  /* ---------- status dan pembacaan ---------- */

  @override
  Future<TpsStatus> getStatus() async {
    await _guard();
    final nodes = [for (final n in _nodes) _nodeStatus(n)];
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
    await _guard();
    if (_node(nodeId) == null) throw ApiException('Node $nodeId tidak ditemukan.');
    if (!to.isAfter(from)) throw const ApiException('Waktu akhir harus setelah waktu awal.');
    if (to.difference(from).inMilliseconds > _maxRangeMs + _min) throw const ApiException('Rentang maksimal 7 hari.');
    final ni = _signalIndex(nodeId);
    if (ni < 0) return _delay(<Reading>[]);
    final kl = math.min(_lastMinute(ni), to.millisecondsSinceEpoch ~/ _min);
    final k0 = math.max(_firstMinute(ni), (from.millisecondsSinceEpoch / _min).ceil());
    return _delay([for (var k = k0; k <= kl; k++) _reading(ni, k)]);
  }

  @override
  Future<CsvFile> exportCsv(String nodeId, DateTime from, DateTime to) async {
    final rows = await getReadings(nodeId, from, to);
    _needUser([Role.pengelola, Role.admin]);
    const lv = ['rendah', 'sedang', 'tinggi'];
    final head = ['waktu', 'node', for (final s in sensors) s.key, 'suhu', 'kelembapan', 'tingkat_bau'];
    final lines = [
      for (final r in rows)
        [r.t.toUtc().toIso8601String(), nodeId, for (final v in r.rel) v.toStringAsFixed(3), r.suhu.toStringAsFixed(1), r.rh.toStringAsFixed(0), lv[r.level]].join(','),
    ];
    String stamp(DateTime d) =>
        '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}-${d.hour.toString().padLeft(2, '0')}${d.minute.toString().padLeft(2, '0')}';
    return CsvFile('histori_${nodeId}_${stamp(from)}_${stamp(to)}.csv', '${head.join(',')}\n${lines.join('\n')}\n', rows.length);
  }

  @override
  Future<void> deleteReadings(String id) async {
    await _guard();
    _needUser([Role.admin]);
    _deletedBefore[id] = DateTime.now().millisecondsSinceEpoch;
    await _save();
    await _delay(null);
  }

  @override
  Future<List<AppNotification>> getNotifications({int hours = 6}) async {
    await _guard();
    _needUser();
    // FR-10: Tinggi 3x berturut-turut (tidak diulang 30 menit) atau node berhenti mengirim data
    final out = <AppNotification>[];
    final span = hours * 60;
    final now = DateTime.now().millisecondsSinceEpoch;
    DateTime at(int k) => DateTime.fromMillisecondsSinceEpoch(k * _min);
    // UC-03: sebagian pengiriman gagal lalu dicoba ulang 1 menit kemudian
    AppNotification make(int ni, int k, int salt, {required String id, required String node, required int? level, required String jenis, required String pesan}) {
      final retry = _h32(ni + 1, k, salt) < 0.15;
      return AppNotification(
        id: id,
        node: node,
        level: level,
        t: at(k),
        jenis: jenis,
        pesan: pesan,
        attempts: retry ? 2 : 1,
        failedAt: retry ? at(k) : null,
        sentAt: retry ? at(k + 1) : at(k),
      );
    }

    for (final n in _nodes) {
      final ni = _signalIndex(n.id);
      if (ni < 0) continue;
      final kl = _lastMinute(ni), kf = _firstMinute(ni);
      var run = 0, last = -1 << 52;
      for (var k = math.max(kf, kl - span); k <= kl; k++) {
        final t = k * _min;
        run = _lvOf(_intensity(ni, k)) == 2 ? run + 1 : 0;
        if (run >= 3 && t - last >= 30 * _min) {
          out.add(make(ni, k, 5, id: '${n.id}-t-$k', node: n.id, level: 2, jenis: 'tinggi', pesan: '${n.id} berstatus Tinggi 3 kali berturut-turut'));
          last = t;
        }
      }
      if (kl >= kf && now - kl * _min > _offlineMs) {
        out.add(make(ni, kl + 3, 6, id: '${n.id}-o-$kl', node: n.id, level: null, jenis: 'offline', pesan: '${n.id} tidak mengirim data sejak ${_hhmm(at(kl))}'));
      }
    }
    out.sort((a, b) => b.t.compareTo(a.t));
    return _delay(out);
  }

  /* ---------- laporan ---------- */

  int? _sensorLevelAt(String? id, DateTime t) {
    if (id == null) return null;
    final ni = _signalIndex(id);
    final k = t.millisecondsSinceEpoch ~/ _min;
    if (ni < 0 || k > _lastMinute(ni) || k < _firstMinute(ni)) return null;
    return _lvOf(_intensity(ni, k));
  }

  @override
  Future<List<Report>> getReports() async {
    await _guard();
    final u = _needUser();
    var list = [..._reports]..sort((a, b) => b.t.compareTo(a.t));
    if (u.role == Role.warga) list = list.where((r) => r.pelapor == u.username).toList();
    return _delay([for (final r in list) r.copyWith(sensorLevel: _sensorLevelAt(r.node, r.t))]);
  }

  @override
  Future<Report> createReport({required int felt, String? node, required String text, String? photo}) async {
    await _guard();
    final u = _needUser([Role.warga]);
    final errors = <String, String>{};
    if (felt < 0 || felt > 2) errors['felt'] = 'Pilih salah satu tingkat bau.';
    if (text.trim().length < 10) errors['text'] = 'Tulis minimal 10 karakter.';
    await _delay(null);
    _throwIfErrors(errors, 'Laporan belum lengkap.');
    final id = _reports.fold(141, (m, r) => math.max(m, r.id)) + 1;
    final rep = Report(id: id, t: DateTime.now(), node: node, felt: felt, text: text.trim(), status: ReportStatus.baru, by: null, pelapor: u.username, photo: photo);
    _reports.add(rep);
    await _save();
    return rep;
  }

  @override
  Future<Report> updateReport(int id, ReportStatus status) async {
    await _guard();
    final u = _needUser([Role.pengelola, Role.admin]);
    final i = _reports.indexWhere((r) => r.id == id);
    if (i < 0) throw const ApiException('Laporan tidak ditemukan.');
    final rep = status == ReportStatus.baru ? _reports[i].copyWith(status: status, clearBy: true) : _reports[i].copyWith(status: status, by: u.username);
    _reports[i] = rep;
    await _save();
    return _delay(rep);
  }

  /* ---------- kuesioner SUS ---------- */

  @override
  Future<SusResponse> submitSus({required String kode, required String peran, required String platform, required List<int> answers}) async {
    await _guard();
    final u = _needUser();
    final errors = <String, String>{};
    if (kode.trim().isEmpty) errors['kode'] = 'Isi nama atau kode partisipan.';
    if (peran.isEmpty) errors['peran'] = 'Pilih peran saat pengujian.';
    if (answers.length != 10 || answers.any((v) => v < 1 || v > 5)) errors['answers'] = 'Jawab kesepuluh pernyataan.';
    await _delay(null);
    _throwIfErrors(errors, 'Kuesioner belum lengkap.');
    final rec = SusResponse(
      id: _sus.fold(0, (m, r) => math.max(m, r.id)) + 1,
      t: DateTime.now(),
      kode: kode.trim(),
      peran: peran,
      platform: platform,
      answers: [...answers],
      score: susScore(answers),
      by: u.username,
    );
    _sus.add(rec);
    await _save();
    return rec;
  }

  @override
  Future<List<SusResponse>> getSusResponses() async {
    await _guard();
    _needUser([Role.admin]);
    return _delay([..._sus]..sort((a, b) => a.t.compareTo(b.t)));
  }

  @override
  Future<void> deleteSus(int id) async {
    await _guard();
    _needUser([Role.admin]);
    _sus.removeWhere((r) => r.id == id);
    await _save();
    await _delay(null);
  }

  /* ---------- node ---------- */

  @override
  Future<List<NodeInfo>> getNodes() async {
    await _guard();
    return _delay([
      for (final n in _nodes)
        NodeInfo(
          id: n.id,
          nama: n.nama,
          x: n.x,
          y: n.y,
          r0: n.r0 == null ? null : [...n.r0!],
          r0At: n.r0At == null ? null : DateTime.fromMillisecondsSinceEpoch(n.r0At!),
          hasSignal: _signalIndex(n.id) >= 0,
        ),
    ]);
  }

  @override
  Future<void> addNode({required String id, required String nama, required double x, required double y}) async {
    await _guard();
    _needUser([Role.admin]);
    final i = id.trim().toUpperCase(), n = nama.trim();
    final errors = <String, String>{};
    if (!RegExp(r'^N\d{1,3}$').hasMatch(i)) {
      errors['id'] = 'ID node berformat N diikuti angka, misalnya N5.';
    } else if (_node(i) != null) {
      errors['id'] = 'ID $i sudah dipakai.';
    }
    if (n.length < 3) errors['nama'] = 'Tulis lokasi node minimal 3 karakter.';
    if (!(x >= 0 && x <= 26)) errors['x'] = 'Posisi x antara 0 dan 26 m.';
    if (!(y >= 0 && y <= 15)) errors['y'] = 'Posisi y antara 0 dan 15 m.';
    await _delay(null);
    _throwIfErrors(errors, 'Data node belum valid.');
    _nodes.add(_Node(i, n, x, y));
    await _save();
  }

  @override
  Future<void> updateNode(String id, String nama) async {
    await _guard();
    _needUser([Role.admin]);
    final n = _node(id);
    if (n == null) throw const ApiException('Node tidak ditemukan.');
    const msg = 'Tulis lokasi node minimal 3 karakter.';
    await _delay(null);
    if (nama.trim().length < 3) throw const ApiException(msg, fields: {'nama': msg});
    n.nama = nama.trim();
    await _save();
  }

  @override
  Future<void> deleteNode(String id) async {
    await _guard();
    _needUser([Role.admin]);
    await _delay(null);
    if (_nodes.length <= 1) throw const ApiException('Minimal harus ada satu node.');
    _nodes.removeWhere((n) => n.id == id);
    await _save();
  }

  @override
  Future<void> saveNodePositions(List<({String id, double x, double y})> list) async {
    await _guard();
    _needUser([Role.admin]);
    for (final p in list) {
      final n = _node(p.id);
      if (n != null) {
        n.x = p.x;
        n.y = p.y;
      }
    }
    await _save();
    await _delay(null);
  }

  @override
  Future<void> measureR0(String id) async {
    await _guard();
    _needUser([Role.admin]);
    final n = _node(id);
    if (n == null) throw const ApiException('Node tidak ditemukan.');
    final now = DateTime.now().millisecondsSinceEpoch;
    final seed = now % 100000;
    n.r0 = [for (var j = 0; j < 9; j++) _round1(_sensorR0[j] * (1 + 0.18 * (_h32(seed, j + 1, 3) - 0.5)))];
    n.r0At = now;
    await _save();
    await _delay(null);
  }

  /* ---------- akun ---------- */

  @override
  Future<List<User>> getAccounts() async {
    await _guard();
    _needUser([Role.admin]);
    return _delay([for (final a in _accounts) a.toUser()]);
  }

  @override
  Future<void> addAccount({required String username, required String email, required String password, required Role role}) async {
    await _guard();
    _needUser([Role.admin]);
    final u = username.trim(), e = email.trim();
    final errors = _checkAccount(u, e, password);
    await _delay(null);
    _throwIfErrors(errors, 'Data akun belum valid.');
    _accounts.add(_Account(u, password, role.name, e));
    await _save();
  }

  @override
  Future<void> deleteAccount(String username) async {
    await _guard();
    final me = _needUser([Role.admin]);
    await _delay(null);
    if (username == me.username) throw const ApiException('Akun yang sedang dipakai tidak bisa dihapus.');
    _accounts.removeWhere((a) => a.username == username);
    await _save();
  }

  /* ---------- sinyal sensor contoh ---------- */

  static const _ramp = 25, _blend = 60;

  static int _signalIndex(String id) => _defaultNodes.indexWhere((n) => n.id == id);

  NodeStatus _nodeStatus(_Node n) {
    final ni = _signalIndex(n.id);
    if (ni < 0) {
      return NodeStatus(id: n.id, nama: n.nama, x: n.x, y: n.y, active: false, noData: true, level: null, lastT: null, trend: Trend.stabil, suhu: null, rh: null);
    }
    final kl = _lastMinute(ni), kf = _firstMinute(ni);
    final hasData = kl >= kf;
    final lastT = kl * _min;
    final r = hasData ? _reading(ni, kl) : null;
    return NodeStatus(
      id: n.id,
      nama: n.nama,
      x: n.x,
      y: n.y,
      active: hasData && DateTime.now().millisecondsSinceEpoch - lastT <= _offlineMs,
      noData: !hasData,
      level: r?.level,
      lastT: hasData ? DateTime.fromMillisecondsSinceEpoch(lastT) : null,
      trend: hasData ? _trendOf([for (var k = math.max(kf, kl - 14); k <= kl; k++) _lvOf(_intensity(ni, k))]) : Trend.stabil,
      suhu: r?.suhu,
      rh: r?.rh,
    );
  }

  ({double f, double t, double d, int off}) _cfg(int ni) => _scenarios[_scen][_defaultNodes[ni].id]!;

  int _lastMinute(int ni) {
    final off = _cfg(ni).off;
    if (off > 0) return _createdAt ~/ _min - off;
    return DateTime.now().millisecondsSinceEpoch ~/ _min;
  }

  /// Menit pertama yang masih ada setelah admin menghapus histori.
  int _firstMinute(int ni) {
    final del = _deletedBefore[_defaultNodes[ni].id];
    return del == null ? -(1 << 52) : del ~/ _min + 1;
  }

  double _intensity(int ni, int k) {
    final c = _cfg(ni);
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

/// Node di data contoh.
class _Node {
  _Node(this.id, this.nama, this.x, this.y, {this.r0, this.r0At});
  final String id;
  String nama;
  double x, y;
  List<double>? r0;
  int? r0At;

  Map<String, dynamic> toJson() => {'id': id, 'nama': nama, 'x': x, 'y': y, 'r0': r0, 'r0At': r0At};

  factory _Node.fromJson(Map<String, dynamic> j) => _Node(
        j['id'] as String,
        j['nama'] as String,
        (j['x'] as num).toDouble(),
        (j['y'] as num).toDouble(),
        r0: (j['r0'] as List?)?.map((e) => (e as num).toDouble()).toList(),
        r0At: j['r0At'] as int?,
      );
}

/// Akun di data contoh. Password disimpan apa adanya karena hanya untuk mockup;
/// backend sungguhan menyimpan hash (proposal, aspek keamanan).
class _Account {
  _Account(this.username, this.password, this.role, this.email);
  final String username;
  String password;
  final String role;
  String email;

  User toUser() => User(username: username, role: Role.parse(role), email: email);

  Map<String, dynamic> toJson() => {'username': username, 'password': password, 'role': role, 'email': email};

  factory _Account.fromJson(Map<String, dynamic> j) => _Account(j['username'] as String, j['password'] as String, j['role'] as String, j['email'] as String);
}
