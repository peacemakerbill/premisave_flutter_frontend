import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/ai_models.dart';
import '../../state/ai_controller.dart';
import '../../state/providers.dart';

/// The provider a setting belongs to (ANTHROPIC, DEEPSEEK or OPENAI), or null for the other settings.
String? _providerOf(String key) {
  final m = RegExp(r'^ai\.(anthropic|deepseek|openai)\.').firstMatch(key);
  return m?.group(1)?.toUpperCase();
}

/// Administrators: which AI provider Premisave AI uses, the API keys, and how careful the agent is. A value saved here wins
/// over .env until it is reset.
class AiSettingsScreen extends ConsumerStatefulWidget {
  const AiSettingsScreen({super.key});

  @override
  ConsumerState<AiSettingsScreen> createState() => _AiSettingsScreenState();
}

class _AiSettingsScreenState extends ConsumerState<AiSettingsScreen> {
  final Set<String> _busy = <String>{};

  void _reload() => ref.invalidate(aiSettingsProvider);

  Future<void> _save(AiSetting s, String value) async {
    setState(() => _busy.add(s.key));
    try {
      await ref.read(aiRepositoryProvider).saveSetting(s.key, value);
      _reload();
      ref.invalidate(aiChatProvider);
      if (mounted) showToast(context, '${s.label} saved.');
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy.remove(s.key));
    }
  }

  Future<void> _reset(AiSetting s) async {
    final ok = await confirmDialog(
      context,
      title: 'Use the .env value?',
      message: 'The value saved here is removed and ${s.label} goes back to what .env says${(s.envValue ?? '').isEmpty ? ' (nothing is set there)' : ''}.',
      confirmLabel: 'Use .env',
    );
    if (!ok || !mounted) return;
    setState(() => _busy.add(s.key));
    try {
      await ref.read(aiRepositoryProvider).resetSetting(s.key);
      _reload();
      if (mounted) showToast(context, 'Back to .env.');
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy.remove(s.key));
    }
  }

  Future<void> _edit(AiSetting s) async {
    final value = await showDialog<String>(context: context, builder: (_) => _EditDialog(setting: s));
    if (value == null || !mounted) return;
    await _save(s, value);
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(aiSettingsProvider);
    return SubPage(
      title: 'Premisave AI',
      fallbackRoute: '/admin/settings',
      actions: <Widget>[IconButton(tooltip: 'Reload', icon: const Icon(Icons.refresh_rounded), onPressed: _reload)],
      body: value.when(
        skipLoadingOnReload: true,
        loading: () => const LoadingState(),
        error: (e, _) => ErrorState(error: e, onRetry: _reload),
        data: (list) {
          final groups = <String>[];
          for (final s in list) {
            if (!groups.contains(s.group)) groups.add(s.group);
          }
          final saved = list.where((s) => s.overridden).length;
          return PageBody(
            maxWidth: 760,
            onRefresh: () async {
              _reload();
              await ref.read(aiSettingsProvider.future);
            },
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: PCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        saved == 0 ? 'Nothing saved here, everything comes from .env' : '$saved saved here',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Pick Claude, DeepSeek or OpenAI and paste its API key. A value saved here replaces the one in .env, and "Use .env" puts the .env value back. Keys are saved encrypted and never shown again in full.',
                        style: TextStyle(fontSize: 12.5, height: 1.4, color: context.mutedColor),
                      ),
                    ],
                  ),
                ),
              ),
              for (final g in groups) ...<Widget>[
                SectionHeader(g),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: MenuGroup(
                    children: <Widget>[
                      for (final s in list.where((x) => x.group == g))
                        _Tile(
                          setting: s,
                          busy: _busy.contains(s.key),
                          onToggle: (on) => _save(s, on ? 'true' : 'false'),
                          onEdit: () => _edit(s),
                          onReset: () => _reset(s),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 28),
            ],
          );
        },
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.setting, required this.busy, required this.onToggle, required this.onEdit, required this.onReset});

  final AiSetting setting;
  final bool busy;
  final ValueChanged<bool> onToggle;
  final VoidCallback onEdit;
  final VoidCallback onReset;

  String _shown(AiSetting s) {
    if (s.secret) return s.hasValue ? (s.value ?? 'Saved') : 'No key yet';
    final v = s.value;
    if (v == null || v.isEmpty) return 'Not set';
    if (s.isChoice) return sentence(v);
    return v.length > 90 ? '${v.substring(0, 90)}...' : v;
  }

  @override
  Widget build(BuildContext context) {
    final s = setting;
    final pal = context.pal;
    final muted = TextStyle(fontSize: 12, height: 1.35, color: pal.ink3);
    return InkWell(
      onTap: s.isSwitch || busy ? null : onEdit,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(s.label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                  if (!s.isSwitch)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(_shown(s), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: s.secret && !s.hasValue ? Brand.warning : pal.ink)),
                    ),
                  if (s.description.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3), child: Text(s.description, style: muted)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: <Widget>[
                      StatusPill(s.overridden ? 'Saved here' : (s.source == 'ENV' ? 'From .env' : 'Default'), color: s.overridden ? Brand.info : Brand.muted, dense: true),
                      if (s.envName != null) Text(s.envName!, style: muted.copyWith(fontFamily: 'monospace')),
                    ],
                  ),
                  if (s.warning != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(s.warning!, style: const TextStyle(fontSize: 12.5, color: Brand.danger, fontWeight: FontWeight.w600)),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (busy)
              const Padding(padding: EdgeInsets.all(8), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))
            else if (s.isSwitch)
              Switch(value: s.isOn, onChanged: onToggle)
            else
              Column(
                children: <Widget>[
                  Icon(Icons.edit_outlined, size: 18, color: pal.ink3),
                  if (s.overridden)
                    IconButton(tooltip: 'Use the .env value', iconSize: 18, visualDensity: VisualDensity.compact, icon: Icon(Icons.restart_alt_rounded, color: pal.ink3), onPressed: onReset),
                ],
              ),
            if (s.isSwitch && s.overridden && !busy)
              IconButton(tooltip: 'Use the .env value', iconSize: 18, visualDensity: VisualDensity.compact, icon: Icon(Icons.restart_alt_rounded, color: pal.ink3), onPressed: onReset),
          ],
        ),
      ),
    );
  }
}

