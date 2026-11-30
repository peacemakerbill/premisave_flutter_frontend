import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart' show LaunchMode, launchUrl;

import '../../core/network/api_exception.dart';
import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/widgets.dart';
import '../../state/providers.dart';
import '../../state/service_providers.dart';
import '../shared/resource_form.dart';
import '../shared/resource_view.dart';
import 'mobile_money_networks.dart';
import 'provider_marks.dart';

/// Where money comes from and goes to: one tab for each payment provider the wallet works with.
class LinkedAccountsTab extends StatelessWidget {
  const LinkedAccountsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: _providers.length,
      child: Column(
        children: <Widget>[
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: <Tab>[
              for (final p in _providers)
                Tab(
                  height: 46,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[ProviderLogo(p.logo, mark: p.mark, color: p.color, size: 26), const SizedBox(width: 9), Text(p.name)],
                  ),
                ),
            ],
          ),
          const Expanded(
            child: TabBarView(
              children: <Widget>[_MpesaView(), _PaypalView(), _StripeView(), _FlutterwaveView(), _NowPaymentsView()],
            ),
          ),
        ],
      ),
    );
  }
}

class _Provider {
  const _Provider(this.name, this.logo, this.mark, this.color);

  final String name;

  /// The file name, without .svg, of the official logo in assets/logos.
  final String logo;
  final MarkKind mark;
  final Color color;
}

const _mpesa = _Provider('M-Pesa', 'mpesa', MarkKind.phone, Color(0xFF2E9E5B));
const _paypal = _Provider('PayPal', 'paypal', MarkKind.wallet, Color(0xFF1F5FBF));
const _stripe = _Provider('Stripe', 'stripe', MarkKind.card, Color(0xFF635BFF));
const _flutterwave = _Provider('Flutterwave', 'flutterwave', MarkKind.waves, Color(0xFFE08A00));
const _nowpayments = _Provider('NOWPayments', 'nowpayments', MarkKind.coin, Color(0xFF0F9AA8));
const List<_Provider> _providers = <_Provider>[_mpesa, _paypal, _stripe, _flutterwave, _nowpayments];

/// The coins offered when saving an address. Any other NOWPayments code can be typed in the box under it.
const Map<String, String> _coins = <String, String>{
  'btc': 'Bitcoin (BTC)',
  'eth': 'Ethereum (ETH)',
  'usdttrc20': 'Tether on Tron (USDT TRC20)',
  'usdterc20': 'Tether on Ethereum (USDT ERC20)',
  'usdc': 'USD Coin (USDC)',
  'ltc': 'Litecoin (LTC)',
  'trx': 'Tron (TRX)',
  'sol': 'Solana (SOL)',
  'xrp': 'XRP',
  'doge': 'Dogecoin (DOGE)',
  'bnbbsc': 'BNB on BNB Chain',
};

/// The logo file for a card brand or a test card key, or null when it has none.
String? _brandLogo(String brand) {
  final b = brand.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  if (b.startsWith('visa')) return 'visa';
  if (b.startsWith('mastercard')) return 'mastercard';
  if (b == 'amex' || b.startsWith('americanexpress')) return 'amex';
  return null;
}

Future<void> _open(String? url) async {
  if (url == null || url.isEmpty) return;
  await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
}

/// Runs a call and tells the person how it went. Returns true when it worked.
Future<bool> _attempt(BuildContext context, Future<void> Function() job, {String? done}) async {
  try {
    await job();
    if (context.mounted && done != null) showToast(context, done);
    return true;
  } catch (e) {
    if (context.mounted) showApiError(context, e);
    return false;
  }
}

// ---------------------------------------------------------------- shared parts

/// Loads what a tab needs, shows it as a scrolling page and loads it again on pull down or after a change.
class _Loader<T> extends StatefulWidget {
  const _Loader({required this.load, required this.builder});

  final Future<T> Function() load;
  final List<Widget> Function(BuildContext context, T data, VoidCallback reload) builder;

