import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/palette.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/listing_models.dart';
import '../../../data/models/wallet_models.dart';
import '../../../roles/role.dart';
import '../../../state/overview_providers.dart';
import '../../../state/providers.dart';
import '../../../state/session_controller.dart';
import '../../shared/person_widgets.dart';
import '../../shared/resource_view.dart';
import '../../shared/service_widgets.dart';
import '../shared/overview_widgets.dart';

/// Revenue, money held and payments that need a person, for the finance team. The figures come from the wallet
/// service's admin finance reports and the listing service's bookings that need review.
class FinanceOverview extends ConsumerWidget {
  const FinanceOverview({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(financeWeekProvider);
    ref.invalidate(balanceOverviewProvider);
    ref.invalidate(latestDepositsProvider);
    ref.invalidate(bookingsNeedingReviewProvider);
    await ref.read(financeWeekProvider.future).then<Object?>((v) => v, onError: (_) => null);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).user;
    final week = ref.watch(financeWeekProvider);
    final balances = ref.watch(balanceOverviewProvider);
    final deposits = ref.watch(latestDepositsProvider);
    final review = ref.watch(bookingsNeedingReviewProvider);

    return PageBody(
      bottomPadding: 48,
      onRefresh: () => _refresh(ref),
      children: <Widget>[
        OverviewHero(
          role: Role.finance,
          user: user,
          message: 'Revenue, held money and payments that need a person.',
          metrics: <OverviewMetric>[
            OverviewMetric('Revenue today', overviewFigure(week, (List<DailyFinance> w) => overviewShortMoney(w.last.revenue)), 'commission and fees', onTap: () => context.go('/finance?tab=reports')),
            OverviewMetric('This week', overviewFigure(week, (List<DailyFinance> w) => overviewShortMoney(w.fold<double>(0, (s, d) => s + d.revenue))), 'revenue, 7 days', onTap: () => context.go('/finance?tab=reports')),
            OverviewMetric('Held for users', overviewFigure(balances, (BalanceOverview b) => overviewShortMoney(b.liability)), 'wallets and escrow', onTap: () => context.go('/finance?tab=wallets')),
            OverviewMetric('Need review', overviewFigure(review, (({int total, List<BookingModel> items}) r) => '${r.total}'), 'bookings', onTap: () => context.go('/moderation?tab=bookings')),
          ],
          actions: <Widget>[
            HeroAction(label: 'Applications', icon: Icons.assignment_outlined, onPressed: () => context.go('/staff')),
            HeroAction(label: 'M-Pesa lookup', icon: Icons.person_search_outlined, filled: false, onPressed: () => context.go('/lookup')),
          ],
        ),
        OverviewBlock(title: 'Needs your attention', child: _Attention(week: week, balances: balances, review: review)),
        OverviewBlock(
          title: 'Revenue',
          subtitle: 'Commission on transfers and withdrawals plus payments to Premisave, last seven days',
          actionLabel: 'See reports',
          onAction: () => context.go('/finance?tab=reports'),
          child: OverviewLoad<List<DailyFinance>>(
            value: week,
            onRetry: () => ref.invalidate(financeWeekProvider),
            rows: 2,
            builder: (w) => OverviewBarChart(
              values: <num>[for (final d in w) d.revenue],
              labels: <String>[for (final d in w) d.date == null ? '' : overviewWeekday(d.date!)],
            ),
          ),
        ),
        OverviewColumns(
          left: OverviewBlock(
            title: 'Latest deposits',
            subtitle: 'Across every wallet',
            actionLabel: 'See all',
            onAction: () => context.go('/finance?tab=deposits'),
            child: OverviewLoad<List<AdminDeposit>>(
              value: deposits,
              onRetry: () => ref.invalidate(latestDepositsProvider),
              builder: (list) => _Deposits(deposits: list),
            ),
          ),
          right: OverviewBlock(
            title: 'Largest wallets',
            subtitle: 'By balance, for risk checks',
            actionLabel: 'See all',
            onAction: () => context.go('/finance?tab=wallets'),
            child: OverviewLoad<BalanceOverview>(
              value: balances,
              onRetry: () => ref.invalidate(balanceOverviewProvider),
              builder: (b) => _Wallets(overview: b),
            ),
          ),
        ),
      ],
    );
  }
}

