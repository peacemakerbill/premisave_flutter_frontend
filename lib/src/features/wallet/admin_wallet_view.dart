import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/widgets.dart';
import '../shared/person_widgets.dart';
import '../shared/resource_view.dart';
import 'provider_marks.dart';

// How a wallet looks to finance staff: a card in the list, and a full page of everything the wallet holds in the pop-up.
// Both read the record the admin wallet endpoints return. The list carries what comes from the wallet itself; the pop-up
// also has the saved cards, the crypto addresses and the activity.

/// Every key the pop-up shows itself, so the plain list of fields underneath has nothing left to repeat.
const Set<String> adminWalletShownKeys = <String>{
  'id',
  'accountNumber',
  'userId',
  'balance',
  'currency',
  'defaultCurrency',
  'defaultCurrencyBalance',
  'frozen',
  'createdAt',
  'updatedAt',
  'mpesaPhoneNumber',
  'pochiPhoneNumber',
  'paypalEmail',
  'paypalConnected',
  'paypalConnectedEmail',
  'stripeCustomerLinked',
  'hasSavedCard',
  'cardBrand',
  'cardLast4',
  'savedCards',
  'stripeBankLinked',
  'stripePayoutsEnabled',
  'stripeBankCountry',
  'stripeBankName',
  'stripeBankLast4',
  'flutterwaveLinked',
  'flutterwaveNetwork',
  'flutterwavePhone',
  'cryptoAddressCount',
  'cryptoAddresses',
  'linkedCount',
  'transactionCount',
  'lastActivityAt',
  'totalDeposited',
  'totalWithdrawn',
};

const Color _mpesaColor = Color(0xFF2E9E5B);
const Color _paypalColor = Color(0xFF1F5FBF);
const Color _stripeColor = Color(0xFF635BFF);
const Color _flutterwaveColor = Color(0xFFE08A00);
const Color _cryptoColor = Color(0xFF0F9AA8);

/// How many ways of paying in and out a wallet can have linked.
const int _waysToLink = 7;

String? _text(Json m, String key) {
  final v = m[key];
  if (v == null) return null;
  final s = '$v'.trim();
  return s.isEmpty ? null : s;
}

num? _number(Json m, String key) {
  final v = m[key];
  return v is num ? v : num.tryParse('${v ?? ''}');
}

DateTime? _when(Json m, String key) {
  final v = m[key];
  if (v is String) return DateTime.tryParse(v);
  if (v is List && v.length >= 3 && v.every((e) => e is int)) {
    return DateTime(v[0] as int, v[1] as int, v[2] as int, v.length > 3 ? v[3] as int : 0, v.length > 4 ? v[4] as int : 0);
  }
  return null;
}

List<Json> _items(Json m, String key) {
  final v = m[key];
  if (v is! List) return const <Json>[];
  return <Json>[for (final e in v) if (e is Map) Map<String, dynamic>.from(e)];
}

String? _cardLogo(String? brand) {
  final b = (brand ?? '').toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  if (b.startsWith('visa')) return 'visa';
  if (b.startsWith('mastercard')) return 'mastercard';
  if (b == 'amex' || b.startsWith('americanexpress')) return 'amex';
  return null;
}

String _cardLabel(String brand, String? last4) => last4 == null ? _title(brand) : '${_title(brand)} ending $last4';

String _title(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1).toLowerCase()}';

/// One way of paying in or out that the wallet has linked, with the lines to show for it.
class _Linked {
  const _Linked(this.name, this.logo, this.mark, this.color, this.lines, {this.heading});

  final String name;
  final String logo;
  final MarkKind mark;
  final Color color;
  final List<_Line> lines;
  final String? heading;
}

class _Line {
  const _Line(this.label, this.value, {this.logo, this.tag, this.tagColor});

  final String label;
  final String value;

  /// A card brand logo in front of the value.
  final String? logo;
  final String? tag;
  final Color? tagColor;
}

