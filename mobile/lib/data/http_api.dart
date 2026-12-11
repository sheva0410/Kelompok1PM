import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'models.dart';

/// Alamat backend. Ganti saat build: --dart-define=API_URL=https://alamat.lain
const apiUrl = String.fromEnvironment('API_URL', defaultValue: 'https://smarttps.duckdns.org');

/// Klien backend Django (web/backend/monitor/api.py), padanan web/frontend/js/api.js.
class HttpApi implements SmartTpsApi {
  HttpApi({http.Client? client, this.base = apiUrl}) : _client = client ?? http.Client();

  final http.Client _client;
  final String base;

  static const _key = 'smarttps_http_session';
  String? _token;

  /* ---------- permintaan ---------- */

  Future<String> _send(String method, String path, {Object? body, Map<String, String>? query}) async {
    var uri = Uri.parse('$base$path');
    if (query != null) uri = uri.replace(queryParameters: query);
    final req = http.Request(method, uri)..headers['Accept'] = '*/*';
    if (_token != null) req.headers['Authorization'] = 'Token $_token';
    if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(body);
    }
    final http.Response res;
    try {
      res = await http.Response.fromStream(await _client.send(req)).timeout(const Duration(seconds: 30));
    } on Exception {
      throw const ApiException('Server tidak merespons. Periksa koneksi, lalu coba lagi.', network: true);
    }
    final text = utf8.decode(res.bodyBytes, allowMalformed: true);
    if (res.statusCode >= 200 && res.statusCode < 300) return text;

