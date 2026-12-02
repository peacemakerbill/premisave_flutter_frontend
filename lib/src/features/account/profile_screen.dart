import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/brand.dart';
import '../../core/widgets/widgets.dart';
import '../../state/data_providers.dart';
import '../../state/session_controller.dart';
import '../../core/theme/palette.dart';
import '../people/profile_header.dart';
import 'profile_completeness.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).user;
    final stats = ref.watch(myStatsProvider);

    return SubPage(
      title: 'Profile',
      fallbackRoute: '/account',
      actions: <Widget>[
        IconButton(
          tooltip: 'Edit profile',
          icon: const Icon(Icons.edit_outlined),
          onPressed: () => context.push('/account/profile/edit'),
        ),
      ],
      body: user == null
          ? const LoadingState()
          : PageBody(
              onRefresh: () => ref.read(sessionProvider.notifier).refreshUser(),
              maxWidth: 720,
              children: <Widget>[
                const ProfileIncompleteBanner(),
                ProfileHeader(
                  name: user.fullName,
                  initials: user.initials,
                  avatarUrl: user.profilePictureUrl,
                  coverUrl: user.coverPhotoUrl,
                  username: user.username,
                  chips: <Widget>[
                    StatusPill(user.role.label, color: context.pal.accent),
                    StatusPill(user.verified ? 'Email verified' : 'Email not verified', color: user.verified ? Brand.success : Brand.warning),
                  ],
                  onChangeCover: () => changeMyCover(context, ref),
                  onRemoveCover: () => removeMyCover(context, ref),
                ),
                const SizedBox(height: 20),
                stats.maybeWhen(
                  data: (s) => ResponsiveWrap(
                    minItemWidth: 140,
                    children: <Widget>[
                      StatTile(label: 'Followers', value: '${(s.followers ?? 0).toInt()}', icon: Icons.group_outlined),
                      StatTile(label: 'Likes', value: '${(s.likes ?? 0).toInt()}', icon: Icons.favorite_border_rounded, tint: Brand.danger),
                      StatTile(label: 'Reviews', value: '${(s.reviews ?? 0).toInt()}', icon: Icons.star_outline_rounded, tint: Brand.warning),
                    ],
                  ),
                  orElse: () => const SizedBox.shrink(),
                ),
                const SectionHeader('Details'),
                PCard(
                  child: Column(
                    children: <Widget>[
                      InfoRow('Email', user.email, icon: Icons.mail_outline_rounded),
                      InfoRow('Phone', user.phoneNumber, icon: Icons.phone_outlined),
                      InfoRow('Address', <String>[user.address1, user.address2].where((e) => e.isNotEmpty).join(', '), icon: Icons.home_outlined),
                      InfoRow('Country', user.country, icon: Icons.public_rounded),
                    ],
                  ),
                ),
                const SectionHeader('Identity'),
                const IdentityCard(),
                const SizedBox(height: 18),
                PButton(label: 'Edit profile', icon: Icons.edit_outlined, expand: true, onPressed: () => context.push('/account/profile/edit')),
              ],
            ),
    );
  }
}