/// Everything that is linked, in the order a person would look for it.
List<_Linked> _linked(Json m) {
  final out = <_Linked>[];

  final mpesa = _text(m, 'mpesaPhoneNumber');
  if (mpesa != null) {
    out.add(_Linked('M-Pesa', 'mpesa', MarkKind.phone, _mpesaColor, <_Line>[_Line('Phone number', mpesa)]));
  }
  final pochi = _text(m, 'pochiPhoneNumber');
  if (pochi != null) {
    out.add(_Linked('Pochi la Biashara', 'mpesa', MarkKind.phone, _mpesaColor, <_Line>[_Line('Phone number', pochi)]));
  }

  final paypalLinked = _text(m, 'paypalConnectedEmail');
  final paypalPayout = _text(m, 'paypalEmail');
  if (m['paypalConnected'] == true || paypalPayout != null) {
    out.add(_Linked('PayPal', 'paypal', MarkKind.wallet, _paypalColor, <_Line>[
      if (m['paypalConnected'] == true) _Line('Connected account', paypalLinked ?? 'Connected', tag: 'Verified by PayPal', tagColor: Brand.success),
      if (paypalPayout != null) _Line('Payout address', paypalPayout),
    ]));
  }

  final cards = _items(m, 'savedCards');
  final cardBrand = _text(m, 'cardBrand');
  final cardLast4 = _text(m, 'cardLast4');
  if (cards.isNotEmpty || m['hasSavedCard'] == true) {
    final lines = <_Line>[];
    if (cards.isNotEmpty) {
      for (final c in cards) {
        final brand = _text(c, 'brand') ?? 'Card';
        final saved = _when(c, 'savedAt');
        lines.add(_Line(
          saved == null ? 'Card' : 'Saved ${formatDate(saved)}',
          _cardLabel(brand, _text(c, 'last4')),
          logo: _cardLogo(brand),
          tag: c['defaultCard'] == true ? 'Default' : null,
          tagColor: Brand.success,
        ));
      }
    } else {
      lines.add(_Line('Default card', _cardLabel(cardBrand ?? 'Card', cardLast4), logo: _cardLogo(cardBrand), tag: 'Default', tagColor: Brand.success));
    }
    out.add(_Linked('Saved cards', 'stripe', MarkKind.card, _stripeColor, lines, heading: cards.length > 1 ? '${cards.length} cards on Stripe' : 'Card on Stripe'));
  }

  if (m['stripeBankLinked'] == true) {
    final bank = _text(m, 'stripeBankName');
    final last4 = _text(m, 'stripeBankLast4');
    final country = _text(m, 'stripeBankCountry');
    final ready = m['stripePayoutsEnabled'] == true;
    out.add(_Linked('Bank account', 'stripe', MarkKind.bank, _stripeColor, <_Line>[
      if (bank != null || last4 != null) _Line('Account', <String>[if (bank != null) bank, if (last4 != null) 'ending $last4'].join(' ')),
      if (country != null) _Line('Country', country.toUpperCase()),
      _Line('Payouts', ready ? 'Ready to receive money' : 'Not ready yet', tag: ready ? 'Enabled' : 'Pending', tagColor: ready ? Brand.success : Brand.warning),
    ], heading: 'Bank account on Stripe'));
  }

  if (m['flutterwaveLinked'] == true) {
    final network = _text(m, 'flutterwaveNetwork');
    final phone = _text(m, 'flutterwavePhone');
    out.add(_Linked('Flutterwave', 'flutterwave', MarkKind.waves, _flutterwaveColor, <_Line>[
      if (network != null) _Line('Network', network),
      if (phone != null) _Line('Phone number', phone),
      if (network == null && phone == null) const _Line('Mobile money', 'Linked'),
    ]));
  }

  final coins = _items(m, 'cryptoAddresses');
  final coinCount = _number(m, 'cryptoAddressCount')?.toInt() ?? coins.length;
  if (coinCount > 0) {
    out.add(_Linked(
      'Crypto addresses',
      'nowpayments',
      MarkKind.coin,
      _cryptoColor,
      <_Line>[
        for (final a in coins)
          _Line(
            <String>[(_text(a, 'currency') ?? 'coin').toUpperCase(), if (_text(a, 'label') != null) _text(a, 'label')!].join('  '),
            _text(a, 'addressPreview') ?? '',
          ),
        if (coins.isEmpty) _Line('Saved addresses', '$coinCount'),
      ],
      heading: coinCount == 1 ? '1 saved address' : '$coinCount saved addresses',
    ));
  }
  return out;
}

