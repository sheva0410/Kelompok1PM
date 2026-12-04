/// Bentuk data yang dipakai aplikasi. Nama field mengikuti frontend web
/// (web/frontend/js/mock-api.js). Saat tersambung ke backend Naufal, ubah
/// `fromJson` di sini supaya cocok dengan nama field dari API.
library;

/// Nama tingkat bau. Kode 0, 1, 2 sama dengan kolom `level` di backend.
const levelNames = ['Rendah', 'Sedang', 'Tinggi'];

enum Role {
  warga('Warga'),
  pengelola('Pengelola TPS'),
  admin('Administrator');

  const Role(this.label);
  final String label;

  static Role parse(String s) => Role.values.firstWhere((r) => r.name == s.toLowerCase(), orElse: () => Role.warga);
}

class User {
  const User({required this.username, required this.role, required this.email});
  final String username;
  final Role role;
  final String email;
}

enum Trend { naik, stabil, turun }

/// Kondisi terkini satu node.
class NodeStatus {
  const NodeStatus({
    required this.id,
    required this.nama,
    required this.x,
    required this.y,
    required this.active,
    required this.noData,
    required this.level,
    required this.lastT,
    required this.trend,
    required this.suhu,
    required this.rh,
  });

  final String id;
  final String nama;

  /// Posisi pada denah dalam meter (TPS 26 × 15 m).
  final double x, y;
  final bool active;
  final bool noData;

  /// 0 Rendah, 1 Sedang, 2 Tinggi. `null` bila belum ada data.
  final int? level;
  final DateTime? lastT;
  final Trend trend;
  final double? suhu;
  final double? rh;

  String get levelName => noData ? 'Belum ada data' : (!active || level == null ? 'Tidak aktif' : levelNames[level!]);

  NodeStatus copyWith({double? x, double? y, String? nama}) => NodeStatus(
        id: id,
        nama: nama ?? this.nama,
        x: x ?? this.x,
        y: y ?? this.y,
        active: active,
        noData: noData,
        level: level,
        lastT: lastT,
        trend: trend,
        suhu: suhu,
        rh: rh,
      );
}

/// Status TPS gabungan (GET /api/status).
class TpsStatus {
  const TpsStatus({
    required this.level,
    required this.counts,
    required this.offline,
    required this.worst,
    required this.nodes,
    required this.updatedAt,
  });

  /// Tingkat tertinggi di antara node aktif (FR-06). `null` bila tidak ada node aktif.
  final int? level;

  /// Jumlah node aktif per tingkat: [rendah, sedang, tinggi].
  final List<int> counts;
  final int offline;

  /// ID node dengan tingkat tertinggi.
  final List<String> worst;
  final List<NodeStatus> nodes;
  final DateTime updatedAt;

  NodeStatus? node(String id) {
    for (final n in nodes) {
      if (n.id == id) return n;
    }
    return null;
  }
}

class SensorInfo {
  const SensorInfo(this.key, this.name, this.gas);
  final String key, name, gas;
}

const sensors = [
  SensorInfo('mq2', 'MQ-2', 'LPG, asap'),
  SensorInfo('mq3', 'MQ-3', 'Alkohol'),
  SensorInfo('mq4', 'MQ-4', 'Metana (CH₄)'),
  SensorInfo('mq5', 'MQ-5', 'LPG, gas alam'),
  SensorInfo('mq6', 'MQ-6', 'LPG, butana'),
  SensorInfo('mq8', 'MQ-8', 'Hidrogen (H₂)'),
  SensorInfo('mq9', 'MQ-9', 'CO'),
  SensorInfo('mq135', 'MQ-135', 'NH₃, CO₂'),
  SensorInfo('mq136', 'MQ-136', 'H₂S'),
];

/// Satu pembacaan sensor (GET /api/nodes/{id}/readings).
class Reading {
  const Reading({required this.t, required this.level, required this.rel, required this.suhu, required this.rh});
  final DateTime t;
  final int level;

