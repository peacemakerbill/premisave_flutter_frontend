import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute, kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/export/export_assets.dart';
import '../../core/export/export_engine.dart';
import '../../core/export/export_models.dart';
import '../../core/export/export_prefs.dart';
import '../../core/export/export_themes.dart';
import '../../core/files/file_chooser.dart';
import '../../core/files/file_kinds.dart';
import '../../core/files/file_store.dart';
import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/widgets.dart';
import 'export_theme_preview.dart';
import 'service_widgets.dart';

// Saving what is on screen as a file. The person picks the kind of file and how it should look. The choices are kept for
// next time. One sheet serves every list and statement in the app: a screen only hands over an [ExportTable].

/// Opens the export sheet for [table].
Future<void> showExportSheet(BuildContext context, ExportTable table) {
  return showFormSheet<void>(
    context,
    title: 'Export',
    subtitle: 'Save "${table.title}" as a file you can keep, print or send.',
    child: ExportSheet(table: table),
  );
}

/// A button that opens the export sheet. [tableBuilder] runs when it is pressed, so the table reflects what is on screen then.
class ExportButton extends StatelessWidget {
  const ExportButton({super.key, required this.tableBuilder, this.label = 'Export', this.compact = false});

  final ExportTable Function() tableBuilder;
  final String label;

  /// An icon only, for tight places.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return IconButton(
        tooltip: label,
        onPressed: () => showExportSheet(context, tableBuilder()),
        icon: const Icon(Icons.file_download_outlined),
      );
    }
    return OutlinedButton.icon(
      onPressed: () => showExportSheet(context, tableBuilder()),
      icon: const Icon(Icons.file_download_outlined, size: 19),
      label: Text(label),
    );
  }
}

class _Job {
  const _Job(this.table, this.options);

  final ExportTable table;
  final ExportOptions options;
}

Future<ExportFile> _runJob(_Job job) => buildExport(job.table, job.options);

class ExportSheet extends ConsumerStatefulWidget {
  const ExportSheet({super.key, required this.table});

  final ExportTable table;

