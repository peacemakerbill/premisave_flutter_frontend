import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/widgets.dart';
import '../../roles/role.dart';
import '../../state/session_controller.dart';

/// Lets a home owner or a technician use the app as a client and come back, the way a Fiverr seller can switch to buying.
/// It shows nothing for any other account. Only the dashboard changes: the account keeps its role.
class RoleSwitchTile extends ConsumerWidget {
  const RoleSwitchTile({super.key});

  static String _ownDashboard(Role role) => role == Role.technician ? 'technician' : 'home owner';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    if (!session.canSwitchView) return const SizedBox.shrink();
    final inClient = session.inClientView;
    final own = _ownDashboard(session.ownRole);
    return MenuTile(
      icon: Icons.swap_horiz_rounded,
      title: inClient ? 'Switch to your $own dashboard' : 'Switch to the client dashboard',
      subtitle: inClient
          ? 'You are using Premisave as a client. Go back to your $own tools.'
          : 'Book stays, pay rent and hire technicians like a client. You can switch back at any time.',
      onTap: () async {
        await ref.read(sessionProvider.notifier).setClientView(!inClient);
        if (!context.mounted) return;
        context.go('/home');
        showToast(context, inClient ? 'Back on your $own dashboard' : 'Now on the client dashboard');
      },
    );
  }
}

/// Whether the switch applies to this account, so a screen can add a heading only when there is something under it.
bool canSwitchDashboard(WidgetRef ref) => ref.watch(sessionProvider.select((s) => s.canSwitchView));