  @override
  State<_Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<_Loader<T>> {
  late Future<T> _future = widget.load();

  void _reload() {
    setState(() {
      _future = widget.load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return const SkeletonList();
        if (snap.hasError) return ErrorState(error: snap.error!, onRetry: _reload);
        final children = widget.builder(context, snap.data as T, _reload);
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: RefreshIndicator(
              onRefresh: () async {
                _reload();
                try {
                  await _future;
                } catch (_) {}
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: <Widget>[
                  for (var i = 0; i < children.length; i++) ...<Widget>[if (i > 0) const SizedBox(height: 14), children[i]],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// A provider panel: its mark, a line about it, whether it is set up, and the details and buttons below.
class _Panel extends StatelessWidget {
  const _Panel({
    required this.provider,
    required this.title,
    required this.blurb,
    required this.status,
    this.good = false,
    this.children = const <Widget>[],
    this.mark,
  });

  final _Provider provider;
  final String title;
  final String blurb;
  final String status;
  final bool good;
  final MarkKind? mark;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return PCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ProviderLogo(mark == null ? provider.logo : null, mark: mark ?? provider.mark, color: provider.color, size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    const SizedBox(height: 3),
                    Text(blurb, style: TextStyle(color: context.mutedColor, fontSize: 13, height: 1.4)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _Pill(status, good: good),
            ],
          ),
          if (children.isNotEmpty) ...<Widget>[
            const SizedBox(height: 14),
            Divider(height: 1, color: context.borderColor),
            const SizedBox(height: 12),
            ...children,
          ],
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.text, {this.good = false});

  final String text;
  final bool good;

  @override
  Widget build(BuildContext context) {
    final c = good ? context.pal.good : context.mutedColor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: c.op(0.13), borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(width: 7, height: 7, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(text, style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 12)),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value, {this.empty = 'Not set'});

  final String label;
  final String value;
  final String empty;

  @override
  Widget build(BuildContext context) {
    final has = value.trim().isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(width: 120, child: Text(label, style: TextStyle(color: context.mutedColor, fontSize: 13))),
          Expanded(
            child: has
                ? SelectableText(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))
                : Text(empty, style: TextStyle(color: context.mutedColor, fontSize: 14)),
          ),
        ],
      ),
    );
  }
}

class _Buttons extends StatelessWidget {
  const _Buttons(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: children);
}

/// One saved thing in a list (a card, an address) with its own actions.
class _ItemTile extends StatelessWidget {
  const _ItemTile({required this.color, required this.mark, this.logo, required this.title, this.subtitle, this.badge, this.trailing});

  final Color color;
  final MarkKind mark;

  /// A logo file name from assets/logos to show instead of the drawn mark when it exists.
  final String? logo;
  final String title;
  final String? subtitle;
  final String? badge;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: context.pal.field,
        borderRadius: BorderRadius.circular(context.radius(Brand.radiusSmall + 2)),
        border: Border.all(color: context.borderColor),
      ),
      child: Row(
        children: <Widget>[
          ProviderLogo(logo, mark: mark, color: color, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    if (badge != null) ...<Widget>[const SizedBox(width: 8), _Pill(badge!, good: true)],
                  ],
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.mutedColor, fontSize: 12.5)),
                ],
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

// --------------------------------------------------------------------- M-Pesa

class _MpesaView extends ConsumerWidget {
  const _MpesaView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(walletRepositoryProvider);

    Future<void> edit(VoidCallback reload, {required String title, required String current, required Future<void> Function(String) save, String? note}) async {
      final saved = await showResourceForm(
        context,
        title: title,
        subtitle: note ?? 'Use the number registered with the mobile money service, with its country code.',
        fields: const <FieldSpec>[FieldSpec('phone', 'Phone number', kind: FieldKind.phone, required: true, verifyOwner: true, ownerIs: OwnerIs.you)],
        initial: <String, dynamic>{'phone': current},
        onSubmit: (b) => save((b['phone'] as String).trim()),
      );
      if (!saved) return;
      ref.invalidate(walletProvider);
      reload();
      if (context.mounted) showToast(context, 'Number saved');
    }

    return _Loader<Json>(
      load: repo.walletRaw,
      builder: (context, wallet, reload) {
        final mpesa = pick(wallet, <String>['mpesaPhoneNumber']);
        final pochi = pick(wallet, <String>['pochiPhoneNumber']);
        return <Widget>[
          _Panel(
            provider: _mpesa,
            title: 'M-Pesa number',
            blurb: 'The number deposits are requested from and withdrawals are sent to.',
            status: mpesa.isEmpty ? 'Not set' : 'Active',
            good: mpesa.isNotEmpty,
            children: <Widget>[
              _InfoRow('Number', mpesa),
              _Buttons(<Widget>[
                PButton(
                  label: mpesa.isEmpty ? 'Add number' : 'Change number',
                  icon: Icons.edit_outlined,
                  small: true,
                  onPressed: () => edit(reload, title: 'M-Pesa number', current: mpesa, save: repo.updateMpesaPhone),
                ),
              ]),
            ],
          ),
          _Panel(
            provider: _mpesa,
            mark: MarkKind.shop,
            title: 'Pochi number',
            blurb: 'A separate number for withdrawals to a Pochi account. Create the Pochi la Biashara account first, then add its number here. It is never copied from the M-Pesa number.',
            status: pochi.isEmpty ? 'Not set' : 'Active',
            good: pochi.isNotEmpty,
            children: <Widget>[
              _InfoRow('Number', pochi),
              _Buttons(<Widget>[
                PButton(
                  label: pochi.isEmpty ? 'Add number' : 'Change number',
                  icon: Icons.edit_outlined,
                  small: true,
                  kind: PButtonKind.outline,
                  onPressed: () => edit(
                    reload,
                    title: 'Pochi number',
                    current: pochi,
                    save: repo.updatePochiPhone,
                    note: 'Make sure a Pochi la Biashara account has been created for this number before you add it. Payouts to a number without one will fail.',
                  ),
                ),
              ]),
            ],
          ),
        ];
      },
    );
  }
}

// --------------------------------------------------------------------- PayPal

class _PaypalView extends ConsumerWidget {
  const _PaypalView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(walletRepositoryProvider);

