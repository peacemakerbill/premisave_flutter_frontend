import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/runtime_settings.dart';
import '../../state/developer_portal.dart';
import '../../state/providers.dart';
import '../shared/resource_form.dart';

IconData _iconFor(String id) {
  switch (id) {
    case 'wallet':
      return Icons.account_balance_wallet_outlined;
    case 'listing':
      return Icons.home_work_outlined;
    case 'property':
      return Icons.apartment_rounded;
    case 'messenger':
      return Icons.forum_outlined;
    case 'developer':
      return Icons.code_rounded;
    default:
      return Icons.badge_outlined;
  }
}

String _uptime(int seconds) {
  if (seconds < 60) return '${seconds}s';
  if (seconds < 3600) return '${seconds ~/ 60} min';
  if (seconds < 86400) return '${seconds ~/ 3600} h';
  return '${seconds ~/ 86400} days';
}

/// Administrators: every microservice in one place, whether it answers, and a way into its settings.
class AdminServicesScreen extends ConsumerWidget {
  const AdminServicesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SubPage(
      title: 'Services',
      fallbackRoute: '/admin/settings',
      body: PageBody(
        onRefresh: () async {
          for (final s in platformServices) {
            ref.invalidate(serviceSettingsProvider(s.id));
          }
        },
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(
              'Each service lets you change its addresses and limits, and switch features on and off, without editing its .env file. '
              'A saved value wins over .env until you reset it. Passwords, secrets and keys stay in .env.',
              style: TextStyle(fontSize: 13.5, height: 1.4),
            ),
          ),
          for (final s in platformServices)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: _ServiceCard(service: s),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            child: Text(
              'The Hakikisha C2B service has its own sign in, so its settings are managed on its own page.',
              style: TextStyle(fontSize: 12.5, height: 1.4, color: context.mutedColor),
            ),
          ),
        ],
      ),
    );
  }
}

class _ServiceCard extends ConsumerWidget {
  const _ServiceCard({required this.service});

  final PlatformService service;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(serviceSettingsProvider(service.id));
    final Widget status = state.when(
      loading: () => const StatusPill('Checking', color: Brand.warning, dense: true),
      error: (e, _) => const StatusPill('Not reachable', color: Brand.danger, dense: true),
      data: (s) => const StatusPill('Online', color: Brand.success, dense: true),
    );
    final facts = state.maybeWhen(
      data: (s) => <String>[
        'Up ${_uptime(s.uptimeSeconds)}',
        plural(s.settings.length, 'setting'),
        if (s.overrides > 0) '${s.overrides} saved here',
      ].join(' · '),
      error: (e, _) => e is ApiException ? e.message : 'This service did not answer.',
      orElse: () => '',
    );
    final pending = state.maybeWhen(data: (s) => s.pendingRestart.length, orElse: () => 0);
    return PCard(
      onTap: () => context.push('/admin/services/${service.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(color: context.pal.accent.op(0.12), borderRadius: BorderRadius.circular(context.radius(12))),
                child: Icon(_iconFor(service.id), color: context.pal.accent),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(service.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5))),
              status,
            ],
          ),
          const SizedBox(height: 8),
          Text(service.description, style: TextStyle(fontSize: 13, height: 1.35, color: context.mutedColor)),
          if (facts.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Text(facts, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
          ],
          if (pending > 0) ...<Widget>[
            const SizedBox(height: 8),
            StatusPill('${plural(pending, 'change')} waiting for a restart', color: Brand.warning, dense: true),
          ],
        ],
      ),
    );
  }
}

/// Administrators: the addresses, limits and switches of one service. A feature switch applies at once. An address or a
/// limit applies at once when the service can rebind it, and after the service restarts otherwise, which the row says.
class ServiceSettingsScreen extends ConsumerStatefulWidget {
  const ServiceSettingsScreen({super.key, required this.serviceId});

  final String serviceId;

  @override
  ConsumerState<ServiceSettingsScreen> createState() => _ServiceSettingsScreenState();
}

class _ServiceSettingsScreenState extends ConsumerState<ServiceSettingsScreen> {
  final TextEditingController _search = TextEditingController();
  String _q = '';
  final Set<String> _busy = <String>{};

