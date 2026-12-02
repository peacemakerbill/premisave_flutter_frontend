import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/brand.dart';
import '../../state/providers.dart';
import '../../state/session_controller.dart';
import 'name_match.dart';
import 'resource_view.dart';

/// Whose number a box is for, which decides what the answer is compared with.
enum OwnerIs {
  /// The person's own number: the answer is compared with the name on their account.
  you,

  /// Someone else's number, such as a payout: the person may type the name they expect, and the answer is compared with that.
  other,
}

/// A "Verify name" button for a box where someone types an M-Pesa number. It asks Safaricom (B2C Hakikisha) for the name
/// registered on the number and shows it, partly hidden by Safaricom for the owner's privacy, so a number is confirmed
/// before money is sent to it or it is saved.
///
/// It reads the box through [controller], so it works under any text box, and it forgets the answer as soon as the
/// number changes.
///
/// Safaricom hides most of the name, so the full name is never shown. Instead the answer is compared with a name the
/// person knows: their own account name for [OwnerIs.you], or a name they type for [OwnerIs.other].
class PhoneOwnerCheck extends ConsumerStatefulWidget {
  const PhoneOwnerCheck({super.key, required this.controller, this.ownerIs = OwnerIs.other});

  final TextEditingController controller;
  final OwnerIs ownerIs;

  @override
  ConsumerState<PhoneOwnerCheck> createState() => _PhoneOwnerCheckState();
}

class _PhoneOwnerCheckState extends ConsumerState<PhoneOwnerCheck> {
  bool _busy = false;
  Json? _answer;
  String? _problem;
  String _checked = '';
  final TextEditingController _expected = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    _expected.addListener(_typed);
  }

  void _typed() {
    if (_answer != null && mounted) setState(() {});
  }

  @override
  void didUpdateWidget(PhoneOwnerCheck old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _expected.dispose();
    super.dispose();
  }

  void _changed() {
    if ((_answer != null || _problem != null) && widget.controller.text.trim() != _checked) {
      setState(() {
        _answer = null;
        _problem = null;
      });
    }
  }

  Future<void> _check() async {
    final number = widget.controller.text.trim();
    final digits = number.replaceAll(RegExp(r'[\s+]'), '');
    if (digits.isEmpty) {
      setState(() => _problem = 'Type the number first, then verify it.');
      return;
    }
    if (!RegExp(r'^[0-9]{9,15}$').hasMatch(digits)) {
      setState(() => _problem = 'That does not look like a phone number. Use a format such as 07XXXXXXXX or 2547XXXXXXXX.');
      return;
    }
    setState(() {
      _busy = true;
      _problem = null;
      _answer = null;
      _checked = number;
    });
    try {
      final answer = await ref.read(walletRepositoryProvider).checkPhoneOwner(number);
      if (!mounted) return;
      setState(() {
        if (answer['found'] == true) {
          _answer = answer;
        } else {
          _problem = '${answer['message'] ?? 'The name for this number could not be confirmed.'}';
        }
      });
    } catch (e) {
      if (mounted) setState(() => _problem = ApiException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The name on the signed in account, written out.
  String _accountName() {
    final u = ref.read(sessionProvider).user;
    if (u == null) return '';
    return <String>[u.firstName, u.middleName, u.lastName].where((p) => p.trim().isNotEmpty).join(' ');
  }

  /// How the answer compares with the name the person knows. Null when there is nothing to compare with.
  Widget? _comparison(BuildContext context, Json answer) {
    final String known = widget.ownerIs == OwnerIs.you ? _accountName() : _expected.text.trim();
    if (known.isEmpty) return null;
    final fits = nameFitsMasked(
      known,
      first: pick(answer, <String>['firstName']),
      middle: pick(answer, <String>['middleName']),
      last: pick(answer, <String>['lastName']),
    );
    final String text;
    if (widget.ownerIs == OwnerIs.you) {
      text = fits ? 'Matches the name on your account.' : 'Does not match the name on your account ($known). Check that this number is yours.';
    } else {
      text = fits ? 'Fits the name you typed.' : 'Does not fit the name you typed. Check the number before you continue.';
    }
    final color = fits ? Brand.success : Brand.warning;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.op(0.12),
        borderRadius: BorderRadius.circular(context.radius(12)),
        border: Border.all(color: color.op(0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(fits ? Icons.check_circle_outline_rounded : Icons.warning_amber_rounded, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13, height: 1.35, fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final answer = _answer;
    final problem = _problem;
    final comparison = answer == null ? null : _comparison(context, answer);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (answer == null)
            Row(
              children: <Widget>[
                OutlinedButton.icon(
                  onPressed: _busy ? null : _check,
                  icon: _busy
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.verified_user_outlined, size: 18),
                  label: Text(_busy ? 'Checking' : 'Verify name'),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text('Shows the name M-Pesa has for this number.', style: TextStyle(fontSize: 12, color: context.mutedColor))),
              ],
            ),
          if (widget.ownerIs == OwnerIs.other)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: TextField(
                controller: _expected,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Name of the owner (optional)',
                  helperText: 'Type who you expect it to be and you will be told if it fits.',
                  isDense: true,
                ),
              ),
            ),
          if (answer != null) Padding(padding: EdgeInsets.only(top: widget.ownerIs == OwnerIs.other ? 10 : 0), child: _Found(answer: answer, onAgain: _busy ? null : _check)),
          if (comparison != null) comparison,
          if (problem != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Brand.warning.op(0.12),
                borderRadius: BorderRadius.circular(context.radius(12)),
                border: Border.all(color: Brand.warning.op(0.4)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Icon(Icons.info_outline_rounded, size: 18, color: Brand.warning),
                  const SizedBox(width: 10),
                  Expanded(child: Text(problem, style: const TextStyle(fontSize: 13, height: 1.35))),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Found extends StatelessWidget {
  const _Found({required this.answer, required this.onAgain});

  final Json answer;
  final VoidCallback? onAgain;

  @override
  Widget build(BuildContext context) {
    final name = pick(answer, <String>['displayName']);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 12, 6, 12),
      decoration: BoxDecoration(
        color: Brand.success.op(0.10),
        borderRadius: BorderRadius.circular(context.radius(12)),
        border: Border.all(color: Brand.success.op(0.4)),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.verified_rounded, color: Brand.success),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Registered to', style: TextStyle(fontSize: 11.5, color: context.mutedColor, fontWeight: FontWeight.w600)),
                Text(name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text('M-Pesa hides part of the name to protect its owner.', style: TextStyle(fontSize: 11.5, color: context.mutedColor)),
              ],
            ),
          ),
          IconButton(tooltip: 'Check again', onPressed: onAgain, icon: const Icon(Icons.refresh_rounded, size: 20)),
        ],
      ),
    );
  }
}