  @override
  ConsumerState<ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends ConsumerState<ExportSheet> {
  ExportPrefs? _p;
  late Set<int> _selected;
  late bool _landscape;
  bool _busy = false;
  String? _savedPath;
  String? _savedName;

  /// The file as made, kept so a cancelled save window can be opened again without making it twice.
  ExportFile? _built;
  final TextEditingController _fileName = TextEditingController();

  final TextEditingController _organization = TextEditingController();
  final TextEditingController _tagline = TextEditingController();
  final TextEditingController _contact = TextEditingController();
  final TextEditingController _footer = TextEditingController();
  final TextEditingController _preparedBy = TextEditingController();
  final TextEditingController _watermark = TextEditingController();

  ExportTable get _table => widget.table;
  bool get _hasSummary => _table.summary.isNotEmpty;
  bool get _hasTotals => _table.totals != null;

  @override
  void initState() {
    super.initState();
    final n = _table.columns.length;
    _selected = <int>{for (var i = 0; i < (n > 8 ? 8 : n); i++) i};
    _landscape = n > 6;
    _load();
  }

  Future<void> _load() async {
    final p = await ExportPrefs.load();
    if (!mounted) return;
    _organization.text = p.organization;
    _tagline.text = p.tagline;
    _contact.text = p.contact;
    _footer.text = p.footer;
    _preparedBy.text = p.preparedBy;
    _watermark.text = p.watermark;
    setState(() => _p = p);
  }

  @override
  void dispose() {
    _organization.dispose();
    _tagline.dispose();
    _contact.dispose();
    _footer.dispose();
    _preparedBy.dispose();
    _watermark.dispose();
    _fileName.dispose();
    super.dispose();
  }

  ExportTable _chosenTable() {
    final picked = _selected.toList()..sort();
    if (picked.length == _table.columns.length) return _table;
    final totals = _table.totals;
    return _table.copyWith(
      columns: <ExportColumn>[for (final i in picked) _table.columns[i]],
      rows: <List<ExportCell>>[
        for (final row in _table.rows) <ExportCell>[for (final i in picked) i < row.length ? row[i] : const ExportCell.empty()],
      ],
      totals: totals == null ? null : <ExportCell>[for (final i in picked) i < totals.length ? totals[i] : const ExportCell.empty()],
      dropTotals: totals == null,
    );
  }

  Future<void> _export() async {
    final p = _p;
    if (p == null || _busy) return;
    if (_selected.isEmpty) {
      showToast(context, 'Choose at least one column.', error: true);
      return;
    }
    setState(() {
      _busy = true;
      _savedPath = null;
    });
    p.organization = _organization.text.trim();
    p.tagline = _tagline.text.trim();
    p.contact = _contact.text.trim();
    p.footer = _footer.text.trim();
    p.preparedBy = _preparedBy.text.trim();
    p.watermark = _watermark.text.trim();
    try {
      Uint8List? logo;
      switch (p.logo) {
        case ExportLogoChoice.none:
          logo = null;
        case ExportLogoChoice.premisave:
          logo = await loadPremisaveLogo();
        case ExportLogoChoice.custom:
          logo = p.customLogo;
      }
      final options = ExportOptions(
        format: p.format,
        theme: exportThemeById(p.themeId).withAccent(p.accent),
        branding: ExportBranding(
          organization: p.organization,
          tagline: p.tagline,
          contact: p.contact,
          footer: p.footer,
          preparedBy: p.preparedBy,
          watermark: p.watermark,
          logo: logo,
          banner: p.banner,
          showDate: p.showDate,
          pageNumbers: p.pageNumbers,
        ),
        landscape: _landscape,
        paper: p.paper,
        showSummary: p.showSummary,
        showTotals: p.showTotals,
        rowNumbers: p.rowNumbers,
        fonts: p.format == ExportFormat.pdf ? await loadExportFonts() : const ExportFonts(),
      );
      final job = _Job(_chosenTable(), options);
      ExportFile file;
      try {
        file = await compute(_runJob, job);
      } catch (_) {
        file = await buildExport(job.table, job.options);
      }
      _built = file;
      await _saveBuilt();
      await p.save();
    } catch (e) {
      if (mounted) showToast(context, 'Could not make the file: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The name to save under: what the person typed, with the file's ending added when they left it off, or the suggested name.
  String _nameFor(ExportFile file) {
    final typed = _fileName.text.trim();
    if (typed.isEmpty) return file.name;
    final ext = extensionOf(file.name);
    final clean = safeFileName(typed);
    return ext.isEmpty || extensionOf(clean) == ext ? clean : '$clean.$ext';
  }

  /// Opens the save window, where the person picks the folder and can type another name, and writes the file there.
  Future<void> _saveBuilt() async {
    final file = _built;
    if (file == null) return;
    final String? saved;
    try {
      saved = await fileStoreSaveAs(bytes: file.bytes, fileName: _nameFor(file), mimeType: file.mime);
    } catch (e) {
      if (mounted) showToast(context, 'Could not save the file: $e', error: true);
      return;
    }
    if (!mounted) return;
    if (saved == null) {
      showToast(context, 'Nothing was saved. Press Save to choose where to put it.');
      setState(() => _savedPath = null);
      return;
    }
    setState(() {
      _savedPath = saved;
      _savedName = _nameFor(file);
    });
  }

  Future<void> _pickLogo() async {
    final p = _p;
    if (p == null) return;
    final files = await chooseFiles(extensions: const <String>['png', 'jpg', 'jpeg', 'webp', 'gif', 'bmp'], withData: true);
    if (files.isEmpty || files.first.bytes == null) return;
    final png = await preparePicture(files.first.bytes!, maxSide: 700);
    if (!mounted) return;
    if (png == null) {
      showToast(context, 'That file is not a picture the app can read.', error: true);
      return;
    }
    setState(() {
      p.customLogo = png;
      p.logo = ExportLogoChoice.custom;
    });
  }

  Future<void> _pickBanner() async {
    final p = _p;
    if (p == null) return;
    final files = await chooseFiles(extensions: const <String>['png', 'jpg', 'jpeg', 'webp', 'gif', 'bmp'], withData: true);
    if (files.isEmpty || files.first.bytes == null) return;
    final png = await preparePicture(files.first.bytes!, maxSide: 1600);
    if (!mounted) return;
    if (png == null) {
      showToast(context, 'That file is not a picture the app can read.', error: true);
      return;
    }
    setState(() => p.banner = png);
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    if (p == null) {
      return const Padding(padding: EdgeInsets.symmetric(vertical: 40), child: Center(child: CircularProgressIndicator()));
    }
    final isCsv = p.format == ExportFormat.csv;
    final isPdf = p.format == ExportFormat.pdf;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const _Label('File type'),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: <Widget>[
            for (final f in ExportFormat.values)
              _FormatTile(format: f, selected: p.format == f, onTap: () => setState(() => p.format = f)),
          ],
        ),
        if (isCsv)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text('A CSV file holds the table only: the column names and the rows. It has no look, logo or summary, so other programs can read it.', style: TextStyle(fontSize: 12.5, height: 1.4, color: context.mutedColor)),
          ),
        if (!isCsv) ...<Widget>[
          const SizedBox(height: 18),
          _Section(
            title: 'Look',
            initiallyExpanded: true,
            children: <Widget>[
              ChipRail(
                height: 156,
                gap: 10,
                children: <Widget>[
                  for (final t in exportThemes)
                    _ThemeCard(
                      theme: t.withAccent(p.themeId == t.id ? p.accent : null),
                      selected: p.themeId == t.id,
                      logo: p.logo != ExportLogoChoice.none,
                      onTap: () => setState(() => p.themeId = t.id),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              const _Label('Colour'),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  _Swatch(color: Color(0xFF000000 | exportThemeById(p.themeId).accent), selected: p.accent == null, label: 'Theme colour', auto: true, onTap: () => setState(() => p.accent = null)),
                  for (final c in exportAccents)
                    _Swatch(color: Color(0xFF000000 | c), selected: p.accent == c, label: '#${hexOf(c)}', onTap: () => setState(() => p.accent = c)),
                ],
              ),
            ],
          ),
          _Section(
            title: 'Logo and details',
            children: <Widget>[
              const _Label('Logo'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  ChoiceChip(label: const Text('No logo'), selected: p.logo == ExportLogoChoice.none, onSelected: (_) => setState(() => p.logo = ExportLogoChoice.none)),
                  ChoiceChip(label: const Text('Premisave'), selected: p.logo == ExportLogoChoice.premisave, onSelected: (_) => setState(() => p.logo = ExportLogoChoice.premisave)),
                  ChoiceChip(
                    label: const Text('My logo'),
                    selected: p.logo == ExportLogoChoice.custom,
                    onSelected: (_) {
                      if (p.customLogo == null) {
                        _pickLogo();
                      } else {
                        setState(() => p.logo = ExportLogoChoice.custom);
                      }
                    },
                  ),
                ],
              ),
              if (p.customLogo != null && p.logo == ExportLogoChoice.custom)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(
                    children: <Widget>[
                      Container(
                        height: 48,
                        constraints: const BoxConstraints(maxWidth: 140),
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(border: Border.all(color: context.borderColor), borderRadius: BorderRadius.circular(8)),
                        child: Image.memory(p.customLogo!, fit: BoxFit.contain),
                      ),
                      const SizedBox(width: 10),
                      TextButton(onPressed: _pickLogo, child: const Text('Change')),
                      TextButton(onPressed: () => setState(() => p.customLogo = null), child: const Text('Remove')),
                    ],
                  ),
                ),
              const SizedBox(height: 14),
              const _Label('Banner picture'),
              if (p.banner == null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(onPressed: _pickBanner, icon: const Icon(Icons.add_photo_alternate_outlined, size: 19), label: const Text('Add a banner')),
                )
              else
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox(height: 54, child: Image.memory(p.banner!, fit: BoxFit.cover)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    TextButton(onPressed: _pickBanner, child: const Text('Change')),
                    TextButton(onPressed: () => setState(() => p.banner = null), child: const Text('Remove')),
                  ],
                ),
              const SizedBox(height: 14),
              PTextField(label: 'Your name or company', controller: _organization, optional: true),
              const SizedBox(height: 10),
              PTextField(label: 'Tagline', controller: _tagline, optional: true),
              const SizedBox(height: 10),
              PTextField(label: 'Address, phone or website', controller: _contact, optional: true),
              const SizedBox(height: 10),
              PTextField(label: 'Prepared by', controller: _preparedBy, optional: true),
              const SizedBox(height: 10),
              PTextField(label: 'Footer on every page', controller: _footer, optional: true),
              if (isPdf) ...<Widget>[
                const SizedBox(height: 10),
                PTextField(label: 'Watermark across each page', controller: _watermark, optional: true, hint: 'For example CONFIDENTIAL'),
              ],
              const SizedBox(height: 6),
              _Toggle(label: 'Show the date made', value: p.showDate, onChanged: (v) => setState(() => p.showDate = v)),
              _Toggle(label: 'Number the pages', value: p.pageNumbers, onChanged: (v) => setState(() => p.pageNumbers = v)),
            ],
          ),
          _Section(
            title: 'Page and content',
            children: <Widget>[
              const _Label('Paper'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final x in ExportPaper.values) ChoiceChip(label: Text(x.label), selected: p.paper == x, onSelected: (_) => setState(() => p.paper = x)),
                  ChoiceChip(label: const Text('Upright'), selected: !_landscape, onSelected: (_) => setState(() => _landscape = false)),
                  ChoiceChip(label: const Text('Sideways'), selected: _landscape, onSelected: (_) => setState(() => _landscape = true)),
                ],
              ),
              const SizedBox(height: 6),
              if (_hasSummary) _Toggle(label: 'Show the summary at the top', value: p.showSummary, onChanged: (v) => setState(() => p.showSummary = v)),
              if (_hasTotals) _Toggle(label: 'Show the totals row', value: p.showTotals, onChanged: (v) => setState(() => p.showTotals = v)),
              _Toggle(label: 'Number the rows', value: p.rowNumbers, onChanged: (v) => setState(() => p.rowNumbers = v)),
            ],
          ),
        ],
        _Section(
          title: 'Columns (${_selected.length} of ${_table.columns.length})',
          children: <Widget>[
            Row(
              children: <Widget>[
                TextButton(onPressed: () => setState(() => _selected = <int>{for (var i = 0; i < _table.columns.length; i++) i}), child: const Text('All')),
                TextButton(onPressed: () => setState(() => _selected = <int>{}), child: const Text('None')),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: <Widget>[
                for (var i = 0; i < _table.columns.length; i++)
                  FilterChip(
                    label: Text(_table.columns[i].label),
                    selected: _selected.contains(i),
                    onSelected: (on) => setState(() => on ? _selected.add(i) : _selected.remove(i)),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text('${_table.rows.length} ${_table.rows.length == 1 ? 'row' : 'rows'} will be exported.', style: TextStyle(fontSize: 12.5, color: context.mutedColor)),
        const SizedBox(height: 12),
        TextField(
          controller: _fileName,
          decoration: const InputDecoration(
            labelText: 'File name',
            hintText: 'Leave empty to use the suggested name',
            helperText: kIsWeb ? 'You can also change it in the window that opens to choose where to save.' : 'A window opens next, to choose the folder and change the name again.',
            prefixIcon: Icon(Icons.drive_file_rename_outline_rounded),
          ),
          textInputAction: TextInputAction.done,
        ),
        const SizedBox(height: 12),
        if (_savedName != null && _savedPath != null) _Saved(name: _savedName!, path: _savedPath!),
        PButton(label: _busy ? 'Making the file' : 'Export as ${p.format.label}', icon: Icons.file_download_outlined, expand: true, loading: _busy, onPressed: _export),
        if (_built != null && !_busy)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: TextButton.icon(
              onPressed: _saveBuilt,
              icon: const Icon(Icons.save_alt_rounded, size: 18),
              label: Text(_savedPath == null ? 'Choose where to save' : 'Save another copy'),
            ),
          ),
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: context.mutedColor)),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children, this.initiallyExpanded = false});

  final String title;
  final List<Widget> children;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 8),
        initiallyExpanded: initiallyExpanded,
        shape: const Border(),
        collapsedShape: const Border(),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        expandedAlignment: Alignment.topLeft,
        children: children,
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle({required this.label, required this.value, required this.onChanged});

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile.adaptive(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(label, style: const TextStyle(fontSize: 14)),
      value: value,
      onChanged: onChanged,
    );
  }
}