  PlatformService get _service => platformServices.firstWhere((s) => s.id == widget.serviceId, orElse: () => platformServices.first);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _reload() {
    ref.invalidate(serviceSettingsProvider(widget.serviceId));
    // The app shows or hides the developer portal from the same switch, so it hears about the change at once.
    if (widget.serviceId == 'developer') ref.read(developerPortalProvider.notifier).refresh();
  }

  Future<void> _save(RuntimeSetting s, String value) async {
    final repo = ref.read(runtimeSettingsRepositoryProvider(widget.serviceId));
    final saved = await repo.update(s.key, value);
    _reload();
    if (mounted) {
      showToast(context, saved.restart ? 'Saved. It applies the next time ${_service.name} restarts.' : 'Saved and applied.');
    }
  }

  Future<void> _toggle(RuntimeSetting s, bool on) async {
    if (_busy.contains(s.key)) return;
    if (!on && s.isFeature) {
      final ok = await confirmDialog(
        context,
        title: 'Turn off ${s.label}?',
        message: widget.serviceId == 'developer'
            ? 'The developer sign in page and dashboard disappear from the app, and every portal and payments API endpoint stops answering, so businesses using the API are refused. Accounts, apps and keys are kept, and you can turn it back on at any time.'
            : 'People who try it are told it is unavailable. Nothing already saved is lost, and you can turn it back on at any time.',
        confirmLabel: 'Turn off',
        danger: true,
      );
      if (!ok || !mounted) return;
    }
    setState(() => _busy.add(s.key));
    try {
      await _save(s, on ? 'true' : 'false');
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy.remove(s.key));
    }
  }

  Future<void> _edit(RuntimeSetting s) async {
    final isNumber = s.kind == 'number';
    final helper = <String>[
      if (s.description.isNotEmpty) s.description,
      if (s.envName != null) 'Normally set by ${s.envName} in .env.',
      if (s.restart) 'This one applies after the service restarts.',
    ].join(' ');
    await showResourceForm(
      context,
      title: s.label,
      subtitle: _service.name,
      submitLabel: 'Save',
      initial: <String, dynamic>{'value': isNumber ? num.tryParse(s.value ?? '') : s.value},
      fields: <FieldSpec>[
        FieldSpec(
          'value',
          s.label,
          kind: s.kind == 'choice' ? FieldKind.select : (isNumber ? FieldKind.number : FieldKind.text),
          required: true,
          helper: helper,
          options: <String, String>{for (final c in s.choices) c: sentence(c)},
        ),
      ],
      onSubmit: (v) async {
        final raw = v['value'];
        final text = raw is num && raw == raw.truncateToDouble() ? '${raw.toInt()}' : '$raw';
        await _save(s, text);
      },
    );
  }

  Future<void> _reset(RuntimeSetting s) async {
    final ok = await confirmDialog(
      context,
      title: 'Use the .env value?',
      message: 'The value saved here is removed, and ${s.label} goes back to what .env says${s.envValue == null ? ' (nothing is set there)' : ''}.',
      confirmLabel: 'Use .env',
    );
    if (!ok || !mounted) return;
    setState(() => _busy.add(s.key));
    try {
      final result = await ref.read(runtimeSettingsRepositoryProvider(widget.serviceId)).reset(s.key);
      _reload();
      if (mounted) showToast(context, result.restart ? 'Back to .env. It applies after the next restart.' : 'Back to .env.');
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy.remove(s.key));
    }
  }

  bool _matches(RuntimeSetting s) {
    final q = _q.trim().toLowerCase();
    if (q.isEmpty) return true;
    return s.label.toLowerCase().contains(q) || s.key.toLowerCase().contains(q) || s.description.toLowerCase().contains(q) || (s.envName ?? '').toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(serviceSettingsProvider(widget.serviceId));
    return SubPage(
      title: _service.name,
      fallbackRoute: '/admin/services',
      actions: <Widget>[IconButton(tooltip: 'Reload', icon: const Icon(Icons.refresh_rounded), onPressed: _reload)],
      body: value.when(
        skipLoadingOnReload: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(error: e, onRetry: _reload),
        data: (data) {
          final shown = data.settings.where(_matches).toList();
          final groups = <String>[];
          for (final s in shown) {
            if (!groups.contains(s.group)) groups.add(s.group);
          }
          // Switches first: they are what people come here to flip.
          groups.sort((a, b) => (a == 'Features' ? 0 : 1).compareTo(b == 'Features' ? 0 : 1));
          return PageBody(
            onRefresh: () async {
              _reload();
              await ref.read(serviceSettingsProvider(widget.serviceId).future);
            },
            children: <Widget>[
              _InfoCard(service: _service, data: data),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: PTextField(
                  label: 'Find a setting',
                  controller: _search,
                  hint: 'Name, address or .env variable',
                  prefixIcon: Icons.search_rounded,
                  onChanged: (v) => setState(() => _q = v),
                ),
              ),
              if (shown.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(child: Text('No setting matches "${_q.trim()}".', style: TextStyle(color: context.mutedColor))),
                ),
              for (final g in groups) ...<Widget>[
                SectionHeader(g),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: MenuGroup(
                    children: <Widget>[
                      for (final s in shown.where((x) => x.group == g))
                        _SettingTile(
                          setting: s,
                          busy: _busy.contains(s.key),
                          onToggle: (on) => _toggle(s, on),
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

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.service, required this.data});

  final PlatformService service;
  final ServiceSettings data;

  @override
  Widget build(BuildContext context) {
    final byKey = <String, String>{for (final s in data.settings) s.key: s.label};
    final waiting = data.pendingRestart.map((k) => byKey[k] ?? k).toList();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: PCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                const StatusPill('Online', color: Brand.success, dense: true),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    <String>[
                      if (data.startedAt != null) 'Running since ${formatDateTime(data.startedAt)}',
                      'up ${_uptime(data.uptimeSeconds)}',
                    ].join(', '),
                    style: TextStyle(fontSize: 12.5, color: context.mutedColor),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              <String>[
                plural(data.settings.length, 'setting'),
                if (data.profiles.isNotEmpty) 'profile ${data.profiles}',
                data.overrides == 0 ? 'nothing saved here, all from .env' : '${data.overrides} saved here',
              ].join(' · '),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
            const SizedBox(height: 6),
            Text(
              'A value saved here replaces the one in .env. "Use .env" puts the .env value back. Passwords, secrets and keys are not shown and stay in .env.',
              style: TextStyle(fontSize: 12.5, height: 1.4, color: context.mutedColor),
            ),
            if (waiting.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Icon(Icons.restart_alt_rounded, size: 18, color: Brand.warning),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Restart ${service.name} for these to apply: ${waiting.join(', ')}.',
                      style: const TextStyle(fontSize: 12.5, height: 1.4, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SettingTile extends StatelessWidget {
  const _SettingTile({required this.setting, required this.busy, required this.onToggle, required this.onEdit, required this.onReset});

  final RuntimeSetting setting;
  final bool busy;
  final ValueChanged<bool> onToggle;
  final VoidCallback onEdit;
  final VoidCallback onReset;

  String _shown(RuntimeSetting s) {
    final v = s.value;
    if (v == null || v.isEmpty) return 'Not set';
    return s.kind == 'choice' ? sentence(v) : v;
  }

  @override
  Widget build(BuildContext context) {
    final s = setting;
    final muted = TextStyle(fontSize: 12, height: 1.35, color: context.mutedColor);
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
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Text(s.label, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                      if (s.overridden) const StatusPill('Saved here', color: Brand.info, dense: true),
                      if (s.pendingRestart) const StatusPill('Restart needed', color: Brand.warning, dense: true),
                    ],
                  ),
                  if (s.description.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3), child: Text(s.description, style: muted)),
                  if (!s.isSwitch)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(_shown(s), maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      s.overridden
                          ? 'Saved${s.updatedBy == null ? '' : ' by ${s.updatedBy}'}${s.updatedAt == null ? '' : ' ${timeAgo(s.updatedAt)}'}. .env says: ${s.envValue == null || s.envValue!.isEmpty ? 'nothing' : s.envValue}'
                          : (s.envName != null ? 'From .env: ${s.envName}' : (s.isFeature ? 'On unless you turn it off here.' : 'Built in default.')),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: muted,
                    ),
                  ),
                  if (s.overridden)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: busy ? null : onReset,
                        style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 32), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                        child: const Text('Use .env value'),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (s.isSwitch)
              busy ? const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2))) : Switch(value: s.isOn, onChanged: onToggle)
            else
              Padding(padding: const EdgeInsets.only(top: 6), child: Icon(Icons.edit_outlined, size: 19, color: context.mutedColor)),
          ],
        ),
      ),
    );
  }
}