    Future<void> confirm(VoidCallback reload, {String token = ''}) async {
      final linked = await showResourceForm(
        context,
        title: 'Finish linking PayPal',
        subtitle: 'Approve the link in the PayPal page that opened, then confirm it here.',
        fields: const <FieldSpec>[FieldSpec('setupTokenId', 'Setup id', required: true)],
        initial: <String, dynamic>{'setupTokenId': token},
        submitLabel: 'Confirm link',
        onSubmit: (b) => repo.paypalLinkConfirm((b['setupTokenId'] as String).trim()),
      );
      if (!linked) return;
      ref.invalidate(walletProvider);
      reload();
      if (context.mounted) showToast(context, 'PayPal linked');
    }

    return _Loader<List<Json>>(
      load: () => Future.wait<Json>(<Future<Json>>[repo.paypalAccount(), repo.walletRaw()]),
      builder: (context, data, reload) {
        final account = data[0];
        final wallet = data[1];
        final linked = account['linked'] == true;
        final email = pick(account, <String>['email']);
        final payout = pick(wallet, <String>['paypalEmail']);
        return <Widget>[
          _Panel(
            provider: _paypal,
            title: 'PayPal account',
            blurb: 'Link PayPal to add money from it.',
            status: linked ? 'Linked' : 'Not linked',
            good: linked,
            children: <Widget>[
              if (linked) _InfoRow('Account', email, empty: 'Linked'),
              _Buttons(<Widget>[
                if (!linked) ...<Widget>[
                  PButton(
                    label: 'Link PayPal',
                    icon: Icons.link_rounded,
                    small: true,
                    onPressed: () async {
                      try {
                        final r = await repo.paypalLink();
                        await _open(pick(r, <String>['approveUrl']));
                        if (context.mounted) await confirm(reload, token: pick(r, <String>['setupTokenId']));
                      } catch (e) {
                        if (context.mounted) showApiError(context, e);
                      }
                    },
                  ),
                  PButton(label: 'I already approved', kind: PButtonKind.text, small: true, onPressed: () => confirm(reload)),
                ] else
                  PButton(
                    label: 'Disconnect',
                    icon: Icons.link_off_rounded,
                    kind: PButtonKind.danger,
                    small: true,
                    onPressed: () async {
                      final ok = await confirmDialog(
                        context,
                        title: 'Disconnect PayPal?',
                        message: 'PayPal is unlinked from your wallet. This does not revoke access on PayPal itself.',
                        confirmLabel: 'Disconnect',
                        danger: true,
                      );
                      if (!ok || !context.mounted) return;
                      if (await _attempt(context, repo.paypalDisconnect, done: 'PayPal disconnected')) {
                        ref.invalidate(walletProvider);
                        reload();
                      }
                    },
                  ),
              ]),
            ],
          ),
          _Panel(
            provider: _paypal,
            mark: MarkKind.mail,
            title: 'Payout email',
            blurb: 'Withdrawals to PayPal are sent to this address.',
            status: payout.isEmpty ? 'Not set' : 'Active',
            good: payout.isNotEmpty,
            children: <Widget>[
              _InfoRow('Email', payout),
              _Buttons(<Widget>[
                PButton(
                  label: payout.isEmpty ? 'Add email' : 'Change email',
                  icon: Icons.edit_outlined,
                  small: true,
                  kind: PButtonKind.outline,
                  onPressed: () async {
                    final saved = await showResourceForm(
                      context,
                      title: 'PayPal payout email',
                      fields: const <FieldSpec>[FieldSpec('email', 'PayPal email', kind: FieldKind.email, required: true)],
                      initial: <String, dynamic>{'email': payout},
                      onSubmit: (b) => repo.updatePaypalEmail((b['email'] as String).trim()),
                    );
                    if (!saved) return;
                    ref.invalidate(walletProvider);
                    reload();
                    if (context.mounted) showToast(context, 'Payout email saved');
                  },
                ),
              ]),
            ],
          ),
        ];
      },
    );
  }
}

