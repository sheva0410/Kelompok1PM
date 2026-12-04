import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Panduan pengguna baru, padanan UI.tour di web: tampil sekali per akun,
/// bisa diputar ulang dari Profil.
String _key(User u) => 'smarttps_tour_${u.username}';

Future<bool> tourSeen(User u) async => (await SharedPreferences.getInstance()).getBool(_key(u)) ?? false;

Future<void> resetTour(User u) async => (await SharedPreferences.getInstance()).remove(_key(u));

List<({String title, String text, IconData icon})> _steps(User u) => u.role == Role.warga
    ? const [
        (icon: Icons.sensors, title: 'Kondisi bau sekarang', text: 'Kotak berwarna di Beranda menunjukkan kondisi bau di TPS saat ini. Hijau berarti rendah, kuning sedang, merah tinggi. Data diperbarui tiap menit.'),
        (icon: Icons.map_outlined, title: 'Denah TPS', text: 'Ada empat titik pemantau di sekitar TPS. Ketuk titik pada denah untuk melihat detailnya.'),
        (icon: Icons.campaign_outlined, title: 'Laporkan bau', text: 'Mencium bau menyengat? Buka menu Laporkan bau, pilih seberapa bau, lalu ceritakan singkat. Laporan langsung masuk ke pengelola TPS.'),
        (icon: Icons.fact_check_outlined, title: 'Pantau laporan Anda', text: 'Laporan yang Anda kirim muncul di Beranda dan di menu Laporkan bau beserta statusnya: Baru, Diproses, atau Selesai.'),
      ]
    : [
        const (icon: Icons.sensors, title: 'Status TPS', text: 'Status TPS diambil dari node aktif yang tingkat baunya paling tinggi. Di bawahnya ada jumlah node per tingkat dan notifikasi terbaru.'),
        const (icon: Icons.map_outlined, title: 'Denah TPS', text: 'Denah menunjukkan posisi setiap node. Ketuk node untuk membuka detailnya.'),
        const (icon: Icons.show_chart, title: 'Kondisi tiap node', text: 'Setiap kartu menunjukkan tingkat bau, tren 15 pembacaan terakhir, suhu, kelembapan, dan grafik 60 menit. Ketuk kartu untuk melihat riwayat dan mengekspor CSV.'),
        (
          icon: Icons.menu_open,
          title: 'Laporan dan notifikasi',
          text: 'Buka menu Laporan untuk menindaklanjuti keluhan warga, dan Notifikasi untuk melihat riwayat peringatan yang dikirim.'
              '${u.role == Role.admin ? ' Menu Kelola untuk mendaftarkan node dan mengukur R0.' : ''}',
        ),
      ];

/// Tampilkan panduan. Ditandai sudah dilihat saat ditutup.
Future<void> showTour(BuildContext context, User u) async {
  final prefs = await SharedPreferences.getInstance();
  if (!context.mounted) return;
  await showDialog<void>(context: context, barrierDismissible: false, builder: (_) => _TourDialog(steps: _steps(u)));
  await prefs.setBool(_key(u), true);
}

class _TourDialog extends StatefulWidget {
  const _TourDialog({required this.steps});
  final List<({String title, String text, IconData icon})> steps;

  @override
  State<_TourDialog> createState() => _TourDialogState();
}

class _TourDialogState extends State<_TourDialog> {
  int _i = 0;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final s = widget.steps[_i];
    final last = _i == widget.steps.length - 1;
    return AlertDialog(
      icon: Icon(s.icon, color: pal.accent, size: 32),
      title: Text(s.title),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(s.text, style: TextStyle(color: pal.ink2, height: 1.5)),
        const SizedBox(height: 14),
        Text('Langkah ${_i + 1} dari ${widget.steps.length}', style: AppFonts.mono(size: 12, color: pal.ink3)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Lewati')),
        if (_i > 0) TextButton(onPressed: () => setState(() => _i--), child: const Text('Kembali')),
        FilledButton(
          onPressed: last ? () => Navigator.pop(context) : () => setState(() => _i++),
          child: Text(last ? 'Selesai' : 'Berikutnya'),
        ),
      ],
    );
  }
}
