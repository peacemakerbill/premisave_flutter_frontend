import 'package:material_ui/material_ui.dart';

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/technician_models.dart';
import 'technician_widgets.dart';

/// Add skills the quick way (type a skill and press Enter) or one at a time with how good the person is and how many
/// years they have done it. Skills already added show as chips with a remove button. Suggestions fill the gaps.
///
/// The editor keeps no state of its own about the list: it shows [skills] and reports every change through [onAdd]
/// and [onRemove], so the same widget serves a draft application and a live profile.
class SkillsEditor extends StatefulWidget {
  const SkillsEditor({
    super.key,
    required this.skills,
    required this.levels,
    required this.suggestions,
    required this.onAdd,
    required this.onRemove,
    this.busy = false,
  });

  final List<TechSkill> skills;
  final List<TechOption> levels;
  final List<String> suggestions;
  final Future<void> Function(TechSkill skill) onAdd;
  final Future<void> Function(TechSkill skill) onRemove;
  final bool busy;

  @override
  State<SkillsEditor> createState() => _SkillsEditorState();
}

class _SkillsEditorState extends State<SkillsEditor> {
  final _name = TextEditingController();
  final _years = TextEditingController();
  final _focus = FocusNode();
  String _level = 'INTERMEDIATE';
  bool _detailed = false;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _years.dispose();
    _focus.dispose();
    super.dispose();
  }

  String _levelLabel(String value) {
    for (final l in widget.levels) {
      if (l.value == value) return l.label;
    }
    return value;
  }

  bool _has(String name) => widget.skills.any((s) => s.name.toLowerCase() == name.toLowerCase());

  /// Adds what is typed. In the quick mode the level is the default and a comma lets several go in at once.
  Future<void> _submit([String? typed]) async {
    final raw = (typed ?? _name.text).trim();
    if (raw.isEmpty || _saving) return;
    final names = _detailed ? <String>[raw] : raw.split(RegExp(r'[,;]')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    final years = _detailed ? int.tryParse(_years.text.trim()) : null;
    setState(() => _saving = true);
    try {
      for (final n in names) {
        if (_has(n)) continue;
        await widget.onAdd(TechSkill(name: n, level: _level, levelLabel: _levelLabel(_level), years: years));
      }
      _name.clear();
      _years.clear();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) {
        setState(() => _saving = false);
        _focus.requestFocus();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final open = widget.suggestions.where((s) => !_has(s)).take(10).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Expanded(
              child: PTextField(
                label: 'Skill',
                controller: _name,
                hint: _detailed ? 'For example Pipe fitting' : 'Type a skill and press Enter',
                helper: _detailed ? null : 'Add several at once with commas: Tiling, Grouting, Waterproofing',
                prefixIcon: Icons.add_task_rounded,
                focusNode: _focus,
                textInputAction: TextInputAction.done,
                textCapitalization: TextCapitalization.sentences,
                onSubmitted: _submit,
              ),
            ),
            const SizedBox(width: 10),
            Padding(
              padding: EdgeInsets.only(bottom: _detailed ? 0 : 24),
              child: PButton(label: 'Add', icon: Icons.add_rounded, loading: _saving || widget.busy, onPressed: _submit),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => _detailed = !_detailed),
            icon: Icon(_detailed ? Icons.keyboard_arrow_up_rounded : Icons.tune_rounded, size: 18),
            label: Text(_detailed ? 'Hide level and experience' : 'Set how good I am at it'),
          ),
        ),
        if (_detailed) ...<Widget>[
          const SizedBox(height: 4),
          Text('How good are you at this?', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: context.mutedColor)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final l in widget.levels)
                ChoiceChip(
                  label: Text(l.label),
                  selected: _level == l.value,
                  onSelected: (_) => setState(() => _level = l.value),
                  selectedColor: pal.accentSoft,
                  labelStyle: TextStyle(fontWeight: FontWeight.w700, color: _level == l.value ? pal.accent : null),
                ),
            ],
          ),
          if (widget.levels.isNotEmpty && widget.levels.any((l) => l.value == _level && (l.description ?? '').isNotEmpty))
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(widget.levels.firstWhere((l) => l.value == _level).description!, style: TextStyle(fontSize: 12.5, color: context.mutedColor)),
            ),
          const SizedBox(height: 12),
          SizedBox(
            width: 200,
            child: PTextField(
              label: 'Years doing it',
              controller: _years,
              optional: true,
              keyboardType: TextInputType.number,
              maxLength: 2,
              prefixIcon: Icons.history_toggle_off_rounded,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
            ),
          ),
        ],
        if (open.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          Text('Quick add', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: context.mutedColor)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final s in open)
                ActionChip(
                  avatar: const Icon(Icons.add_rounded, size: 16),
                  label: Text(s),
                  onPressed: _saving ? null : () => _submit(s),
                ),
            ],
          ),
        ],
        const SizedBox(height: 18),
        if (widget.skills.isEmpty)
          const InlineMessage('Add at least one skill so customers know what you do best.')
        else ...<Widget>[
          Text('Your skills (${widget.skills.length})', style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          SkillLevelChips(skills: widget.skills, onRemove: (s) async {
            try {
              await widget.onRemove(s);
            } catch (e) {
              if (context.mounted) showApiError(context, e);
            }
          }),
        ],
      ],
    );
  }
}
