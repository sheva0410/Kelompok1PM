import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/api.dart';
import '../data/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../util/format.dart';
import '../util/share.dart';
import '../widgets/profile_button.dart';
import '../widgets/states.dart';

/// Kuesioner kegunaan sistem (SUS, Lampiran E), mengikuti web/frontend/sus.html.
/// Semua peran bisa mengisi. Admin langsung melihat tab Rekap hasil, dengan tab
/// Isi kuesioner untuk mengisi atas nama partisipan di perangkat ini.
class SusPage extends StatefulWidget {
  const SusPage({super.key, required this.user});
  final User user;

  @override
  State<SusPage> createState() => _SusPageState();
}

class _SusPageState extends State<SusPage> {
  late bool _rekap = widget.user.role == Role.admin;

  @override
  Widget build(BuildContext context) {
    final admin = widget.user.role == Role.admin;
    return Scaffold(
      appBar: AppBar(title: const Text('Kuesioner'), actions: const [ProfileButton()]),
      body: Column(children: [
        if (admin)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('Rekap hasil')),
                  ButtonSegment(value: false, label: Text('Isi kuesioner')),
                ],
                selected: {_rekap},
                showSelectedIcon: false,
                onSelectionChanged: (s) => setState(() => _rekap = s.first),
              ),
            ),
          ),
        Expanded(child: _rekap ? const _Rekap() : _Form(user: widget.user)),
      ]),
    );
  }
}

/* ---------- formulir ---------- */

class _Form extends StatefulWidget {
  const _Form({required this.user});
  final User user;

  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  final _kode = TextEditingController();
  late String? _peran = _defaultPeran;
  String _platform = 'Aplikasi mobile';
  var _answers = List<int?>.filled(10, null);
  bool _busy = false;
  bool _tried = false;
  SusResponse? _done;
  int _gen = 0;

  String? get _defaultPeran => switch (widget.user.role) {
        Role.pengelola => 'Pengelola TPS',
        Role.warga => 'Warga sekitar TPS',
        Role.admin => null,
      };

  @override
  void dispose() {
    _kode.dispose();
    super.dispose();
  }

