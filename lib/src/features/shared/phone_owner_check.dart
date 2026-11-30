import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/brand.dart';
import '../../state/providers.dart';
import 'resource_view.dart';

/// A "Verify name" button for a box where someone types an M-Pesa number. It asks Safaricom (B2C Hakikisha) for the name
/// registered on the number and shows it, partly hidden by Safaricom for the owner's privacy, so a number is confirmed
/// before money is sent to it or it is saved.
///
/// It reads the box through [controller], so it works under any text box, and it forgets the answer as soon as the
/// number changes.
class PhoneOwnerCheck extends ConsumerStatefulWidget {
  const PhoneOwnerCheck({super.key, required this.controller});

  final TextEditingController controller;

  @override
  ConsumerState<PhoneOwnerCheck> createState() => _PhoneOwnerCheckState();
}

class _PhoneOwnerCheckState extends ConsumerState<PhoneOwnerCheck> {
  bool _busy = false;
  Json? _answer;
  String? _problem;
  String _checked = '';

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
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

  @override
  Widget build(BuildContext context) {
    final answer = _answer;
    final problem = _problem;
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
          if (answer != null) _Found(answer: answer, onAgain: _busy ? null : _check),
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