class _Attention extends StatelessWidget {
  const _Attention({required this.week, required this.balances, required this.review});

  final AsyncValue<List<DailyFinance>> week;
  final AsyncValue<BalanceOverview> balances;
  final AsyncValue<({int total, List<BookingModel> items})> review;

  @override
  Widget build(BuildContext context) {
    if (overviewWaiting(<AsyncValue<Object?>>[week, balances, review])) {
      return const SkeletonList(count: 2, height: 84, shrink: true, padding: EdgeInsets.symmetric(vertical: 4));
    }
    final alerts = <OverviewAlert>[];
    final r = review.valueOrNull;
    if (r != null && r.total > 0) {
      alerts.add(OverviewAlert(
        icon: Icons.fact_check_outlined,
        tone: OverviewTone.bad,
        title: '${plural(r.total, 'booking')} need review',
        detail: 'A payment or payout on them did not finish. Check each one, then retry the payout or resolve the payment.',
        onTap: () => context.go('/moderation?tab=bookings'),
      ));
    }
    final w = week.valueOrNull;
    if (w != null) {
      final today = w.last;
      if (today.failed > 0) {
        alerts.add(OverviewAlert(
          icon: Icons.error_outline_rounded,
          tone: OverviewTone.bad,
          title: '${plural(today.failed, 'payment')} failed today',
          detail: '${today.failedDeposits} deposits and ${today.failedDisbursements} withdrawals did not go through.',
          onTap: () => context.go('/finance?tab=to-resolve'),
        ));
      }
      if (today.pending > 0) {
        alerts.add(OverviewAlert(
          icon: Icons.hourglass_top_rounded,
          tone: OverviewTone.warn,
          title: '${plural(today.pending, 'payment')} still waiting',
          detail: 'The payment provider has not confirmed them yet.',
          onTap: () => context.go('/finance?tab=to-resolve'),
        ));
      }
    }
    final b = balances.valueOrNull;
    if (b != null && b.frozenWalletCount > 0) {
      alerts.add(OverviewAlert(
        icon: Icons.ac_unit_rounded,
        tone: OverviewTone.warn,
        title: '${plural(b.frozenWalletCount, 'wallet')} frozen',
        detail: '${overviewMoney(b.frozenBalance)} is locked until they are unfrozen.',
        onTap: () => context.go('/finance?tab=wallets'),
      ));
    }
    return OverviewAlerts(alerts: alerts, allClearMessage: 'All clear. No payments need your attention right now.');
  }
}

class _Deposits extends StatelessWidget {
  const _Deposits({required this.deposits});

  final List<AdminDeposit> deposits;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    if (deposits.isEmpty) {
      return const EmptyState(icon: Icons.receipt_long_outlined, title: 'No deposits yet', message: 'Money people add to their wallets will appear here.');
    }
    Color toneOf(String status) {
      switch (status) {
        case 'SUCCESS':
          return pal.good;
        case 'FAILED':
          return pal.bad;
        default:
          return pal.warn;
      }
    }

    String labelOf(String status) {
      switch (status) {
        case 'SUCCESS':
          return 'Completed';
        case 'FAILED':
          return 'Failed';
        default:
          return 'Pending';
      }
    }

    return OverviewList(
      children: <Widget>[
        for (final d in deposits)
          _DepositRow(
            deposit: d,
            tone: toneOf(d.status),
            label: labelOf(d.status),
            icon: d.status == 'SUCCESS' ? Icons.check_circle_outline_rounded : (d.status == 'FAILED' ? Icons.error_outline_rounded : Icons.hourglass_top_rounded),
          ),
        OverviewMore(label: 'See more deposits', onTap: () => context.go('/finance?tab=deposits')),
      ],
    );
  }
}

/// One deposit: the depositor's picture and name when they are known, what was paid, and its state. Opens the whole record.
class _DepositRow extends ConsumerWidget {
  const _DepositRow({required this.deposit, required this.tone, required this.label, required this.icon});

