import 'package:intl/intl.dart';

/// Format angka dan waktu, sama dengan helper di web/frontend/js/ui.js.
String hhmm(DateTime t) => DateFormat('HH.mm', 'id_ID').format(t);

String dateTime(DateTime t) => DateFormat('d MMM, HH.mm', 'id_ID').format(t);

String num1(double? v, [int digits = 1]) => v == null ? '–' : NumberFormat.decimalPatternDigits(locale: 'id_ID', decimalDigits: digits).format(v);

String ago(DateTime t) {
  final s = DateTime.now().difference(t).inSeconds.clamp(0, 1 << 31);
  if (s < 60) return '$s dtk lalu';
  final m = (s / 60).round();
  if (m < 60) return '$m mnt lalu';
  final h = m ~/ 60;
  if (h < 24) return '$h jam lalu';
  return '${h ~/ 24} hari lalu';
}

String dayMonth(DateTime t) => DateFormat('d MMM', 'id_ID').format(t);