class _FormatTile extends StatelessWidget {
  const _FormatTile({required this.format, required this.selected, required this.onTap});

  final ExportFormat format;
  final bool selected;
  final VoidCallback onTap;

  IconData get _icon {
    switch (format) {
      case ExportFormat.pdf:
        return Icons.picture_as_pdf_outlined;
      case ExportFormat.excel:
        return Icons.table_chart_outlined;
      case ExportFormat.word:
        return Icons.description_outlined;
      case ExportFormat.csv:
        return Icons.grid_on_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = context.pal.accent;
    final radius = BorderRadius.circular(context.radius(14));
    return InkWell(
      onTap: onTap,
      borderRadius: radius,
      child: Container(
        width: 232,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: radius,
          color: selected ? accent.op(0.08) : null,
          border: Border.all(color: selected ? accent : context.borderColor, width: selected ? 1.6 : 1),
        ),
        child: Row(
          children: <Widget>[
            Icon(_icon, size: 26, color: selected ? accent : context.mutedColor),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(format.label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                  Text(format.hint, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, height: 1.3, color: context.mutedColor)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({required this.theme, required this.selected, required this.logo, required this.onTap});

  final ExportTheme theme;
  final bool selected;
  final bool logo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = context.pal.accent;
    return Tooltip(
      message: theme.description,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 112,
          child: Column(
            children: <Widget>[
              Container(
                width: 112,
                height: 130,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: selected ? accent : Colors.transparent, width: 2),
                ),
                child: CustomPaint(
                  painter: ExportThemePreview(theme, logo: logo, paper: Colors.white, outline: context.borderColor),
                  child: const SizedBox.expand(),
                ),
              ),
              const SizedBox(height: 4),
              Text(theme.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: selected ? FontWeight.w800 : FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.color, required this.selected, required this.label, required this.onTap, this.auto = false});

  final Color color;
  final bool selected;
  final String label;
  final bool auto;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: InkResponse(
        onTap: onTap,
        radius: 22,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            border: Border.all(color: selected ? context.inkColor : context.borderColor, width: selected ? 2.4 : 1),
          ),
          child: selected
              ? Icon(Icons.check_rounded, size: 18, color: color.computeLuminance() > 0.55 ? Colors.black : Colors.white)
              : (auto ? Icon(Icons.auto_awesome_rounded, size: 15, color: color.computeLuminance() > 0.55 ? Colors.black54 : Colors.white70) : null),
        ),
      ),
    );
  }
}

class _Saved extends StatelessWidget {
  const _Saved({required this.name, required this.path});

  final String name;
  final String path;

  bool get _inBrowser => kIsWeb;

  @override
  Widget build(BuildContext context) {
    final good = context.pal.good;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: good.op(0.10), borderRadius: BorderRadius.circular(context.radius(12)), border: Border.all(color: good.op(0.4))),
      child: Row(
        children: <Widget>[
          Icon(Icons.check_circle_rounded, color: good),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(_inBrowser ? 'Downloaded' : 'Saved', style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(_inBrowser ? (path == 'browser' ? '$name is in your browser downloads.' : 'Saved as $path.') : path, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: context.mutedColor)),
              ],
            ),
          ),
          if (!_inBrowser)
            TextButton(
              onPressed: () async {
                final ok = await fileStoreOpen(path);
                if (!ok && context.mounted) showToast(context, 'No app on this device opens that kind of file.', error: true);
              },
              child: const Text('Open'),
            ),
        ],
      ),
    );
  }
}
