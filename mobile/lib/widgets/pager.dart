import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// "Halaman 1 dari 3" dengan tombol Sebelumnya / Berikutnya (pager di web).
class Pager extends StatelessWidget {
  const Pager({super.key, required this.page, required this.pages, required this.onChanged, this.suffix});
  final int page, pages;
  final ValueChanged<int> onChanged;

  /// Teks tambahan setelah nomor halaman, misalnya "24 notifikasi".
  final String? suffix;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(children: [
          Expanded(
            child: Text('Halaman $page dari $pages${suffix == null ? '' : ' · $suffix'}', style: TextStyle(color: context.pal.ink3, fontSize: 13)),
          ),
          IconButton(tooltip: 'Sebelumnya', onPressed: page <= 1 ? null : () => onChanged(page - 1), icon: const Icon(Icons.chevron_left)),
          IconButton(tooltip: 'Berikutnya', onPressed: page >= pages ? null : () => onChanged(page + 1), icon: const Icon(Icons.chevron_right)),
        ]),
      );
}