PersonRef _holder(Json m) => PersonRef(id: _text(m, 'userId'), email: _text(m, 'accountNumber'));

String _money(num? v, String currency) => formatMoney(v, currency);

// ---------------------------------------------------------------------- the list

/// A wallet in the list: who owns it, which accounts are linked to it and what it holds.
Widget adminWalletCard(BuildContext context, Json m, VoidCallback onTap) {
  final person = _holder(m);
  final currency = _text(m, 'currency') ?? platformCurrency;
  final frozen = m['frozen'] == true;
  final balance = _number(m, 'balance');
  final chosen = _text(m, 'defaultCurrency');
  final chosenBalance = _number(m, 'defaultCurrencyBalance');
  final linked = _linked(m);
  final seen = <String>{};
  final marks = <_Linked>[for (final l in linked) if (seen.add(l.logo + l.mark.name)) l];
  final count = linked.length;

  return PCard(
    margin: const EdgeInsets.only(bottom: 10),
    onTap: onTap,
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            PersonAvatar(person, size: 48, tappable: false),
            if (frozen)
              Positioned(
                right: -4,
                bottom: -4,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(color: Brand.danger, shape: BoxShape.circle, border: Border.all(color: context.surfaceColor, width: 2)),
                  child: const Icon(Icons.lock_rounded, size: 11, color: Colors.white),
                ),
              ),
          ],
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              PersonNameText(person, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              const SizedBox(height: 2),
              Text(_text(m, 'accountNumber') ?? _text(m, 'userId') ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: context.mutedColor)),
              const SizedBox(height: 10),
              if (marks.isEmpty)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(Icons.link_off_rounded, size: 14, color: context.mutedColor),
                    const SizedBox(width: 5),
                    Text('No linked accounts', style: TextStyle(fontSize: 12, color: context.mutedColor)),
                  ],
                )
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    for (final l in marks) Tooltip(message: l.name, child: ProviderLogo(l.logo, mark: l.mark, color: l.color, size: 26)),
                    Text('$count of $_waysToLink linked', style: TextStyle(fontSize: 11.5, color: context.mutedColor, fontWeight: FontWeight.w600)),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Text(_money(balance, currency), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            if (chosen != null && chosen != currency && chosenBalance != null) ...<Widget>[
              const SizedBox(height: 2),
              Text(_money(chosenBalance, chosen), style: TextStyle(fontSize: 11.5, color: context.mutedColor, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 8),
            StatusPill(frozen ? 'Frozen' : 'Active', color: frozen ? Brand.danger : Brand.success, dense: true),
          ],
        ),
      ],
    ),
  );
}

// -------------------------------------------------------------------- the pop-up

