import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/p_tab_bar.dart';
import '../../state/providers.dart';
import '../../state/service_providers.dart';
import 'merchant_application_view.dart';
import 'merchant_apply.dart';
import '../shared/resource_view.dart';

export 'linked_accounts.dart' show LinkedAccountsTab;

// ------------------------------------------------------- consents, merchants

/// Payments that apps and businesses ask your wallet to make. You approve, decline or revoke each one.
class ConsentsTab extends ConsumerStatefulWidget {
  const ConsentsTab({super.key});

  @override
  ConsumerState<ConsentsTab> createState() => _ConsentsTabState();
}

class _ConsentsTabState extends ConsumerState<ConsentsTab> {
  int _bump = 0;

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(walletRepositoryProvider);
    String id(Json m) => pick(m, <String>['id']);
    void changed() {
      ref.invalidate(walletProvider);
      ref.invalidate(walletTransactionsProvider);
      if (mounted) setState(() => _bump++);
    }

    return ResourceSection(
      refreshKey: _bump,
      load: () async {
        try {
          return await repo.consents();
        } on ApiException catch (e) {
          // The wallet service answers 404 when payment requests are not switched on (COMMERCIAL_PREMISAVE_ENABLED).
          if (e.isNotFound) return <Map<String, dynamic>>[];
          rethrow;
        }
      },
      intro: 'A business can ask to charge your wallet. Nothing is taken until you approve.',
      emptyTitle: 'No requests',
      emptyMessage: 'Payment requests from businesses show here.',
      emptyIcon: Icons.fact_check_outlined,
      row: RowView(
        icon: Icons.fact_check_outlined,
        title: (m) => pick(m, <String>['merchant', 'merchantName'], 'Payment request'),
        subtitle: (m) => pick(m, <String>['description', 'kind']),
        status: (m) => pick(m, <String>['status']),
        trailing: (m) {
          final text = pick(m, <String>['amountUsd', 'maxPerChargeUsd']);
          final value = double.tryParse(text);
          return value == null ? null : formatMoney(value);
        },
      ),
      itemActions: <ItemAction>[
        ItemAction(
          'Approve',
          Icons.check_circle_outline_rounded,
          visible: (m) => pick(m, <String>['status']) == 'PENDING',
          confirm: 'Allow this payment from your wallet?',
          run: (m, _) async {
            await repo.approveConsent(id(m));
            changed();
          },
          done: 'Approved',
        ),
        ItemAction(
          'Decline',
          Icons.cancel_outlined,
          danger: true,
          visible: (m) => pick(m, <String>['status']) == 'PENDING',
          confirm: 'Decline this payment request?',
          run: (m, _) async {
            await repo.declineConsent(id(m));
            changed();
          },
          done: 'Declined',
        ),
        ItemAction(
          'Revoke',
          Icons.block_rounded,
          danger: true,
          visible: (m) => pick(m, <String>['status']) == 'APPROVED',
          confirm: 'Take back the permission you gave?',
          run: (m, _) async {
            await repo.revokeConsent(id(m));
            changed();
          },
          done: 'Revoked',
        ),
      ],
    );
  }
}

/// Business applications for payment accepting and the merchant numbers that came out of them. A person can start an
/// application here, finish it and submit it, the same as from the Developers portal.
class MerchantTab extends ConsumerStatefulWidget {
  const MerchantTab({super.key});

  @override
  ConsumerState<MerchantTab> createState() => _MerchantTabState();
}

class _MerchantTabState extends ConsumerState<MerchantTab> {
  int _refresh = 0;

  void _changed() {
    if (mounted) setState(() => _refresh++);
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(walletRepositoryProvider);
    return DefaultTabController(
      length: 2,
      child: Column(
        children: <Widget>[
          const PTabBar(tabs: <Tab>[Tab(text: 'Applications'), Tab(text: 'Merchant numbers')]),
          Expanded(
            child: TabBarView(
              children: <Widget>[
                ResourceSection(
                  load: repo.merchantApplications,
                  refreshKey: _refresh,
                  detail: (m) => loadMerchantApplication(repo, m),
                  intro: 'Apply for a merchant number to accept payments. Once an application is approved its merchant number shows on its card.',
                  emptyTitle: 'No applications',
                  emptyMessage: 'Start one to get a merchant number.',
                  emptyIcon: Icons.storefront_outlined,
                  headerActions: <ItemAction>[applyForMerchantAction(repo, _changed)],
                  itemActions: merchantApplicationActions(repo, _changed),
                  // The header shows the applicant, the files, the steps and the timeline, so the plain list leaves them out.
                  hidden: const <String>{
                    'applicant',
                    'applicantName',
                    'applicantEmail',
                    'applicantRole',
                    'submittedVia',
                    'documents',
                    'timeline',
                    'progress',
                    'editable',
                    'source',
                    'requiredDocuments',
                    'pendingDocuments',
                    'missingItems',
                    'returnItems',
                    'missing',
                    'readyToSubmit',
                    'productionStatus',
                  },
                  row: RowView(
                    icon: Icons.storefront_outlined,
                    title: (m) => pick(m, <String>['businessName', 'tradingName', 'name'], 'Application'),
                    subtitle: (m) => <String>[sentence(pick(m, <String>['status'])), pick(m, <String>['country'])].where((e) => e.isNotEmpty).join(' - '),
                    status: (m) => pick(m, <String>['status']),
                    header: (context, m) => ApplicationHeader(m),
                    card: merchantApplicationCard,
                  ),
                ),
                ResourceSection(
                  load: repo.merchantNumbers,
                  refreshKey: _refresh,
                  emptyTitle: 'No merchant numbers',
                  emptyIcon: Icons.pin_outlined,
                  row: RowView(
                    icon: Icons.pin_outlined,
                    title: (m) => pick(m, <String>['merchantNumber', 'number', 'shortcode', 'tillNumber'], 'Number'),
                    subtitle: (m) => pick(m, <String>['businessName', 'type', 'description']),
                    status: (m) => pick(m, <String>['status']),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