// --------------------------------------------------------------------- Stripe

class _StripeData {
  const _StripeData(this.cards, this.bank, this.mode);

  final List<Json> cards;
  final Json bank;

  /// How cards can be added here. In a sandbox it lists the test cards that can be saved with one tap.
  final Json mode;

  bool get simulation => mode['simulationAvailable'] == true;

  List<Json> get testCards {
    final raw = mode['testCards'];
    if (raw is! List) return const <Json>[];
    return <Json>[for (final c in raw) if (c is Map) Map<String, dynamic>.from(c)];
  }
}

class _StripeView extends ConsumerWidget {
  const _StripeView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(walletRepositoryProvider);
    String cardId(Json m) => pick(m, <String>['paymentMethodId', 'id']);
    bool isDefault(Json m) => m['isDefault'] == true || m['default'] == true;

    String described(Json card) {
      final brand = pick(card, <String>['brand'], 'Card');
      final last4 = pick(card, <String>['last4']);
      return last4.isEmpty ? brand : '$brand ending $last4';
    }

    // Real entry: the card is typed on Stripe's own page, so its number never touches this app or our servers. The app
    // opens that page and asks the wallet service, every few seconds, whether Stripe has the card yet.
    Future<void> addCard(VoidCallback reload) async {
      try {
        final r = await repo.cardSetupCheckout();
        final sessionId = pick(r, <String>['sessionId']);
        final url = pick(r, <String>['url']);
        if (sessionId.isEmpty || url.isEmpty) {
          throw ApiException('Stripe did not give a card page. Please try again.');
        }
        await _open(url);
        if (!context.mounted) return;
        final saved = await showDialog<Json>(
          context: context,
          barrierDismissible: false,
          builder: (_) => _CardPageDialog(check: () => repo.cardSetupStatus(sessionId), reopen: () => _open(url)),
        );
        if (saved == null || !context.mounted) return;
        ref.invalidate(walletProvider);
        reload();
        showToast(context, '${described(saved)} saved');
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    }

    // Sandbox only: saves one of Stripe's test cards with no typing, so the whole flow can be tried.
    Future<void> saveTestCard(VoidCallback reload, Json card) async {
      try {
        final saved = await repo.simulateTestCard(pick(card, <String>['key']));
        ref.invalidate(walletProvider);
        reload();
        if (context.mounted) showToast(context, '${described(saved)} saved');
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    }

    Future<void> openLink(Future<Json> Function() start) async {
      try {
        final r = await start();
        await _open(pick(r, <String>['onboardingUrl', 'url']));
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    }

    return _Loader<_StripeData>(
      load: () async {
        final cards = await repo.stripeCards();
        final bank = await repo.stripeConnectAccount();
        Json mode = const <String, dynamic>{};
        try {
          mode = await repo.cardSetupMode();
        } catch (_) {
          // An older wallet service has no such answer. Cards can still be added on Stripe's page.
        }
        return _StripeData(cards, bank, mode);
      },
      builder: (context, data, reload) {
        final bank = data.bank;
        final bankLinked = bank['linked'] == true;
        final ready = bank['payoutsEnabled'] == true;
        final bankName = pick(bank, <String>['bankName']);
        final last4 = pick(bank, <String>['bankLast4']);
        return <Widget>[
          _Panel(
            provider: _stripe,
            title: 'Cards',
            blurb: data.simulation
                ? 'Saved for deposits. The default card is charged first. This is a sandbox, so no real card is charged.'
                : 'Saved for deposits. The default card is charged first. You type the card on Stripe\'s secure page.',
            status: data.cards.isEmpty ? 'None saved' : '${data.cards.length} saved',
            good: data.cards.isNotEmpty,
            children: <Widget>[
              for (final c in data.cards)
                _ItemTile(
                  color: _stripe.color,
                  mark: MarkKind.card,
                  logo: _brandLogo(pick(c, <String>['brand'])),
                  title: '${pick(c, <String>['brand'], 'Card')} ending ${pick(c, <String>['last4'])}',
                  subtitle: <String>[
                    if (pick(c, <String>['expMonth']).isNotEmpty) 'Expires ${pick(c, <String>['expMonth'])}/${pick(c, <String>['expYear'])}',
                  ].join(),
                  badge: isDefault(c) ? 'Default' : null,
                  trailing: PopupMenuButton<String>(
                    icon: Icon(Icons.more_vert_rounded, color: context.mutedColor),
                    onSelected: (v) async {
                      if (v == 'default') {
                        if (await _attempt(context, () => repo.setDefaultStripeCard(cardId(c)), done: 'Default card changed')) {
                          ref.invalidate(walletProvider);
                          reload();
                        }
                      } else {
                        final ok = await confirmDialog(
                          context,
                          title: 'Remove this card?',
                          message: 'It is taken off your wallet and will not be charged again.',
                          confirmLabel: 'Remove',
                          danger: true,
                        );
                        if (!ok || !context.mounted) return;
                        if (await _attempt(context, () => repo.removeStripeCard(cardId(c)), done: 'Card removed')) {
                          ref.invalidate(walletProvider);
                          reload();
                        }
                      }
                    },
                    itemBuilder: (_) => <PopupMenuEntry<String>>[
                      if (!isDefault(c)) const PopupMenuItem<String>(value: 'default', child: Text('Make default')),
                      const PopupMenuItem<String>(value: 'remove', child: Text('Remove')),
                    ],
                  ),
                ),
              _Buttons(<Widget>[
                PButton(label: 'Add a card', icon: Icons.add_card_rounded, small: true, onPressed: () => addCard(reload)),
                PButton(label: 'Refresh', kind: PButtonKind.text, small: true, onPressed: reload),
              ]),
            ],
          ),
          if (data.simulation)
            _Panel(
              provider: _stripe,
              mark: MarkKind.flask,
              title: 'Sandbox test cards',
              blurb: 'Only shown in the sandbox. One tap saves a Stripe test card as if it had been typed. '
                  'On Stripe\'s page you can also type 4242 4242 4242 4242 with any future date and any CVC.',
              status: 'Sandbox',
              children: <Widget>[
                for (final c in data.testCards)
                  _ItemTile(
                    color: _stripe.color,
                    mark: MarkKind.card,
                    logo: _brandLogo(pick(c, <String>['key'])),
                    title: pick(c, <String>['label'], 'Test card'),
                    subtitle: pick(c, <String>['note']),
                    trailing: PButton(
                      label: 'Save',
                      kind: PButtonKind.outline,
                      small: true,
                      onPressed: () => saveTestCard(reload, c),
                    ),
                  ),
              ],
            ),
          _Panel(
            provider: _stripe,
            mark: MarkKind.bank,
            title: 'Bank account',
            blurb: 'A bank linked through Stripe, used to withdraw to your bank.',
            status: !bankLinked ? 'Not linked' : (ready ? 'Ready' : 'Setup unfinished'),
            good: bankLinked && ready,
            children: <Widget>[
              if (bankLinked) ...<Widget>[
                _InfoRow('Bank', bankName, empty: 'Waiting for Stripe'),
                _InfoRow('Account', last4.isEmpty ? '' : 'Ending $last4', empty: 'Waiting for Stripe'),
                _InfoRow('Country', pick(bank, <String>['country']), empty: 'Waiting for Stripe'),
              ],
              _Buttons(<Widget>[
                if (!bankLinked)
                  PButton(
                    label: 'Link a bank',
                    icon: Icons.account_balance_rounded,
                    small: true,
                    onPressed: () => openLink(repo.stripeConnectLink),
                  ),
                if (bankLinked && !ready)
                  PButton(
                    label: 'Finish setup',
                    icon: Icons.open_in_new_rounded,
                    small: true,
                    onPressed: () => openLink(repo.stripeConnectRefresh),
                  ),
                if (bankLinked)
                  PButton(
                    label: 'Unlink',
                    icon: Icons.link_off_rounded,
                    kind: PButtonKind.danger,
                    small: true,
                    onPressed: () async {
                      final ok = await confirmDialog(
                        context,
                        title: 'Unlink the bank?',
                        message: 'You will not be able to withdraw to it until you link one again.',
                        confirmLabel: 'Unlink',
                        danger: true,
                      );
                      if (!ok || !context.mounted) return;
                      if (await _attempt(context, repo.stripeConnectUnlink, done: 'Bank unlinked')) reload();
                    },
                  ),
                PButton(label: 'Refresh', kind: PButtonKind.text, small: true, onPressed: reload),
              ]),
            ],
          ),
        ];
      },
    );
  }
}

/// Waits while the person types the card on Stripe's page. It asks the wallet service every few seconds whether Stripe has
/// the card, and closes with the saved card once it does. It never says a card is saved on its own.
class _CardPageDialog extends StatefulWidget {
  const _CardPageDialog({required this.check, required this.reopen});

  final Future<Json> Function() check;
  final Future<void> Function() reopen;

  @override
  State<_CardPageDialog> createState() => _CardPageDialogState();
}

class _CardPageDialogState extends State<_CardPageDialog> {
  Timer? _timer;
  bool _busy = false;
  bool _expired = false;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    if (_busy || !mounted) return;
    setState(() {
      _busy = true;
    });
    try {
      final r = await widget.check();
      if (!mounted) return;
      final status = pick(r, <String>['status']);
      if (status == 'saved') {
        _timer?.cancel();
        Navigator.of(context).pop(r);
        return;
      }
      if (status == 'expired') _timer?.cancel();
      setState(() {
        _busy = false;
        _expired = status == 'expired';
        _problem = null;
      });
    } catch (e) {
      if (!mounted) return;
      _timer?.cancel();
      setState(() {
        _busy = false;
        _problem = ApiException.from(e).message;
      });
    }
  }

  void _again() {
    _timer?.cancel();
    setState(() {
      _problem = null;
    });
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _poll());
    _poll();
  }

