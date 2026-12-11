import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_tps/data/http_api.dart';
import 'package:smart_tps/data/models.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  http.Response json(Object body, [int code = 200]) => http.Response(jsonEncode(body), code);

  test('login menyimpan token dan memakainya di permintaan berikutnya', () async {
    final client = MockClient((req) async {
      if (req.url.path == '/api/auth/login') return json({'token': 'abc', 'username': 'p', 'role': 'Pengelola'});
      expect(req.headers['Authorization'], 'Token abc');
      if (req.url.path == '/api/auth/profile') return json({'username': 'p', 'role': 'Pengelola', 'email': 'p@x.id'});
      return json({
        'level': null, 'counts': [0, 0, 0], 'offline': 1, 'worst': [], 'updatedAt': 1000,
        'nodes': [
          {'id': 'N1', 'nama': 'Gerbang', 'x': 2, 'y': 3.5, 'active': false, 'noData': true, 'level': null, 'lastT': null, 'trend': 'stabil', 'suhu': null, 'rh': null},
        ],
      });
    });
    final api = HttpApi(client: client, base: 'https://contoh.test');
    expect((await api.login('p', 'rahasia123')).role, Role.pengelola);
    expect((await api.getStatus()).nodes.single.x, 2.0);
    // Sesi tersimpan dipakai lagi setelah aplikasi dibuka ulang.
    expect((await HttpApi(client: client, base: 'https://contoh.test').restoreSession())?.username, 'p');
  });

  test('error server menjadi ApiException; foto diberi alamat server', () async {
    final api = HttpApi(
      base: 'https://contoh.test',
      client: MockClient((req) async => req.method == 'POST'
          ? json({'detail': 'Data belum valid.', 'fields': {'text': 'Terlalu pendek.'}}, 400)
          : json([
              {'id': 1, 't': 1000, 'node': null, 'felt': 2, 'text': 'bau', 'status': 'baru', 'by': null, 'pelapor': 'w', 'photo': '/media/a.jpg', 'sensorLevel': 1},
            ])),
    );
    await expectLater(
      api.createReport(felt: 1, text: 'x'),
      throwsA(isA<ApiException>().having((e) => e.fields['text'], 'fields', 'Terlalu pendek.')),
    );
    final r = (await api.getReports()).single;
    expect(r.photo, 'https://contoh.test/media/a.jpg');
    expect(r.sensorLevel, 1);
  });

  test('server mati ditandai network', () async {
    final api = HttpApi(client: MockClient((_) async => throw http.ClientException('putus')));
    await expectLater(api.getNodes(), throwsA(isA<ApiException>().having((e) => e.network, 'network', isTrue)));
  });
}