  void _again() => setState(() {
        _gen++;
        _done = null;
        _tried = false;
        _kode.clear();
        _peran = _defaultPeran;
        _platform = 'Aplikasi mobile';
        _answers = List<int?>.filled(10, null);
      });

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _tried = true);
    final missing = [for (var i = 0; i < 10; i++) if (_answers[i] == null) i + 1];
    if (_kode.text.trim().isEmpty || _peran == null || missing.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(missing.isNotEmpty ? 'Pernyataan nomor ${missing.join(', ')} belum dijawab.' : 'Lengkapi kode partisipan dan peran.'),
      ));
      return;
    }
    setState(() => _busy = true);
    try {
      final rec = await api.submitSus(kode: _kode.text, peran: _peran!, platform: _platform, answers: _answers.cast<int>());
      if (mounted) setState(() => _done = rec);
    } catch (e) {
      if (handleAuthError(e) || !mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Jawaban belum terkirim: ${errorText(e)} Isian Anda tidak hilang.')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    if (_done != null) {
      return ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Jawaban #${_done!.id}', style: AppFonts.mono(size: 12.5, color: pal.accent, weight: FontWeight.w600)),
              const SizedBox(height: 6),
              Text('Terima kasih atas penilaian Anda', style: AppFonts.display(size: 24, color: pal.ink, weight: FontWeight.w600)),
              const SizedBox(height: 8),
              Text('Jawaban dari ${_done!.kode} sudah tersimpan untuk rekap uji penerimaan pengguna.', style: TextStyle(color: pal.ink2, height: 1.45)),
              const SizedBox(height: 14),
              FilledButton(onPressed: _again, child: const Text('Isi untuk partisipan lain')),
            ]),
          ),
        ),
      ]);
    }
    final answered = _answers.where((a) => a != null).length;
    return ListView(key: ValueKey(_gen), padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
      Text(
        'System Usability Scale, 10 pernyataan. Isi setelah Anda selesai mencoba dashboard web atau aplikasi mobile SMART-TPS. '
        'Pilih 1 bila sangat tidak setuju dan 5 bila sangat setuju.',
        style: TextStyle(color: pal.ink2, height: 1.45),
      ),
      const SizedBox(height: 18),
      TextField(
        controller: _kode,
        onChanged: (_) => _tried ? setState(() {}) : null,
        decoration: InputDecoration(
          labelText: 'Nama atau kode partisipan',
          hintText: 'Misalnya P01',
          errorText: _tried && _kode.text.trim().isEmpty ? 'Isi nama atau kode partisipan.' : null,
        ),
      ),
      const SizedBox(height: 14),
      DropdownButtonFormField<String>(
        initialValue: _peran,
        isExpanded: true,
        hint: const Text('Pilih peran'),
        decoration: InputDecoration(labelText: 'Peran saat pengujian', errorText: _tried && _peran == null ? 'Pilih peran saat pengujian.' : null),
        items: [for (final r in susRoles) DropdownMenuItem(value: r, child: Text(r))],
        onChanged: (v) => setState(() => _peran = v),
      ),
      const SizedBox(height: 14),
      DropdownButtonFormField<String>(
        initialValue: _platform,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Sistem yang dicoba'),
        items: [for (final p in susPlatforms) DropdownMenuItem(value: p, child: Text(p))],
        onChanged: (v) => setState(() => _platform = v ?? _platform),
      ),
      const SizedBox(height: 10),
      Text('Tanggal pengisian: ${dayMonth(DateTime.now())} ${DateTime.now().year}', style: AppFonts.mono(size: 12.5, color: pal.ink3)),
      const SizedBox(height: 16),
      Text('$answered dari 10 terjawab', style: AppFonts.mono(size: 13, color: pal.ink2)),
      const SizedBox(height: 10),
      for (var i = 0; i < susItems.length; i++) ...[
        _Likert(
          number: i + 1,
          text: susItems[i],
          value: _answers[i],
          missing: _tried && _answers[i] == null,
          onChanged: (v) => setState(() => _answers[i] = v),
        ),
        const SizedBox(height: 10),
      ],
      const SizedBox(height: 10),
      FilledButton(
        onPressed: _busy ? null : _submit,
        child: _busy ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.4)) : const Text('Kirim jawaban'),
      ),
    ]);
  }
}

/// Satu pernyataan dengan pilihan 1–5 (.likert di web).
class _Likert extends StatelessWidget {
  const _Likert({required this.number, required this.text, required this.value, required this.missing, required this.onChanged});
  final int number;
  final String text;
  final int? value;
  final bool missing;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: pal.sheet,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: missing ? pal.danger : pal.rule2, width: missing ? 1.5 : 1),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$number.', style: AppFonts.mono(size: 14, color: pal.ink3, weight: FontWeight.w600)),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: TextStyle(color: pal.ink, height: 1.4))),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          for (var v = 1; v <= 5; v++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Semantics(
                  label: 'Pernyataan $number, nilai $v',
                  selected: value == v,
                  child: InkWell(
                    onTap: () => onChanged(v),
                    borderRadius: BorderRadius.circular(8),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: value == v ? pal.accent : pal.paper2,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: value == v ? pal.accent : pal.rule),
                      ),
                      child: Text('$v', style: TextStyle(fontWeight: FontWeight.w700, color: value == v ? pal.accentOn : pal.ink)),
                    ),
                  ),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(child: Text('1 = Sangat tidak setuju', style: TextStyle(color: pal.ink3, fontSize: 11.5))),
          const SizedBox(width: 8),
          Flexible(child: Text('5 = Sangat setuju', textAlign: TextAlign.right, style: TextStyle(color: pal.ink3, fontSize: 11.5))),
        ]),
      ]),
    );
  }
}

/* ---------- rekap (admin) ---------- */

class _Rekap extends StatefulWidget {
  const _Rekap();

  @override
  State<_Rekap> createState() => _RekapState();
}