  @override
  Widget build(BuildContext context) {
    final waiting = !_expired && _problem == null;
    return AlertDialog(
      title: const Text('Add your card on Stripe'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Stripe\'s card page opened in your browser. Type your card there. Your card number goes to Stripe only, never to this app.',
              style: TextStyle(color: context.mutedColor, height: 1.4),
            ),
            const SizedBox(height: 16),
            if (waiting)
              Row(
                children: <Widget>[
                  const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4)),
                  const SizedBox(width: 12),
                  const Expanded(child: Text('Waiting for you to finish. This closes by itself once the card is saved.')),
                ],
              ),
            if (_expired)
              const InlineMessage('That card page has expired. Close this and choose Add a card again.', kind: MessageKind.warning),
            if (_problem != null) InlineMessage(_problem!, kind: MessageKind.error),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(_expired ? 'Close' : 'Cancel')),
        if (!_expired)
          TextButton(onPressed: () => widget.reopen(), child: const Text('Open the page again')),
        if (!_expired)
          FilledButton(
            onPressed: _busy
                ? null
                : () {
                    if (_problem == null) {
                      _poll();
                    } else {
                      _again();
                    }
                  },
            child: Text(_problem == null ? 'I have finished' : 'Try again'),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------- Flutterwave

String _networkName(Json account) {
  final code = pick(account, <String>['network']);
  final n = findMobileMoneyNetwork(code, pick(account, <String>['phone']));
  return n == null ? code : '${n.name}, ${n.countryName}';
}

class _FlutterwaveView extends ConsumerWidget {
  const _FlutterwaveView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(walletRepositoryProvider);

    Future<void> link(VoidCallback reload, Json current) async {
      final savedCode = pick(current, <String>['network']);
      final savedPhone = pick(current, <String>['phone']);
      final known = findMobileMoneyNetwork(savedCode, savedPhone);
      final saved = await showResourceForm(
        context,
        title: 'Flutterwave mobile money',
        subtitle: 'Choose your network, then the number registered with it.',
        fields: <FieldSpec>[
          FieldSpec(
            'network',
            'Mobile money network',
            kind: FieldKind.picker,
            helper: 'Type the network or the country to find it, for example MTN or Ghana.',
            loader: () async => <PickOption>[
              for (final n in mobileMoneyNetworks) PickOption(n.value, n.label, description: n.description, initials: n.countryCode),
            ],
          ),
          const FieldSpec(
            'otherNetwork',
            'Network not in the list?',
            hint: 'The code Flutterwave uses',
            helper: 'Leave this empty if you chose a network above.',
          ),
          const FieldSpec('phone', 'Phone number', kind: FieldKind.phone, required: true, helper: 'The number registered with this network. The country code is added for you.'),
          const FieldSpec('customerId', 'Flutterwave customer id', helper: 'Only if Flutterwave gave you one.'),
        ],
        initial: <String, dynamic>{
          'network': known?.value ?? '',
          'otherNetwork': known == null ? savedCode : '',
          'phone': savedPhone,
          'customerId': pick(current, <String>['customerId']),
        },
        submitLabel: 'Save',
        onSubmit: (b) {
          final chosen = '${b['network'] ?? ''}';
          final other = '${b['otherNetwork'] ?? ''}'.trim();
          MobileMoneyNetwork? network;
          for (final n in mobileMoneyNetworks) {
            if (n.value == chosen) network = n;
          }
          if (network == null && other.isEmpty) {
            throw ApiException('Choose your mobile money network, or type its code if it is not listed.');
          }
          return repo.flutterwaveLinkConfirm(<String, dynamic>{
            'network': other.isNotEmpty ? other : network!.code,
            'phone': mobileMoneyNumber('${b['phone'] ?? ''}', other.isNotEmpty ? '' : network!.dial),
            'customerId': b['customerId'],
          });
        },
      );
      if (!saved) return;
      ref.invalidate(walletProvider);
      reload();
      if (context.mounted) showToast(context, 'Flutterwave linked');
    }

    return _Loader<Json>(
      load: repo.flutterwaveAccount,
      builder: (context, account, reload) {
        final linked = account['linked'] == true;
        return <Widget>[
          _Panel(
            provider: _flutterwave,
            title: 'Flutterwave',
            blurb: 'Pay in and out with mobile money through Flutterwave.',
            status: linked ? 'Linked' : 'Not linked',
            good: linked,
            children: <Widget>[
              if (linked) ...<Widget>[
                _InfoRow('Network', _networkName(account)),
                _InfoRow('Phone', pick(account, <String>['phone'])),
                if (pick(account, <String>['customerId']).isNotEmpty) _InfoRow('Customer id', pick(account, <String>['customerId'])),
              ],
              _Buttons(<Widget>[
                PButton(
                  label: linked ? 'Change details' : 'Link Flutterwave',
                  icon: linked ? Icons.edit_outlined : Icons.link_rounded,
                  small: true,
                  kind: linked ? PButtonKind.outline : PButtonKind.primary,
                  onPressed: () => link(reload, account),
                ),
                if (linked)
                  PButton(
                    label: 'Unlink',
                    icon: Icons.link_off_rounded,
                    kind: PButtonKind.danger,
                    small: true,
                    onPressed: () async {
                      final ok = await confirmDialog(
                        context,
                        title: 'Unlink Flutterwave?',
                        message: 'Your Flutterwave details are removed from your wallet.',
                        confirmLabel: 'Unlink',
                        danger: true,
                      );
                      if (!ok || !context.mounted) return;
                      if (await _attempt(context, repo.flutterwaveUnlink, done: 'Flutterwave unlinked')) {
                        ref.invalidate(walletProvider);
                        reload();
                      }
                    },
                  ),
              ]),
            ],
          ),
        ];
      },
    );
  }
}

