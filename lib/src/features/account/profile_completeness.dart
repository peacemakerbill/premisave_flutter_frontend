import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/brand.dart';
import '../../core/widgets/widgets.dart';
import '../../state/session_controller.dart';
import 'id_verification_screen.dart' show maskedNumber;

/// A warning that shows only while the profile is incomplete: what is missing, and a button that goes to the right place.
/// A profile is complete with a name, a phone number and a verified identity document.
class ProfileIncompleteBanner extends ConsumerWidget {
  const ProfileIncompleteBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).user;
    if (user == null || user.profileComplete) return const SizedBox.shrink();
    final missing = user.missingProfileItems;
    // The identity page when that is the only thing left, the profile form when a name or phone number is missing too.
    final onlyId = !user.idVerified && missing.every((m) => m.toLowerCase().startsWith('identity'));
    final text = missing.isEmpty ? 'Your profile is incomplete.' : 'Your profile is incomplete. Still needed: ${missing.join(', ')}.';
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: InlineMessage(
        text,
        kind: MessageKind.warning,
        actionLabel: onlyId ? 'Verify my ID' : 'Edit profile',
        onAction: () => context.push(onlyId ? '/account/profile/identity' : '/account/profile/edit'),
      ),
    );
  }
}

/// The identity document on the profile: verified with the kind and the last four characters, or not yet, with a button.
class IdentityCard extends ConsumerWidget {
  const IdentityCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).user;
    if (user == null) return const SizedBox.shrink();
    final verified = user.idVerified;
    final color = verified ? Brand.success : Brand.warning;
    return PCard(
      onTap: () => context.push('/account/profile/identity'),
      child: Row(
        children: <Widget>[
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: color.op(0.12), shape: BoxShape.circle),
            child: Icon(verified ? Icons.verified_user_rounded : Icons.badge_outlined, color: color),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(verified ? 'Identity verified' : 'Identity not verified', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                const SizedBox(height: 2),
                Text(
                  verified
                      ? <String>[user.idTypeLabel, if (user.idNumber.isNotEmpty) maskedNumber(user.idNumber)].join('  ')
                      : 'Add a photo of your national ID or driving licence to complete your profile.',
                  style: TextStyle(fontSize: 13, height: 1.35, color: context.mutedColor),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: context.mutedColor),
        ],
      ),
    );
  }
}