class _RekapState extends State<_Rekap> {
  List<SusResponse>? _rows;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _rows = null;
      _error = null;
    });
    try {
      final r = await api.getSusResponses();
      if (mounted) setState(() => _rows = r);
    } catch (e) {
      if (handleAuthError(e) || !mounted) return;
      setState(() => _error = e);
    }
  }

  static double? _mean(Iterable<num> a) => a.isEmpty ? null : a.fold<double>(0, (s, v) => s + v) / a.length;

  Future<void> _delete(SusResponse r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Hapus jawaban ${r.kode}?'),
        content: const Text('Skor rata-rata akan dihitung ulang.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: context.pal.danger), onPressed: () => Navigator.pop(c, true), child: const Text('Hapus jawaban')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await api.deleteSus(r.id);
      messenger.showSnackBar(const SnackBar(content: Text('Jawaban dihapus.')));
      _load();
    } catch (e) {
      if (!handleAuthError(e)) messenger.showSnackBar(SnackBar(content: Text('Gagal menghapus: ${errorText(e)}')));
    }
  }

  Future<void> _exportCsv() async {
    final rows = _rows!;
    final messenger = ScaffoldMessenger.of(context);
    if (rows.isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('Belum ada jawaban, berkas tidak dibuat.')));
      return;
    }
    String q(String s) => RegExp(r'[",\n]').hasMatch(s) ? '"${s.replaceAll('"', '""')}"' : s;
    final head = ['no', 'partisipan', 'peran', 'sistem', 'waktu', for (var i = 1; i <= 10; i++) 'p$i', 'skor_sus'];
    final lines = [
      for (var i = 0; i < rows.length; i++)
        [i + 1, q(rows[i].kode), q(rows[i].peran), q(rows[i].platform), rows[i].t.toUtc().toIso8601String(), ...rows[i].answers, rows[i].score].join(','),
      ['', 'rata-rata', '', '', '', for (var i = 0; i < 10; i++) _mean(rows.map((r) => r.answers[i]))!.toStringAsFixed(2), _mean(rows.map((r) => r.score))!.toStringAsFixed(2)].join(','),
    ];
    const name = 'rekap_sus_smarttps.csv';
    await shareCsv(CsvFile(name, '${head.join(',')}\n${lines.join('\n')}\n', rows.length));
    messenger.showSnackBar(SnackBar(content: Text('$name dibuat (${rows.length} partisipan).')));
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    if (_error != null) return ListView(padding: const EdgeInsets.all(16), children: [ErrorBox(message: errorText(_error!), onRetry: _load)]);
    final rows = _rows;
    if (rows == null) return ListView(padding: const EdgeInsets.all(16), children: const [Skeleton(height: 120), SizedBox(height: 12), Skeleton(height: 240)]);

    final avg = _mean(rows.map((r) => r.score));
    final pass = avg != null && avg >= susTarget;
    final byRole = <String, List<double>>{};
    for (final r in rows) {
      byRole.putIfAbsent(r.peran, () => []).add(r.score);
    }
    final okC = pal.lv0, badC = pal.lv2;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.9,
          children: [
            _Stat('${rows.length}', 'partisipan', null),
            _Stat(avg == null ? '–' : num1(avg), 'rata-rata skor SUS', avg == null ? null : (pass ? okC : badC)),
            _Stat('$susTarget', 'target minimal (NFR-06)', null),
            _Stat(
              avg == null ? 'Belum ada data' : (pass ? 'Memenuhi' : 'Belum memenuhi'),
              avg == null ? 'kesimpulan Lampiran F' : 'kriteria keberhasilan · ${susGrade(avg)}',
              avg == null ? null : (pass ? okC : badC),
              small: true,
            ),
          ],
        ),
        const SizedBox(height: 22),
        Row(children: [
          Expanded(child: Text('Jawaban per partisipan', style: AppFonts.display(size: 20, color: pal.ink, weight: FontWeight.w600))),
          FilledButton.icon(onPressed: _exportCsv, icon: const Icon(Icons.ios_share, size: 18), label: const Text('Ekspor CSV')),
        ]),
        Text('rumus Lampiran F · target rata-rata ≥ $susTarget (NFR-06)', style: TextStyle(color: pal.ink3, fontSize: 12.5)),
        const SizedBox(height: 10),
        if (rows.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Belum ada jawaban', style: TextStyle(fontWeight: FontWeight.w600, color: pal.ink)),
                const SizedBox(height: 4),
                Text(
                  'Minta partisipan UAT membuka menu Kuesioner setelah mencoba sistem, atau isi lewat tab "Isi kuesioner" di perangkat ini.',
                  style: TextStyle(color: pal.ink2, height: 1.45),
                ),
              ]),
            ),
          )
        else ...[
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(children: [
              for (var i = 0; i < rows.length; i++)
                _ResponseTile(no: i + 1, r: rows[i], onDelete: () => _delete(rows[i])),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text('Rata-rata keseluruhan', style: TextStyle(fontWeight: FontWeight.w700, color: pal.ink))),
                    _Score(avg!),
                  ]),
                  const SizedBox(height: 4),
                  Text(
                    byRole.entries.map((e) => '${e.key} ${num1(_mean(e.value))}').join(' · '),
                    style: TextStyle(color: pal.ink3, fontSize: 12.5),
                  ),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 22),
          Text('Rata-rata per pernyataan', style: AppFonts.display(size: 20, color: pal.ink, weight: FontWeight.w600)),
          Text('skor kontribusi 0–4 · makin tinggi makin baik', style: TextStyle(color: pal.ink3, fontSize: 12.5)),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Column(children: [
                for (var i = 0; i < 10; i++)
                  _ItemBar(
                    no: i + 1,
                    text: susItems[i],
                    // kontribusi per pernyataan, sudah memperhitungkan arah pernyataan ganjil/genap
                    c: _mean(rows.map((r) => i.isEven ? r.answers[i] - 1 : 5 - r.answers[i]))!,
                  ),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Pernyataan dengan bar merah atau kuning menunjukkan bagian yang paling perlu diperbaiki sebelum pengujian ulang.',
            style: TextStyle(color: pal.ink3, fontSize: 12.5, height: 1.4),
          ),
        ],
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label, this.c, {this.small = false});
  final String value, label;
  final LevelColors? c;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
      decoration: BoxDecoration(
        color: c?.soft ?? pal.sheet,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c?.base.withValues(alpha: .4) ?? pal.rule2),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppFonts.display(size: small ? 17 : 22, color: c?.ink ?? pal.ink)),
        const SizedBox(height: 2),
        Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: pal.ink2, fontSize: 11.5)),
      ]),
    );
  }
}