// ----------------------------------------------------------------- NOWPayments

class _NowPaymentsView extends ConsumerWidget {
  const _NowPaymentsView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(walletRepositoryProvider);

    String shorten(String a) => a.length <= 18 ? a : '${a.substring(0, 9)}…${a.substring(a.length - 6)}';

    Future<void> add(VoidCallback reload) async {
      final saved = await showResourceForm(
        context,
        title: 'Save a crypto address',
        subtitle: 'Saving an address moves no money. Each withdrawal is still confirmed on its own.',
        fields: <FieldSpec>[
          const FieldSpec('label', 'Name', hint: 'For example, My Ledger', maxLength: 40),
          const FieldSpec('currency', 'Coin', kind: FieldKind.select, options: _coins),
          const FieldSpec('other', 'Other coin code', helper: 'Only if your coin is not in the list. Use its NOWPayments code.'),
          const FieldSpec('address', 'Address', required: true),
          const FieldSpec('memo', 'Memo or tag', helper: 'Only for coins that ask for one, such as XRP.', maxLength: 40),
        ],
        submitLabel: 'Save address',
        onSubmit: (b) {
          final other = (b['other'] as String? ?? '').trim();
          final body = <String, dynamic>{
            'label': b['label'],
            'currency': other.isNotEmpty ? other : b['currency'],
            'address': b['address'],
            'memo': b['memo'],
          };
          return repo.addCryptoAddress(body);
        },
      );
      if (!saved) return;
      reload();
      if (context.mounted) showToast(context, 'Address saved');
    }

