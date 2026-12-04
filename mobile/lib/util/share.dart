import 'dart:convert';

import 'package:share_plus/share_plus.dart';

import '../data/models.dart';

/// Bagikan berkas CSV lewat menu bagikan Android/iOS (simpan ke Files/Drive, kirim WhatsApp, dll.).
/// Padanan tombol unduh di web.
Future<void> shareCsv(CsvFile f) async {
  final file = XFile.fromData(utf8.encode(f.text), mimeType: 'text/csv', name: f.name);
  await SharePlus.instance.share(ShareParams(files: [file], fileNameOverrides: [f.name], subject: f.name));
}