class _Score extends StatelessWidget {
  const _Score(this.v);
  final double v;

  @override
  Widget build(BuildContext context) {
    final c = v >= susTarget ? context.pal.lv0 : context.pal.lv2;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: c.soft, borderRadius: BorderRadius.circular(6)),
      child: Text(num1(v), style: AppFonts.mono(size: 13.5, color: c.ink, weight: FontWeight.w700)),
    );
  }
}

class _ResponseTile extends StatelessWidget {
  const _ResponseTile({required this.no, required this.r, required this.onDelete});
  final int no;
  final SusResponse r;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.rule2))),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$no. ${r.kode}', style: TextStyle(fontWeight: FontWeight.w600, color: pal.ink)),
            const SizedBox(height: 2),
            Text('${r.peran} · ${r.platform}', style: TextStyle(color: pal.ink2, fontSize: 12.5)),
            const SizedBox(height: 2),
            Text('${dateTime(r.t)} · ${r.answers.join(' ')}', style: AppFonts.mono(size: 12, color: pal.ink3)),
          ]),
        ),
        _Score(r.score),
        IconButton(tooltip: 'Hapus jawaban ${r.kode}', onPressed: onDelete, icon: Icon(Icons.delete_outline, color: pal.ink3)),
      ]),
    );
  }
}

class _ItemBar extends StatelessWidget {
  const _ItemBar({required this.no, required this.text, required this.c});
  final int no;
  final String text;
  final double c;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final lc = c >= 3 ? pal.lv0 : (c >= 2 ? pal.lv1 : pal.lv2);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 24, child: Text('$no', style: AppFonts.mono(size: 13, color: pal.ink3))),
          Expanded(child: Text(text, style: TextStyle(color: pal.ink, fontSize: 13.5, height: 1.35))),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          const SizedBox(width: 24),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: c / 4, minHeight: 8, color: lc.base, backgroundColor: pal.rule2),
            ),
          ),
          const SizedBox(width: 10),
          Text(num1(c, 2), style: AppFonts.mono(size: 13, color: pal.ink, weight: FontWeight.w600)),
        ]),
      ]),
    );
  }
}