    Object? data;
    try {
      data = jsonDecode(text);
    } on FormatException {
      data = null;
    }
    final map = data is Map ? data : const {};
    final fields = map['fields'];
    if (res.statusCode == 401) await _clear();
    throw ApiException(
      map['detail'] as String? ?? 'Permintaan gagal (${res.statusCode}).',
      auth: res.statusCode == 401,
      forbidden: res.statusCode == 403,
      fields: fields is Map ? {for (final e in fields.entries) '${e.key}': '${e.value}'} : const {},
    );
  }

  Future<dynamic> _json(String method, String path, {Object? body, Map<String, String>? query}) async {
    final text = await _send(method, path, body: body, query: query);
    if (text.isEmpty) return null;
    try {
      return jsonDecode(text);
    } on FormatException {
      throw const ApiException('Jawaban server tidak dikenali.');
    }
  }

  Future<List<Map<String, dynamic>>> _list(String path, [Map<String, String>? query]) async =>
      (await _json('GET', path, query: query) as List).cast<Map<String, dynamic>>();

  String _id(String s) => Uri.encodeComponent(s);

  static DateTime _time(Object ms) => DateTime.fromMillisecondsSinceEpoch((ms as num).toInt());
  static DateTime? _timeOrNull(Object? ms) => ms == null ? null : _time(ms);
  static double? _double(Object? v) => (v as num?)?.toDouble();

  /* ---------- sesi ---------- */

  Future<void> _save(User u) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode({'token': _token, 'username': u.username, 'role': u.role.name, 'email': u.email}));
  }

  Future<void> _clear() async {
    _token = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }

  User _user(Map<String, dynamic> j) =>
      User(username: j['username'] as String, role: Role.parse(j['role'] as String), email: j['email'] as String? ?? '');

  Future<User> _profile() async {
    final u = _user(await _json('GET', '/api/auth/profile') as Map<String, dynamic>);
    await _save(u);
    return u;
  }

  @override
  Future<User?> restoreSession() async {
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    if (raw == null) return null;
    final saved = jsonDecode(raw) as Map<String, dynamic>;
    _token = saved['token'] as String?;
    try {
      return await _profile();
    } on ApiException catch (e) {
      // Server tidak terjangkau: tetap masuk dengan data tersimpan, halaman menampilkan "Coba lagi".
      return e.auth ? null : _user(saved);
    }
  }

  @override
  Future<User> login(String username, String password) async {
    _token = null;
    final r = await _json('POST', '/api/auth/login', body: {'username': username.trim(), 'password': password}) as Map<String, dynamic>;
    _token = r['token'] as String;
    return _profile();
  }

  @override
  Future<User> register({required String username, required String email, required String password}) async {
    _token = null;
    await _json('POST', '/api/auth/register', body: {'username': username.trim(), 'email': email.trim(), 'password': password});
    return login(username, password);
  }

  @override
  Future<void> logout() async {
    try {
      if (_token != null) await _send('POST', '/api/auth/logout');
    } on ApiException {
      // Tetap keluar di HP walaupun server tidak bisa dihubungi.
    }
    await _clear();
  }

  @override
  Future<void> changePassword(String oldPassword, String newPassword) =>
      _json('PUT', '/api/auth/password', body: {'old': oldPassword, 'new': newPassword});

  @override
  Future<User> updateEmail(String email) async {
    await _json('PUT', '/api/auth/profile', body: {'email': email.trim()});
    return _profile();
  }

  /* ---------- status, riwayat, notifikasi ---------- */

  @override
  Future<TpsStatus> getStatus() async {
    final j = await _json('GET', '/api/status') as Map<String, dynamic>;
    return TpsStatus(
      level: j['level'] as int?,
      counts: (j['counts'] as List).cast<int>(),
      offline: j['offline'] as int,
      worst: (j['worst'] as List).cast<String>(),
      updatedAt: _time(j['updatedAt'] as Object),
      nodes: [
        for (final n in (j['nodes'] as List).cast<Map<String, dynamic>>())
          NodeStatus(
            id: n['id'] as String,
            nama: n['nama'] as String,
            x: _double(n['x']) ?? 0,
            y: _double(n['y']) ?? 0,
            active: n['active'] as bool,
            noData: n['noData'] as bool,
            level: n['level'] as int?,
            lastT: _timeOrNull(n['lastT']),
            trend: Trend.values.byName(n['trend'] as String),
            suhu: _double(n['suhu']),
            rh: _double(n['rh']),
          ),
      ],
    );
  }

  @override
  Future<List<Reading>> getReadings(String nodeId, DateTime from, DateTime to) async {
    final rows = await _list('/api/nodes/${_id(nodeId)}/readings', {'from': '${from.millisecondsSinceEpoch}', 'to': '${to.millisecondsSinceEpoch}'});
    return [
      for (final r in rows)
        Reading(
          t: _time(r['t'] as Object),
          level: r['level'] as int,
          rel: [for (final v in r['rel'] as List) _double(v) ?? 0],
          suhu: _double(r['suhu'])!,
          rh: _double(r['rh'])!,
        ),
    ];
  }

  @override
  Future<List<AppNotification>> getNotifications({int hours = 6}) async => [
        for (final n in await _list('/api/notifications', {'hours': '$hours'}))
          AppNotification(
            id: n['id'] as String,
            node: n['node'] as String,
            level: n['level'] as int?,
            t: _time(n['t'] as Object),
            jenis: n['jenis'] as String,
            pesan: n['pesan'] as String,
            kanal: n['kanal'] as String,
          ),
      ];

  /* ---------- laporan ---------- */

  Report _report(Map<String, dynamic> j) =>
      Report.fromJson({...j, 'photo': j['photo'] == null ? null : '$base${j['photo']}'});

  @override
  Future<List<Report>> getReports() async => [for (final r in await _list('/api/reports')) _report(r)];

  @override
  Future<Report> createReport({required int felt, String? node, required String text, String? photo}) async {
    String? dataUrl;
    if (photo != null) {
      final bytes = await File(photo).readAsBytes();
      final type = bytes.isNotEmpty && bytes.first == 0x89 ? 'png' : 'jpeg';
      dataUrl = 'data:image/$type;base64,${base64Encode(bytes)}';
    }
    return _report(await _json('POST', '/api/reports', body: {'felt': felt, 'node': node, 'text': text, 'photo': dataUrl}) as Map<String, dynamic>);
  }

  @override
  Future<Report> updateReport(int id, ReportStatus status) async =>
      _report(await _json('PATCH', '/api/reports/$id', body: {'status': status.name}) as Map<String, dynamic>);

  /* ---------- SUS ---------- */

  @override
  Future<SusResponse> submitSus({required String kode, required String peran, required String platform, required List<int> answers}) async =>
      SusResponse.fromJson(await _json('POST', '/api/sus', body: {'kode': kode, 'peran': peran, 'platform': platform, 'answers': answers}) as Map<String, dynamic>);

  @override
  Future<List<SusResponse>> getSusResponses() async {
    final list = [for (final r in await _list('/api/sus')) SusResponse.fromJson(r)];
    return list..sort((a, b) => a.id.compareTo(b.id));
  }

  @override
  Future<void> deleteSus(int id) => _json('DELETE', '/api/sus/$id');

  /* ---------- node ---------- */

  @override
  Future<List<NodeInfo>> getNodes() async => [
        for (final n in await _list('/api/nodes'))
          NodeInfo(
            id: n['id'] as String,
            nama: n['nama'] as String,
            x: _double(n['x']) ?? 0,
            y: _double(n['y']) ?? 0,
            r0: (n['r0'] as List?)?.map((v) => (v as num).toDouble()).toList(),
            r0At: _timeOrNull(n['r0At']),
            hasSignal: n['hasSignal'] as bool,
          ),
      ];

  @override
  Future<void> addNode({required String id, required String nama, required double x, required double y}) =>
      // NaN (isian kosong) tidak bisa dikirim sebagai JSON; null membuat server membalas error per kolom.
      _json('POST', '/api/nodes', body: {'id': id, 'nama': nama, 'x': x.isFinite ? x : null, 'y': y.isFinite ? y : null});

  @override
  Future<void> updateNode(String id, String nama) => _json('PUT', '/api/nodes/${_id(id)}', body: {'nama': nama});

  @override
  Future<void> deleteNode(String id) => _json('DELETE', '/api/nodes/${_id(id)}');

  @override
  Future<void> saveNodePositions(List<({String id, double x, double y})> list) =>
      Future.wait([for (final p in list) _json('PUT', '/api/nodes/${_id(p.id)}', body: {'x': p.x, 'y': p.y})]);

  @override
  Future<void> saveR0(String id, List<double> values) => _json('PUT', '/api/nodes/${_id(id)}/r0', body: {'r0': values});

  @override
  Future<void> deleteReadings(String id) => _json('DELETE', '/api/nodes/${_id(id)}/readings');

  @override
  Future<CsvFile> exportCsv(String nodeId, DateTime from, DateTime to) async {
    final text = await _send('GET', '/api/export', query: {'node': nodeId, 'from': from.toUtc().toIso8601String(), 'to': to.toUtc().toIso8601String()});
    String two(int v) => '$v'.padLeft(2, '0');
    String stamp(DateTime d) => '${d.year}${two(d.month)}${two(d.day)}-${two(d.hour)}${two(d.minute)}';
    final lines = const LineSplitter().convert(text).where((l) => l.isNotEmpty).length;
    return CsvFile('histori_${nodeId}_${stamp(from)}_${stamp(to)}.csv', text, lines > 0 ? lines - 1 : 0);
  }

  /* ---------- akun ---------- */

  @override
  Future<List<User>> getAccounts() async => [for (final a in await _list('/api/accounts')) _user(a)];

  @override
  Future<void> addAccount({required String username, required String email, required String password, required Role role}) =>
      _json('POST', '/api/accounts', body: {
        'username': username.trim(),
        'email': email.trim(),
        'password': password,
        // Backend memakai 'Warga', 'Pengelola', 'Admin'.
        'role': '${role.name[0].toUpperCase()}${role.name.substring(1)}',
      });

  @override
  Future<void> deleteAccount(String username) => _json('DELETE', '/api/accounts/${_id(username)}');
}
