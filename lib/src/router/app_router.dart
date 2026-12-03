import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/widgets/widgets.dart';
import '../features/account/account_screen.dart';
import '../features/account/change_password_screen.dart';
import '../features/account/edit_profile_screen.dart';
import '../features/account/id_verification_screen.dart';
import '../features/account/location_screen.dart';
import '../features/account/profile_screen.dart';
import '../features/account/profile_views_screen.dart';
import '../features/account/settings_screen.dart';
import '../features/admin/admin_call_settings_screen.dart';
import '../features/wallet/gateway_control.dart';
import '../features/admin/admin_security_screen.dart';
import '../features/admin/admin_services_screen.dart';
import '../features/admin/admin_settings_screen.dart';
import '../features/admin/admin_storage_settings_screen.dart';
import '../features/admin/admin_edit_user_screen.dart';
import '../features/admin/admin_user_detail_screen.dart';
import '../features/admin/admin_users_screen.dart';
import '../features/admin/audit_event_screen.dart';
import '../features/admin/audit_screen.dart';
import '../features/application/application_hub_screen.dart';
import '../features/application/application_wizard_screen.dart';
import '../features/auth/forgot_password_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/resend_activation_screen.dart';
import '../features/auth/security_report_screen.dart';
import '../features/auth/signup_screen.dart';
import '../features/auth/splash_screen.dart';
import '../features/auth/token_password_screen.dart';
import '../features/auth/verify_screen.dart';
import '../features/auth/welcome_screen.dart';
import '../features/c2b/name_lookup_screen.dart';
import '../features/developer/developer_auth_page.dart';
import '../features/developer/developer_portal.dart';
import '../features/home/home_screen.dart';
import '../features/home/module_pages.dart';
import '../features/overview/role_overview_page.dart';
import '../features/listings/explore_screen.dart';
import '../features/maps/maps_screen.dart';
import '../features/maps/nav_target.dart';
import '../features/listings/listing_manage.dart';
import '../features/moderation/moderation_hub.dart';
import '../features/property_mgmt/property_hub.dart';
import '../features/property_mgmt/tenancy_hub.dart';
import '../features/technician/job_detail_screen.dart';
import '../features/technician/request_job_sheet.dart' show JobDraft;
import '../features/technician/technician_application_screen.dart';
import '../features/technician/technician_profile_screen.dart';
import '../features/technician/technician_review_screens.dart';
import '../features/technician/work_hub_screen.dart';
import '../features/shell/more_page.dart';
import '../features/wallet/finance_hub.dart';
import '../features/wallet/wallet_hub.dart';
import '../features/calls/call_details_screen.dart';
import '../features/calls/call_link_screen.dart';
import '../features/messenger/downloaded_files_screen.dart';
import '../features/messenger/group_info_screen.dart';
import '../features/messenger/group_invite_screen.dart';
import '../features/messenger/join_group_screen.dart';
import '../features/messenger/messenger_screen.dart';
import '../features/messenger/notifications_screen.dart';
import '../features/messenger/messenger_settings_screen.dart';
import '../features/messenger/new_chat_screen.dart';
import '../features/messenger/new_group_screen.dart';
import '../features/messenger/past_statuses_screen.dart';
import '../features/messenger/status_composer_screen.dart';
import '../features/messenger/status_insights_screen.dart';
import '../features/messenger/status_viewer_screen.dart';
import '../features/messenger/sound_settings_screen.dart';
import '../features/people/people_screen.dart';
import '../features/people/public_profile_screen.dart';
import '../features/security/device_detail_screen.dart';
import '../features/security/devices_screen.dart';
import '../features/security/security_center_screen.dart';
import '../features/security/security_events_screen.dart';
import '../features/security/sessions_screen.dart';
import '../features/security/sign_in_history_screen.dart';
import '../features/shell/app_shell.dart';
import '../features/ai/ai_screen.dart';
import '../features/ai/ai_settings_screen.dart';
import '../features/review/applications_hub.dart';
import '../features/review/review_detail_screen.dart';
import '../roles/permissions.dart';
import '../roles/role_registry.dart';
import '../state/developer_portal.dart';
import '../state/session_controller.dart';
import 'guards.dart';
import 'transitions.dart';

