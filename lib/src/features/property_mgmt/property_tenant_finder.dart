import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/brand.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/json_utils.dart';
import '../../data/repositories/property_repository.dart';
import '../shared/resource_view.dart' show Json, pick;

/// Adding a tenant without a form. The owner searches everyone who has an account, picks a person, and the tenant is
/// built from that person's own profile: name, phone, email, address and the verified identity document. A person whose
/// profile has no verified document yet cannot be added, and the screen says so.
class TenantFinder extends StatefulWidget {
  const TenantFinder({super.key, required this.repo});

  final PropertyRepository repo;

  @override
  State<TenantFinder> createState() => _TenantFinderState();
}

class _TenantFinderState extends State<TenantFinder> {
  final _query = TextEditingController();
  Timer? _debounce;
  List<Json>? _found;
  bool _searching = false;
  String? _error;
  String? _registeringId;

  /// Counts searches, so a slow answer to an old query never replaces the answer to the newest one.
  int _round = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _changed(String text) {
    _debounce?.cancel();
    final q = text.trim();
    if (q.length < 3) {
      _round++;
      setState(() {
        _found = null;
        _searching = false;
        _error = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(q));
  }

  Future<void> _search(String q) async {
    final round = ++_round;
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final res = await widget.repo.tenantCandidates(q);
      if (!mounted || round != _round) return;
      setState(() => _found = res);
    } catch (e) {
      if (!mounted || round != _round) return;
      setState(() => _error = ApiException.from(e).message);
    } finally {
      if (mounted && round == _round) setState(() => _searching = false);
    }
  }

  String _name(Json p) => pick(p, <String>['fullName'], 'This person');

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return 'P';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  Future<void> _tap(Json p) async {
    final name = _name(p);
    switch (pick(p, <String>['status'])) {
      case 'READY':
        final yes = await confirmDialog(
          context,
          title: 'Add $name as a tenant?',
          message: 'Their name, phone, email and verified ID are taken from their profile. There is nothing to fill in.',
          confirmLabel: 'Add tenant',
        );
        if (!yes || !mounted) return;
        await _register(p);
      case 'ALREADY_TENANT':
        showToast(context, '$name is already a tenant. Choose them when you create a lease.');
      default:
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('$name has not verified an ID'),
            content: const Text(
              'A profile is complete only after a national ID or driving licence has been verified, and only complete profiles can be added as tenants. '
              'Ask them to open their profile in the app and add a photo of their document, then search again.',
            ),
            actions: <Widget>[TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('OK'))],
          ),
        );
    }
  }

  Future<void> _register(Json p) async {
    final id = pick(p, <String>['userId']);
    setState(() => _registeringId = id);
    try {
      final tenant = await widget.repo.registerTenantFromProfile(id);
      if (!mounted) return;
      setState(() {
        p['status'] = 'ALREADY_TENANT';
        p['tenantId'] = pick(tenant, <String>['id']);
      });
      showToast(context, '${_name(p)} is now a tenant. You can choose them when you create a lease.');
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _registeringId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final found = _found;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: <Widget>[
        Text(
          'Search for the person by name, email or phone number. They need a Premisave account with a verified ID.',
          style: TextStyle(color: context.mutedColor, height: 1.4),
        ),
        const SizedBox(height: 14),
        PTextField(
          label: 'Search people',
          controller: _query,
          prefixIcon: Icons.search_rounded,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onChanged: _changed,
          suffix: _searching ? const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))) : null,
        ),
        const SizedBox(height: 14),
        if (_error != null) InlineMessage(_error!, kind: MessageKind.error),
        if (_error == null && found == null)
          const EmptyState(
            icon: Icons.person_search_outlined,
            title: 'Find a person',
            message: 'Type at least three letters. People who have not signed up yet need to create an account first.',
          ),
        if (_error == null && found != null && found.isEmpty && !_searching)
          const EmptyState(
            icon: Icons.search_off_rounded,
            title: 'Nobody found',
            message: 'Check the spelling, or ask the person to sign up and verify their ID.',
          ),
        if (found != null)
          for (final p in found)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _CandidateRow(
                name: _name(p),
                initials: _initials(_name(p)),
                imageUrl: str(p['profilePictureUrl']),
                contact: <String>[pick(p, <String>['email']), pick(p, <String>['phoneNumber'])].where((e) => e.isNotEmpty).join('  '),
                status: pick(p, <String>['status']),
                blacklisted: p['isBlacklisted'] == true,
                busy: _registeringId == pick(p, <String>['userId']),
                onTap: _registeringId == null ? () => _tap(p) : null,
              ),
            ),
      ],
    );
  }
}

class _CandidateRow extends StatelessWidget {
  const _CandidateRow({
    required this.name,
    required this.initials,
    required this.imageUrl,
    required this.contact,
    required this.status,
    required this.blacklisted,
    required this.busy,
    required this.onTap,
  });

  final String name;
  final String initials;
  final String? imageUrl;
  final String contact;
  final String status;
  final bool blacklisted;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      'READY' => ('Add', Brand.success),
      'ALREADY_TENANT' => ('Tenant', Brand.info),
      _ => ('ID not verified', Brand.warning),
    };
    return PCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: <Widget>[
          UserAvatar(initials: initials, imageUrl: imageUrl, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                if (contact.isNotEmpty) Text(contact, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: context.mutedColor)),
                if (blacklisted) const Padding(padding: EdgeInsets.only(top: 3), child: StatusPill('Blacklisted', color: Brand.danger, dense: true)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (busy)
            const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
          else
            StatusPill(label, color: color, dense: true),
        ],
      ),
    );
  }
}