  /// Sembilan nilai Rs/R0, urutan sama dengan [sensors].
  final List<double> rel;
  final double suhu;
  final double rh;
}

enum ReportStatus {
  baru('Baru'),
  diproses('Diproses'),
  selesai('Selesai');

  const ReportStatus(this.label);
  final String label;
}

/// Tingkat bau yang dirasakan warga, kode sama dengan [levelNames].
const feltNames = ['Sedikit bau', 'Cukup bau', 'Sangat menyengat'];

/// Laporan bau dari warga (GET /api/reports).
class Report {
  const Report({
    required this.id,
    required this.t,
    required this.node,
    required this.felt,
    required this.text,
    required this.status,
    required this.by,
    required this.pelapor,
    this.photo,
    this.sensorLevel,
  });

  final int id;
  final DateTime t;
  final String? node;
  final int felt;
  final String text;
  final ReportStatus status;
  final String? by;
  final String pelapor;

  /// Foto opsional. Di data contoh berisi path file di HP; dari backend nanti berisi URL.
  final String? photo;

  /// Tingkat bau menurut sensor di titik itu saat laporan dikirim ("Sensor saat itu" di web).
  /// Dihitung server, tidak disimpan.
  final int? sensorLevel;

  Report copyWith({ReportStatus? status, String? by, bool clearBy = false, int? sensorLevel}) => Report(
        id: id,
        t: t,
        node: node,
        felt: felt,
        text: text,
        status: status ?? this.status,
        by: clearBy ? null : (by ?? this.by),
        pelapor: pelapor,
        photo: photo,
        sensorLevel: sensorLevel ?? this.sensorLevel,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        't': t.millisecondsSinceEpoch,
        'node': node,
        'felt': felt,
        'text': text,
        'status': status.name,
        'by': by,
        'pelapor': pelapor,
        'photo': photo,
      };

  factory Report.fromJson(Map<String, dynamic> j) => Report(
        id: j['id'] as int,
        t: DateTime.fromMillisecondsSinceEpoch(j['t'] as int),
        node: j['node'] as String?,
        felt: j['felt'] as int,
        text: j['text'] as String,
        status: ReportStatus.values.byName(j['status'] as String),
        by: j['by'] as String?,
        pelapor: j['pelapor'] as String,
        photo: j['photo'] as String?,
      );
}

/// Pernyataan kuesioner SUS (Lampiran E, adaptasi Sharfina dan Santoso, 2016). Sama dengan web.
const susItems = [
  'Saya berpikir akan menggunakan sistem ini lagi.',
  'Saya merasa sistem ini rumit untuk digunakan.',
  'Saya merasa sistem ini mudah untuk digunakan.',
  'Saya membutuhkan bantuan dari orang lain atau teknisi dalam menggunakan sistem ini.',
  'Saya merasa fitur-fitur sistem ini berjalan dengan semestinya.',
  'Saya merasa ada banyak hal yang tidak konsisten (tidak serasi) pada sistem ini.',
  'Saya merasa orang lain akan memahami cara menggunakan sistem ini dengan cepat.',
  'Saya merasa sistem ini membingungkan.',
  'Saya merasa tidak ada hambatan dalam menggunakan sistem ini.',
  'Saya perlu membiasakan diri terlebih dahulu sebelum menggunakan sistem ini.',
];

const susRoles = ['Pengelola TPS', 'Petugas dinas', 'Warga sekitar TPS', 'Pekerja / pemulung TPS', 'Lainnya'];
const susPlatforms = ['Aplikasi mobile', 'Dashboard web', 'Keduanya'];

/// Target skor SUS (NFR-06).
const susTarget = 68;