/// Everything about one wallet, to put above the actions in the pop-up.
Widget adminWalletHeader(BuildContext context, Json m) {
  final linked = _linked(m);
  final stats = <(IconData, String, String, Color)>[];
  final currency = _text(m, 'currency') ?? platformCurrency;
  final transactionCount = _number(m, 'transactionCount');
  if (transactionCount != null) {
    stats.add((Icons.south_west_rounded, 'Money in', _money(_number(m, 'totalDeposited') ?? 0, currency), Brand.success));
    stats.add((Icons.north_east_rounded, 'Money out', _money(_number(m, 'totalWithdrawn') ?? 0, currency), Brand.danger));
    stats.add((Icons.swap_horiz_rounded, 'Transactions', '${transactionCount.toInt()}', context.pal.accent));
    final last = _when(m, 'lastActivityAt');
    stats.add((Icons.bolt_rounded, 'Last activity', last == null ? 'None yet' : timeAgo(last), Brand.warning));
  }

  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      PersonCard(_holder(m), role: 'Account holder', preview: true),
      const SizedBox(height: 12),
      _BalanceCard(m),
      if (stats.isNotEmpty) ...<Widget>[
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, box) {
            final width = (box.maxWidth - 10) / 2;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: <Widget>[for (final s in stats) SizedBox(width: width, child: _Stat(s.$1, s.$2, s.$3, s.$4))],
            );
          },
        ),
      ],
      _Heading('Linked accounts', '${linked.length} of $_waysToLink set up'),
      if (linked.isEmpty)
        PCard(
          child: Row(
            children: <Widget>[
              Icon(Icons.link_off_rounded, size: 20, color: context.mutedColor),
              const SizedBox(width: 12),
              Expanded(child: Text('Nothing is linked to this wallet yet. The owner can add M-Pesa, PayPal, a card, a bank account, Flutterwave or a crypto address from their wallet.', style: TextStyle(fontSize: 13, color: context.mutedColor, height: 1.4))),
            ],
          ),
        )
      else
        for (final l in linked) _LinkedCard(l),
      if (linked.length < _waysToLink) _NotLinked(m, linked),
      const _Heading('Wallet details', null),
      _Details(m),
      const SizedBox(height: 4),
    ],
  );
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard(this.m);

  final Json m;

  @override
  Widget build(BuildContext context) {
    final currency = _text(m, 'currency') ?? platformCurrency;
    final frozen = m['frozen'] == true;
    final chosen = _text(m, 'defaultCurrency');
    final chosenBalance = _number(m, 'defaultCurrencyBalance');
    final account = _text(m, 'accountNumber');
    final opened = _when(m, 'createdAt');
    final hero = context.pal.hero;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(context.radius(22)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[hero, Color.lerp(hero, Colors.black, 0.4) ?? hero],
        ),
        boxShadow: <BoxShadow>[BoxShadow(color: hero.op(0.28), blurRadius: 22, offset: const Offset(0, 10))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.account_balance_wallet_rounded, size: 18, color: Colors.white.op(0.8)),
              const SizedBox(width: 8),
              Text('Wallet balance', style: TextStyle(fontSize: 13, color: Colors.white.op(0.8), fontWeight: FontWeight.w600)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: (frozen ? Brand.danger : Brand.success).op(0.9), borderRadius: BorderRadius.circular(99)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(frozen ? Icons.lock_rounded : Icons.check_circle_rounded, size: 13, color: Colors.white),
                    const SizedBox(width: 5),
                    Text(frozen ? 'Frozen' : 'Active', style: const TextStyle(fontSize: 11.5, color: Colors.white, fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(_money(_number(m, 'balance'), currency), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: Colors.white, height: 1.1)),
          ),
          if (chosen != null && chosen != currency && chosenBalance != null) ...<Widget>[
            const SizedBox(height: 4),
            Text('About ${_money(chosenBalance, chosen)} in the owner\'s chosen currency', style: TextStyle(fontSize: 12.5, color: Colors.white.op(0.78))),
          ] else if (chosen != null && chosen != currency) ...<Widget>[
            const SizedBox(height: 4),
            Text('The owner deals in $chosen, no exchange rate is available right now', style: TextStyle(fontSize: 12.5, color: Colors.white.op(0.78))),
          ],
          const SizedBox(height: 16),
          Container(height: 1, color: Colors.white.op(0.16)),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('Account number', style: TextStyle(fontSize: 11, color: Colors.white.op(0.65), fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(account ?? '-', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, color: Colors.white, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              if (account != null)
                IconButton(
                  tooltip: 'Copy account number',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.copy_rounded, size: 18, color: Colors.white.op(0.85)),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: account));
                    if (context.mounted) showToast(context, 'Account number copied');
                  },
                ),
              if (opened != null) ...<Widget>[
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Text('Opened', style: TextStyle(fontSize: 11, color: Colors.white.op(0.65), fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(formatDate(opened), style: const TextStyle(fontSize: 13.5, color: Colors.white, fontWeight: FontWeight.w700)),
                  ],
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.icon, this.label, this.value, this.color);

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return PCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: <Widget>[
          IconBadge(icon, size: 38, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: context.mutedColor, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, this.note);

  final String title;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 10),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800))),
          if (note != null) Text(note!, style: TextStyle(fontSize: 12, color: context.mutedColor, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _LinkedCard extends StatelessWidget {
  const _LinkedCard(this.link);

  final _Linked link;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: PCard(
        padding: const EdgeInsets.all(14),
        borderColor: link.color.op(0.3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                ProviderLogo(link.logo, mark: link.mark, color: link.color, size: 42),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(link.name, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
                      if (link.heading != null) Text(link.heading!, style: TextStyle(fontSize: 12, color: context.mutedColor)),
                    ],
                  ),
                ),
                const StatusPill('Linked', color: Brand.success, icon: Icons.check_rounded, dense: true),
              ],
            ),
            if (link.lines.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(color: context.pal.panel2, borderRadius: BorderRadius.circular(context.radius(12))),
                child: Column(children: <Widget>[for (final line in link.lines) _LineRow(line)]),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LineRow extends StatelessWidget {
  const _LineRow(this.line);

  final _Line line;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: <Widget>[
          Expanded(flex: 4, child: Text(line.label, style: TextStyle(fontSize: 12.5, color: context.mutedColor))),
          const SizedBox(width: 8),
          Expanded(
            flex: 6,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                if (line.logo != null) ...<Widget>[ProviderLogo(line.logo, mark: MarkKind.card, color: _stripeColor, size: 24), const SizedBox(width: 8)],
                Flexible(child: Text(line.value, textAlign: TextAlign.end, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))),
                if (line.tag != null) ...<Widget>[const SizedBox(width: 8), StatusPill(line.tag!, color: line.tagColor ?? Brand.muted, dense: true)],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// What the wallet does not have linked yet, as small greyed names.
class _NotLinked extends StatelessWidget {
  const _NotLinked(this.m, this.linked);

  final Json m;
  final List<_Linked> linked;

  @override
  Widget build(BuildContext context) {
    final has = <String>{for (final l in linked) l.name};
    final missing = <String>[
      if (!has.contains('M-Pesa')) 'M-Pesa',
      if (!has.contains('Pochi la Biashara')) 'Pochi',
      if (!has.contains('PayPal')) 'PayPal',
      if (!has.contains('Saved cards')) 'Card',
      if (!has.contains('Bank account')) 'Bank account',
      if (!has.contains('Flutterwave')) 'Flutterwave',
      if (!has.contains('Crypto addresses')) 'Crypto',
    ];
    if (missing.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          Text('Not linked', style: TextStyle(fontSize: 12, color: context.mutedColor, fontWeight: FontWeight.w700)),
          for (final name in missing)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(border: Border.all(color: context.borderColor), borderRadius: BorderRadius.circular(99)),
              child: Text(name, style: TextStyle(fontSize: 12, color: context.mutedColor, fontWeight: FontWeight.w600)),
            ),
        ],
      ),
    );
  }
}

/// The plain facts: ids and dates, each one copyable.
class _Details extends StatelessWidget {
  const _Details(this.m);

  final Json m;

  @override
  Widget build(BuildContext context) {
    final rows = <(String, String)>[
      ('Account number', _text(m, 'accountNumber') ?? ''),
      ('Owner id', _text(m, 'userId') ?? ''),
      ('Wallet id', _text(m, 'id') ?? ''),
      ('Wallet currency', _text(m, 'currency') ?? platformCurrency),
      ('Owner\'s chosen currency', _text(m, 'defaultCurrency') ?? platformCurrency),
      ('Opened', formatDateTime(_when(m, 'createdAt'))),
      ('Last changed', formatDateTime(_when(m, 'updatedAt'))),
    ].where((r) => r.$2.isNotEmpty).toList();
    return PCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Column(
        children: <Widget>[
          for (var i = 0; i < rows.length; i++) ...<Widget>[
            if (i > 0) Divider(height: 1, color: context.borderColor),
            InkWell(
              onTap: () async {
                await Clipboard.setData(ClipboardData(text: rows[i].$2));
                if (context.mounted) showToast(context, '${rows[i].$1} copied');
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: <Widget>[
                    Expanded(flex: 4, child: Text(rows[i].$1, style: TextStyle(fontSize: 12.5, color: context.mutedColor))),
                    const SizedBox(width: 8),
                    Expanded(flex: 6, child: Text(rows[i].$2, textAlign: TextAlign.end, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