class _EditDialog extends ConsumerStatefulWidget {
  const _EditDialog({required this.setting});

  final AiSetting setting;

  @override
  ConsumerState<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends ConsumerState<_EditDialog> {
  late final TextEditingController _text = TextEditingController(text: widget.setting.secret ? '' : (widget.setting.value ?? ''));
  late String _choice = widget.setting.value ?? '';
  bool _testing = false;
  bool _loadingModels = false;
  String? _result;
  bool _resultOk = false;
  List<String> _models = const <String>[];

  AiSetting get _s => widget.setting;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool get _isModel => _s.key.endsWith('.model') && _providerOf(_s.key) != null;

  Future<void> _test() async {
    final provider = _providerOf(_s.key);
    if (provider == null) return;
    setState(() {
      _testing = true;
      _result = null;
    });
    try {
      final r = await ref.read(aiRepositoryProvider).test(
            provider,
            apiKey: _s.secret ? _text.text : null,
            model: _isModel ? _text.text : null,
          );
      if (!mounted) return;
      setState(() {
        _resultOk = r.ok;
        _result = r.ok ? 'Works. ${r.model ?? ''} answered in ${r.millis} ms.' : (r.error ?? 'It did not work.');
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _resultOk = false;
          _result = ApiException.from(e).message;
        });
      }
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _loadModels() async {
    final provider = _providerOf(_s.key);
    if (provider == null) return;
    setState(() {
      _loadingModels = true;
      _result = null;
    });
    try {
      final list = await ref.read(aiRepositoryProvider).models(provider);
      if (mounted) setState(() => _models = list);
    } catch (e) {
      if (mounted) {
        setState(() {
          _resultOk = false;
          _result = e is Exception && e is! ApiException ? e.toString().replaceFirst('Exception: ', '') : ApiException.from(e).message;
        });
      }
    } finally {
      if (mounted) setState(() => _loadingModels = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final provider = _providerOf(s.key);
    final canSave = s.isChoice ? _choice.isNotEmpty : (_text.text.trim().isNotEmpty);
    return AlertDialog(
      title: Text(s.label),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (s.description.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(s.description, style: TextStyle(fontSize: 13, height: 1.4, color: context.mutedColor))),
              if (s.isChoice)
                RadioGroup<String>(
                  groupValue: _choice,
                  onChanged: (v) => setState(() => _choice = v ?? _choice),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      for (final c in s.choices)
                        RadioListTile<String>(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text(sentence(c)),
                          value: c,
                        ),
                    ],
                  ),
                )
              else ...<Widget>[
                PTextField(
                  label: s.secret ? (s.hasValue ? 'New key (the saved one is ${s.value ?? 'hidden'})' : 'API key') : 'Value',
                  controller: _text,
                  obscure: s.secret,
                  maxLines: s.kind == 'long_text' ? 8 : 1,
                  minLines: s.kind == 'long_text' ? 4 : null,
                  keyboardType: s.kind == 'number' ? const TextInputType.numberWithOptions(decimal: true) : (s.kind == 'url' ? TextInputType.url : null),
                  hint: s.secret ? 'Paste the key' : null,
                  onChanged: (_) => setState(() {}),
                ),
                if (_isModel && _models.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: <Widget>[
                      for (final m in _models.take(40))
                        ChoiceChip(
                          label: Text(m, style: const TextStyle(fontSize: 12)),
                          selected: _text.text.trim() == m,
                          onSelected: (_) => setState(() => _text.text = m),
                        ),
                    ],
                  ),
                ],
              ],
              if (provider != null && (s.secret || _isModel)) ...<Widget>[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    PButton(label: s.secret ? 'Test this key' : 'Test this model', icon: Icons.bolt_rounded, kind: PButtonKind.outline, small: true, loading: _testing, onPressed: s.secret && _text.text.trim().isEmpty && !s.hasValue ? null : _test),
                    if (_isModel) PButton(label: 'Load models', icon: Icons.list_rounded, kind: PButtonKind.outline, small: true, loading: _loadingModels, onPressed: _loadModels),
                  ],
                ),
                if (s.secret && s.hasValue && _text.text.trim().isEmpty)
                  Padding(padding: const EdgeInsets.only(top: 6), child: Text('With nothing typed, the saved key is tested.', style: TextStyle(fontSize: 12, color: context.mutedColor))),
              ],
              if (_result != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Icon(_resultOk ? Icons.check_circle_outline_rounded : Icons.error_outline_rounded, size: 18, color: _resultOk ? Brand.success : Brand.danger),
                      const SizedBox(width: 8),
                      Expanded(child: Text(_result!, style: TextStyle(fontSize: 13, height: 1.4, color: _resultOk ? Brand.success : Brand.danger, fontWeight: FontWeight.w600))),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        PButton(label: 'Cancel', kind: PButtonKind.text, small: true, onPressed: () => Navigator.of(context).pop()),
        PButton(label: 'Save', small: true, onPressed: canSave ? () => Navigator.of(context).pop(s.isChoice ? _choice : _text.text.trim()) : null),
      ],
    );
  }
}