/// Lampiran F: butir ganjil (skor − 1), butir genap (5 − skor), jumlah × 2,5. Hasil 0–100.
double susScore(List<int> answers) {
  var sum = 0;
  for (var i = 0; i < 10; i++) {
    sum += i.isEven ? answers[i] - 1 : 5 - answers[i];
  }
  return sum * 2.5;
}

/// Riwayat notifikasi (tinggi 3x berturut-turut atau node tidak aktif).
class AppNotification {
  const AppNotification({
    required this.id,
    required this.node,
    required this.level,
    required this.t,
    required this.jenis,
    required this.pesan,
    this.kanal = 'n8n',
    this.attempts = 1,
    this.sentAt,
    this.failedAt,
  });
  final String id;
  final String node;
  final int? level;
  final DateTime t;

  /// `tinggi` atau `offline`.
  final String jenis;
  final String pesan;

  /// Kanal pengirim notifikasi (tabel NOTIFICATION).
  final String kanal;

  /// 1 = langsung terkirim, 2 = gagal lalu dikirim ulang 1 menit kemudian (UC-03).
  final int attempts;
  final DateTime? sentAt;
  final DateTime? failedAt;
}

/// Error dari API. Penanda sama dengan web: auth (401), forbidden (403), network.
class ApiException implements Exception {
  const ApiException(this.message, {this.auth = false, this.forbidden = false, this.network = false, this.fields = const {}});
  final String message;
  final bool auth;
  final bool forbidden;
  final bool network;
  final Map<String, String> fields;

  @override
  String toString() => message;
}

/// Data node untuk halaman Kelola node (GET /api/nodes).
class NodeInfo {
  const NodeInfo({required this.id, required this.nama, required this.x, required this.y, this.r0, this.r0At, this.hasSignal = false});
  final String id;
  final String nama;

  /// Posisi pada denah dalam meter dari pojok barat laut pagar.
  final double x, y;

  /// Nilai udara bersih (kΩ) sembilan sensor, urutan sama dengan [sensors]. `null` bila belum diukur.
  final List<double>? r0;
  final DateTime? r0At;
  final bool hasSignal;

  NodeInfo copyWith({double? x, double? y}) => NodeInfo(id: id, nama: nama, x: x ?? this.x, y: y ?? this.y, r0: r0, r0At: r0At, hasSignal: hasSignal);
}

/// Satu jawaban kuesioner SUS (GET /api/sus, rekap admin).
class SusResponse {
  const SusResponse({
    required this.id,
    required this.t,
    required this.kode,
    required this.peran,
    required this.platform,
    required this.answers,
    required this.score,
    required this.by,
  });
  final int id;
  final DateTime t;
  final String kode, peran, platform, by;
  final List<int> answers;
  final double score;

  Map<String, dynamic> toJson() => {
        'id': id,
        't': t.millisecondsSinceEpoch,
        'kode': kode,
        'peran': peran,
        'platform': platform,
        'answers': answers,
        'score': score,
        'by': by,
      };

  factory SusResponse.fromJson(Map<String, dynamic> j) => SusResponse(
        id: j['id'] as int,
        t: DateTime.fromMillisecondsSinceEpoch(j['t'] as int),
        kode: j['kode'] as String,
        peran: j['peran'] as String,
        platform: j['platform'] as String? ?? 'Aplikasi mobile',
        answers: (j['answers'] as List).cast<int>(),
        score: (j['score'] as num).toDouble(),
        by: j['by'] as String? ?? '',
      );
}

/// Kategori perkiraan untuk membaca skor SUS. Kriteria lulus tetap rata-rata ≥ [susTarget].
String susGrade(double s) => s >= 85 ? 'Sangat baik' : (s >= 73 ? 'Baik' : (s >= 68 ? 'Cukup baik' : (s >= 51 ? 'Kurang' : 'Buruk')));

/// Berkas CSV hasil ekspor.
class CsvFile {
  const CsvFile(this.name, this.text, this.rows);
  final String name, text;
  final int rows;
}