    return _Loader<List<Json>>(
      load: repo.cryptoAddresses,
      builder: (context, list, reload) {
        return <Widget>[
          _Panel(
            provider: _nowpayments,
            title: 'Crypto addresses',
            blurb: 'Keep the addresses you withdraw crypto to, so you pick one instead of pasting it each time.',
            status: list.isEmpty ? 'None saved' : '${list.length} saved',
            good: list.isNotEmpty,
            children: <Widget>[
              if (list.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text('No addresses yet.', style: TextStyle(color: context.mutedColor, fontSize: 13)),
                ),
              for (final a in list)
                _ItemTile(
                  color: _nowpayments.color,
                  mark: MarkKind.coin,
                  title: '${pick(a, <String>['label'])}  ${pick(a, <String>['currency']).toUpperCase()}',
                  subtitle: <String>[
                    shorten(pick(a, <String>['address'])),
                    if (pick(a, <String>['memo']).isNotEmpty) 'Memo ${pick(a, <String>['memo'])}',
                  ].join('  '),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      IconButton(
                        tooltip: 'Copy address',
                        icon: Icon(Icons.copy_rounded, size: 18, color: context.mutedColor),
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: pick(a, <String>['address'])));
                          if (context.mounted) showToast(context, 'Address copied');
                        },
                      ),
                      IconButton(
                        tooltip: 'Remove',
                        icon: Icon(Icons.delete_outline_rounded, size: 20, color: context.pal.bad),
                        onPressed: () async {
                          final ok = await confirmDialog(
                            context,
                            title: 'Remove this address?',
                            message: 'It is taken off your wallet. Nothing is sent anywhere.',
                            confirmLabel: 'Remove',
                            danger: true,
                          );
                          if (!ok || !context.mounted) return;
                          if (await _attempt(context, () => repo.removeCryptoAddress(pick(a, <String>['id'])), done: 'Address removed')) reload();
                        },
                      ),
                    ],
                  ),
                ),
              _Buttons(<Widget>[
                PButton(label: 'Add an address', icon: Icons.add_rounded, small: true, onPressed: () => add(reload)),
              ]),
            ],
          ),
        ];
      },
    );
  }
}