/// Pages anyone can open, signed in or not (links from emails land here).
const Set<String> _alwaysOpen = <String>{
  '/splash',
  '/verify',
  '/security-report',
  '/admin-invitation',
  '/reset-password',
  '/developers',
  '/verify-email',
  '/link-provider',
};

/// Pages that only make sense when signed out.
const Set<String> _signedOutOnly = <String>{
  '/welcome',
  '/login',
  '/signup',
  '/forgot-password',
  '/resend-activation',
};

bool _isAlwaysOpen(String loc) => _alwaysOpen.any((p) => loc == p || loc.startsWith('$p/'));

/// The developer portal pages, and the links in its emails, which are sent on to it.
bool _isDeveloperPage(String loc) =>
    loc == '/developers' || loc.startsWith('/developers/') || loc == '/verify-email' || loc == '/link-provider';

/// Bookings belong to clients. A home owner sees the bookings on their listings, under Listings.
String _bookingsHome(Ref ref) => ref.read(sessionProvider).role.can(Capability.useClientWorkspace) ? '/bookings' : '/listings';

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen<SessionState>(sessionProvider, (previous, next) {
    final changedStatus = previous?.status != next.status;
    final changedRole = previous?.user?.role != next.user?.role || previous?.role != next.role;
    if (changedStatus || changedRole) refresh.value++;
  });
  // Switching the developer portal off or on changes which pages may be opened.
  ref.listen<bool>(developerPortalProvider, (previous, next) {
    if (previous != next) refresh.value++;
  });
  ref.onDispose(refresh.dispose);

  String? redirect(BuildContext context, GoRouterState state) {
    final session = ref.read(sessionProvider);
    final loc = state.uri.path;

    if (session.status == SessionStatus.booting) return loc == '/splash' ? null : '/splash';
    // An administrator can switch the whole developer portal off. Then none of its pages open, signed in or not.
    if (_isDeveloperPage(loc) && !ref.read(developerPortalProvider)) return session.isSignedIn ? '/home' : '/welcome';
    if (_isAlwaysOpen(loc)) return null;

    if (!session.isSignedIn) {
      return _signedOutOnly.contains(loc) ? null : '/welcome';
    }
    if (_signedOutOnly.contains(loc) || loc == '/') return '/home';

    if (!canOpen(session.role, loc)) return '/home';
    return null;
  }

  final router = GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: redirect,
    errorBuilder: (context, state) => Scaffold(
      body: EmptyState(
        icon: Icons.travel_explore_rounded,
        title: 'Page not found',
        message: 'That page does not exist or has moved.',
        actionLabel: 'Go home',
        onAction: () => context.go('/home'),
      ),
    ),
    routes: <RouteBase>[
      GoRoute(path: '/', redirect: (_, __) => '/home'),
      // Group invite links and QR codes open the app here: https://premisave.com/join/CODE
      // Call links open the app here: https://premisave.com/call/CODE
      GoRoute(path: '/call/:code', redirect: (_, s) => '/messages/calls/join/${Uri.encodeComponent(s.pathParameters['code'] ?? '')}'),
      GoRoute(path: '/join/:code', redirect: (_, s) => '/messages/join/${Uri.encodeComponent(s.pathParameters['code'] ?? '')}'),
      GoRoute(path: '/splash', pageBuilder: (_, s) => fadePage(s, const SplashScreen())),
      GoRoute(path: '/welcome', pageBuilder: (_, s) => fadePage(s, const WelcomeScreen())),
      GoRoute(path: '/login', pageBuilder: (_, s) => fadePage(s, const LoginScreen())),
      GoRoute(path: '/signup', pageBuilder: (_, s) => fadePage(s, const SignupScreen())),
      GoRoute(path: '/forgot-password', pageBuilder: (_, s) => fadePage(s, const ForgotPasswordScreen())),
      GoRoute(
        path: '/reset-password',
        pageBuilder: (_, s) => fadePage(s, TokenPasswordScreen(mode: TokenPasswordMode.reset, token: s.uri.queryParameters['token'])),
      ),
      GoRoute(
        path: '/admin-invitation',
        pageBuilder: (_, s) => fadePage(s, TokenPasswordScreen(mode: TokenPasswordMode.adminInvitation, token: s.uri.queryParameters['token'])),
      ),
      GoRoute(path: '/verify', pageBuilder: (_, s) => fadePage(s, VerifyScreen(token: s.uri.queryParameters['token']))),
      GoRoute(path: '/verify/:token', pageBuilder: (_, s) => fadePage(s, VerifyScreen(token: s.pathParameters['token']))),
      GoRoute(path: '/resend-activation', pageBuilder: (_, s) => fadePage(s, ResendActivationScreen(email: s.uri.queryParameters['email']))),
      // The developer portal has its own accounts and works signed in or out of Premisave. Its emails link here.
      GoRoute(path: '/developers', pageBuilder: (_, s) => fadePage(s, const DeveloperPortalPage())),
      GoRoute(path: '/developers/verify-email', pageBuilder: (_, s) => fadePage(s, DeveloperVerifyEmailPage(token: s.uri.queryParameters['token']))),
      // The "secure my account" link in the developer emails. The sign in page has the forgot password button.
      GoRoute(path: '/developers/link-provider', pageBuilder: (_, s) => fadePage(s, DeveloperLinkProviderPage(token: s.uri.queryParameters['token']))),
      GoRoute(path: '/developers/forgot-password', redirect: (_, __) => '/developers'),
      GoRoute(path: '/developers/reset-password', pageBuilder: (_, s) => fadePage(s, DeveloperResetPasswordPage(token: s.uri.queryParameters['token']))),
      GoRoute(path: '/link-provider', redirect: (_, s) => '/developers/link-provider${s.uri.hasQuery ? '?${s.uri.query}' : ''}'),
      GoRoute(path: '/verify-email', redirect: (_, s) => '/developers/verify-email${s.uri.hasQuery ? '?${s.uri.query}' : ''}'),
      GoRoute(path: '/security-report', pageBuilder: (_, s) => fadePage(s, SecurityReportScreen(token: s.uri.queryParameters['token']))),
      ShellRoute(
        builder: (context, state, child) => AppShell(location: state.uri.path, child: child),
        routes: <RouteBase>[
          GoRoute(
            path: '/home',
            pageBuilder: (_, s) => tabPage(s, const HomeScreen()),
            routes: <RouteBase>[
              GoRoute(path: 'overview', pageBuilder: (_, s) => detailPage(s, const RoleOverviewPage())),
              GoRoute(path: 'bookings', redirect: (_, __) => _bookingsHome(ref)),
              GoRoute(path: 'payments', redirect: (_, __) => '/wallet'),
              GoRoute(path: 'transactions', redirect: (_, __) => '/wallet'),
              GoRoute(path: 'wishlists', redirect: (_, __) => _bookingsHome(ref)),
              GoRoute(path: 'properties', redirect: (_, __) => '/property'),
              GoRoute(path: 'listings', redirect: (_, __) => '/listings'),
              GoRoute(path: 'tenancy', redirect: (_, __) => '/tenancy'),
              GoRoute(path: 'developer', redirect: (_, __) => '/developers'),
              GoRoute(path: 'lookup', redirect: (_, __) => '/lookup'),
              GoRoute(path: 'messages', redirect: (_, __) => '/messages'),
              GoRoute(path: 'about', pageBuilder: (_, s) => detailPage(s, const ModulePage(module: AppModule.about))),
              GoRoute(path: 'contact', pageBuilder: (_, s) => detailPage(s, const ModulePage(module: AppModule.contact))),
            ],
          ),
          GoRoute(
            path: '/messages',
            pageBuilder: (_, s) => tabPage(s, const MessengerScreen()),
            routes: <RouteBase>[
              GoRoute(path: 'chat/:id', pageBuilder: (_, s) => tabPage(s, MessengerScreen(chatId: s.pathParameters['id']))),
              GoRoute(path: 'new', pageBuilder: (_, s) => detailPage(s, const NewChatScreen())),
              GoRoute(path: 'new-group', pageBuilder: (_, s) => detailPage(s, const NewGroupScreen())),
              GoRoute(path: 'group/:id', pageBuilder: (_, s) => detailPage(s, GroupInfoScreen(groupId: s.pathParameters['id'] ?? ''))),
              GoRoute(path: 'group/:id/invite', pageBuilder: (_, s) => detailPage(s, GroupInviteScreen(groupId: s.pathParameters['id'] ?? ''))),
              GoRoute(path: 'notifications', pageBuilder: (_, s) => detailPage(s, const NotificationsScreen())),
              GoRoute(path: 'settings', pageBuilder: (_, s) => detailPage(s, const MessengerSettingsScreen())),
              GoRoute(path: 'settings/downloads', pageBuilder: (_, s) => detailPage(s, const DownloadedFilesScreen())),
              GoRoute(path: 'settings/sounds', pageBuilder: (_, s) => detailPage(s, const SoundSettingsScreen())),
              GoRoute(path: 'calls/details/:id', pageBuilder: (_, s) => detailPage(s, CallDetailsScreen(callId: s.pathParameters['id'] ?? ''))),
              GoRoute(path: 'calls/join/:code', pageBuilder: (_, s) => detailPage(s, CallLinkScreen(code: s.pathParameters['code'] ?? ''))),
              GoRoute(path: 'join', pageBuilder: (_, s) => detailPage(s, const JoinGroupScreen())),
              GoRoute(path: 'join/:code', pageBuilder: (_, s) => detailPage(s, JoinGroupScreen(code: s.pathParameters['code']))),
              GoRoute(path: 'status/new', pageBuilder: (_, s) => detailPage(s, const StatusComposerScreen())),
              GoRoute(path: 'status/past', pageBuilder: (_, s) => detailPage(s, const PastStatusesScreen())),
              GoRoute(path: 'status/mine', pageBuilder: (_, s) => detailPage(s, const StatusViewerScreen(userId: '', mine: true))),
              GoRoute(path: 'status/user/:id', pageBuilder: (_, s) => detailPage(s, StatusViewerScreen(userId: s.pathParameters['id'] ?? ''))),
              GoRoute(path: 'status/:id/insights', pageBuilder: (_, s) => detailPage(s, StatusInsightsScreen(statusId: s.pathParameters['id'] ?? ''))),
            ],
          ),
          GoRoute(path: '/explore', pageBuilder: (_, s) => tabPage(s, const ExploreScreen())),
          // /maps, or /maps?lat=-1.29&lng=36.82&name=Home to open on a place (add directions=false to only show it).
          GoRoute(
            path: '/maps',
            pageBuilder: (_, s) {
              final q = s.uri.queryParameters;
              final target = NavTarget.ofRow(<String, dynamic>{'latitude': q['lat'], 'longitude': q['lng'], 'name': q['name']});
              return tabPage(s, MapsScreen(key: ValueKey<String>(s.uri.toString()), destination: target, directions: q['directions'] != 'false'));
            },
          ),
          GoRoute(path: '/more', pageBuilder: (_, s) => tabPage(s, const MorePage())),
          GoRoute(path: '/ai', pageBuilder: (_, s) => tabPage(s, const AiScreen())),
          GoRoute(path: '/bookings', pageBuilder: (_, s) => tabPage(s, const ClientBookingsHub())),
          GoRoute(path: '/wallet', pageBuilder: (_, s) => tabPage(s, const WalletHub())),
          GoRoute(path: '/listings', pageBuilder: (_, s) => tabPage(s, const OwnerListingsHub())),
          GoRoute(path: '/property', pageBuilder: (_, s) => tabPage(s, const OwnerPropertyHub())),
          GoRoute(path: '/tenancy', pageBuilder: (_, s) => tabPage(s, const TenancyHub())),
          GoRoute(path: '/work', pageBuilder: (_, s) => tabPage(s, const WorkHubScreen())),
          GoRoute(path: '/repairs', pageBuilder: (_, s) => tabPage(s, const RepairsHubScreen())),
          GoRoute(path: '/jobs/:id', pageBuilder: (_, s) => detailPage(s, JobDetailScreen(jobId: s.pathParameters['id']!))),
          GoRoute(
            path: '/technicians',
            pageBuilder: (_, s) => detailPage(s, TechnicianFinderPage(draft: JobDraft.fromQuery(s.uri.queryParameters))),
            routes: <RouteBase>[
              GoRoute(
                path: ':id',
                pageBuilder: (_, s) => detailPage(
                  s,
                  TechnicianProfileScreen(userId: s.pathParameters['id']!, draft: JobDraft.fromQuery(s.uri.queryParameters)),
                ),
              ),
            ],
          ),
          GoRoute(path: '/technician-application', pageBuilder: (_, s) => detailPage(s, const TechnicianApplicationScreen())),
          GoRoute(
            path: '/technician-review',
            pageBuilder: (_, s) => tabPage(s, const ApplicationsHub(initialTab: ApplicationsTab.technicians)),
            routes: <RouteBase>[
              GoRoute(path: ':id', pageBuilder: (_, s) => detailPage(s, TechnicianReviewDetail(applicationId: s.pathParameters['id']!))),
            ],
          ),
          GoRoute(path: '/finance', pageBuilder: (_, s) => tabPage(s, const FinanceHub())),
          GoRoute(path: '/moderation', pageBuilder: (_, s) => tabPage(s, const ModerationHub())),
          GoRoute(
            path: '/lookup',
            pageBuilder: (_, s) => detailPage(s, const SubPage(title: 'M-Pesa name lookup', body: NameLookupScreen(), fallbackRoute: '/more')),
          ),
          GoRoute(
            path: '/application',
            pageBuilder: (_, s) => tabPage(s, const ApplicationHubScreen()),
            routes: <RouteBase>[
              GoRoute(path: ':id', pageBuilder: (_, s) => detailPage(s, ApplicationWizardScreen(applicationId: s.pathParameters['id']!))),
            ],
          ),
          GoRoute(
            path: '/people',
            pageBuilder: (_, s) => tabPage(s, const PeopleScreen()),
            routes: <RouteBase>[
              GoRoute(path: ':id', pageBuilder: (_, s) => detailPage(s, PublicProfileScreen(userId: s.pathParameters['id']!))),
            ],
          ),
          GoRoute(
            path: '/account',
            pageBuilder: (_, s) => tabPage(s, const AccountScreen()),
            routes: <RouteBase>[
              GoRoute(path: 'profile', pageBuilder: (_, s) => detailPage(s, const ProfileScreen())),
              GoRoute(path: 'profile/edit', pageBuilder: (_, s) => detailPage(s, const EditProfileScreen())),
              GoRoute(path: 'profile/identity', pageBuilder: (_, s) => detailPage(s, const IdVerificationScreen())),
              GoRoute(path: 'password', pageBuilder: (_, s) => detailPage(s, const ChangePasswordScreen())),
              GoRoute(path: 'location', pageBuilder: (_, s) => detailPage(s, const LocationScreen())),
              GoRoute(path: 'settings', pageBuilder: (_, s) => detailPage(s, const SettingsScreen())),
              GoRoute(path: 'views', pageBuilder: (_, s) => detailPage(s, const ProfileViewsScreen())),
              GoRoute(
                path: 'security',
                pageBuilder: (_, s) => detailPage(s, const SecurityCenterScreen()),
                routes: <RouteBase>[
                  GoRoute(path: 'sessions', pageBuilder: (_, s) => detailPage(s, const SessionsScreen())),
                  GoRoute(path: 'devices', pageBuilder: (_, s) => detailPage(s, const DevicesScreen())),
                  GoRoute(path: 'devices/:id', pageBuilder: (_, s) => detailPage(s, DeviceDetailScreen(deviceId: s.pathParameters['id']!))),
                  GoRoute(path: 'history', pageBuilder: (_, s) => detailPage(s, const SignInHistoryScreen())),
                  GoRoute(path: 'events', pageBuilder: (_, s) => detailPage(s, const SecurityEventsScreen())),
                ],
              ),
            ],
          ),
          GoRoute(
            path: '/staff',
            pageBuilder: (_, s) => tabPage(s, const ApplicationsHub(initialTab: ApplicationsTab.homeOwners)),
            routes: <RouteBase>[
              GoRoute(path: ':id', pageBuilder: (_, s) => detailPage(s, ReviewDetailScreen(applicationId: s.pathParameters['id']!))),
            ],
          ),
          GoRoute(path: '/admin', redirect: (_, __) => '/admin/users'),
          GoRoute(
            path: '/admin/users',
            pageBuilder: (_, s) => tabPage(s, const AdminUsersScreen()),
            routes: <RouteBase>[
              GoRoute(
                path: ':id',
                pageBuilder: (_, s) => detailPage(s, AdminUserDetailScreen(userId: s.pathParameters['id']!)),
                routes: <RouteBase>[
                  GoRoute(path: 'edit', pageBuilder: (_, s) => detailPage(s, AdminEditUserScreen(userId: s.pathParameters['id']!))),
                ],
              ),
            ],
          ),
          GoRoute(path: '/admin/security', pageBuilder: (_, s) => tabPage(s, const AdminSecurityScreen())),
          GoRoute(path: '/admin/settings', pageBuilder: (_, s) => tabPage(s, const AdminSettingsScreen())),
          GoRoute(path: '/admin/calls', pageBuilder: (_, s) => detailPage(s, const AdminCallSettingsScreen())),
          GoRoute(path: '/admin/gateways', pageBuilder: (_, s) => detailPage(s, const GatewayControlScreen())),
          GoRoute(
            path: '/admin/services',
            pageBuilder: (_, s) => detailPage(s, const AdminServicesScreen()),
            routes: <RouteBase>[
              GoRoute(path: ':id', pageBuilder: (_, s) => detailPage(s, ServiceSettingsScreen(serviceId: s.pathParameters['id']!))),
            ],
          ),
          GoRoute(path: '/admin/ai', pageBuilder: (_, s) => detailPage(s, const AiSettingsScreen())),
          GoRoute(path: '/admin/storage', pageBuilder: (_, s) => detailPage(s, const AdminStorageSettingsScreen())),
          GoRoute(
            path: '/admin/audit',
            pageBuilder: (_, s) => tabPage(
              s,
              AuditScreen(
                userId: s.uri.queryParameters['userId'],
                q: s.uri.queryParameters['q'],
                type: s.uri.queryParameters['type'],
                ip: s.uri.queryParameters['ip'],
                severity: s.uri.queryParameters['severity'],
                staff: s.uri.queryParameters['group'] == 'staff',
                range: s.uri.queryParameters['range'],
              ),
            ),
            routes: <RouteBase>[
              GoRoute(path: ':id', pageBuilder: (_, s) => detailPage(s, AuditEventScreen(eventId: s.pathParameters['id']!))),
            ],
          ),
        ],
      ),
    ],
  );

  ref.onDispose(router.dispose);
  return router;
});
