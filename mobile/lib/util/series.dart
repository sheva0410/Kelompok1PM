import 'dart:math' as math;

import '../data/models.dart';

/// Ringkas deret pembacaan menjadi paling banyak [maxPoints] titik supaya grafik
/// 24 jam (1.440 titik) atau 7 hari (10.080 titik) tetap ringan digambar.
/// Tingkat bau memakai nilai tertinggi di tiap kelompok (kondisi terburuk tidak hilang),
/// nilai sensor, suhu, dan kelembapan memakai rata-rata.
List<Reading> downsample(List<Reading> rs, int maxPoints) {
  if (rs.length <= maxPoints) return rs;
  final size = (rs.length / maxPoints).ceil();
  final out = <Reading>[];
  for (var i = 0; i < rs.length; i += size) {
    final g = rs.sublist(i, math.min(i + size, rs.length));
    final n = g.length;
    out.add(Reading(
      t: g.first.t,
      level: g.map((r) => r.level).reduce(math.max),
      rel: [for (var j = 0; j < g.first.rel.length; j++) g.fold(0.0, (s, r) => s + r.rel[j]) / n],
      suhu: g.fold(0.0, (s, r) => s + r.suhu) / n,
      rh: g.fold(0.0, (s, r) => s + r.rh) / n,
    ));
  }
  return out;
}