  final AdminDeposit deposit;
  final Color tone;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = deposit;
    final person = PersonRef(id: d.userId);
    final key = person.key;
    final user = key == null ? null : ref.watch(personProvider(key)).valueOrNull;
    final who = user?.fullName.trim() ?? '';
    final when = d.createdAt == null ? '' : timeAgo(d.createdAt);
    return OverviewRow(
      leading: PersonAvatar(person, size: 42, tappable: false, fallback: IconBadge(icon, size: 42, color: tone)),
      title: 'Deposit by ${sentence(d.provider)}',
      subtitle: <String>[if (who.isNotEmpty) who, if (when.isNotEmpty) when].join(' · '),
      trailing: OverviewTrailing(
        value: overviewMoney(d.amount, d.currency),
        badge: StatusPill(label, color: tone, dense: true),
      ),
      onTap: () => showFormSheet<void>(
        context,
        title: 'Deposit by ${sentence(d.provider)}',
        subtitle: when,
        child: Builder(
          builder: (ctx) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (person.isKnown) PersonCard(person, role: 'Deposited by'),
              MapDetail(d.raw),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  context.go('/finance?tab=deposits');
                },
                icon: const Icon(Icons.south_west_rounded, size: 18),
                label: const Text('See all deposits'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Wallets extends StatelessWidget {
  const _Wallets({required this.overview});

  final BalanceOverview overview;

  @override
  Widget build(BuildContext context) {
    return OverviewList(
      header: Row(
        children: <Widget>[
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => context.go('/finance?tab=wallets'),
              child: OverviewFigure(label: 'Wallets', value: '${overview.walletCount}', color: context.pal.accent),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: OverviewFigure(label: 'Average balance', value: overviewMoney(overview.averageBalance), color: context.pal.good)),
        ],
      ),
      children: <Widget>[
        if (overview.topWallets.isEmpty)
          const OverviewRow(leading: IconBadge(Icons.account_balance_wallet_outlined, size: 42), title: 'No wallets yet'),
        for (final w in overview.topWallets) _WalletRow(wallet: w),
        if (overview.topWallets.isNotEmpty) OverviewMore(label: 'See all wallets', onTap: () => context.go('/finance?tab=wallets')),
      ],
    );
  }
}

/// One of the largest wallets with its owner's profile picture and name. Opens the wallet's details.
class _WalletRow extends ConsumerWidget {
  const _WalletRow({required this.wallet});

  final TopWallet wallet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final w = wallet;
    final person = PersonRef(id: w.userId, email: w.accountNumber.contains('@') ? w.accountNumber : null);
    final key = person.key;
    final user = key == null ? null : ref.watch(personProvider(key)).valueOrNull;
    final name = user?.fullName.trim() ?? '';
    return OverviewRow(
      leading: PersonAvatar(person, size: 42, tappable: false, fallback: UserAvatar(initials: initialsOf(w.accountNumber), size: 42)),
      title: name.isNotEmpty ? name : w.accountNumber,
      subtitle: name.isNotEmpty ? w.accountNumber : null,
      trailing: OverviewTrailing(value: overviewMoney(w.balance)),
      onTap: () => showFormSheet<void>(
        context,
        title: name.isNotEmpty ? name : w.accountNumber,
        subtitle: overviewMoney(w.balance),
        child: Builder(
          builder: (ctx) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (person.isKnown) PersonCard(person, role: 'Wallet owner'),
              if (w.userId != null && w.userId!.isNotEmpty)
                FutureBuilder<Map<String, dynamic>>(
                  future: ref.read(walletRepositoryProvider).adminWallet(w.userId!),
                  builder: (context, snap) {
                    if (snap.connectionState != ConnectionState.done) return const Padding(padding: EdgeInsets.all(20), child: LoadingState());
                    if (snap.hasError) return MapDetail(<String, dynamic>{'balance': w.balance, 'accountNumber': w.accountNumber});
                    return MapDetail(snap.data ?? <String, dynamic>{});
                  },
                )
              else
                MapDetail(<String, dynamic>{'balance': w.balance, 'accountNumber': w.accountNumber}),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  context.go('/finance?tab=wallets');
                },
                icon: const Icon(Icons.account_balance_wallet_outlined, size: 18),
                label: const Text('Open in Wallets'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
