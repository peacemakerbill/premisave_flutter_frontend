import 'package:flutter/material.dart';

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/widgets.dart';
import '../shared/person_widgets.dart';
import '../shared/resource_view.dart';
import '../shared/service_widgets.dart';

/// The rows of the finance lists: who the money belongs to, what it was and how much, with the record's own code in the
/// bottom corner. A record carries only the id of its user, so the name, picture and contacts are looked up and shown, and a tap
/// on the person opens a small profile.
RowView flowRow(IconData icon, String kind) {
  return RowView(
    icon: icon,
    leading: (context, m) => walletRowLeading(context, m, icon),
    header: walletRowHeader,
    title: (m) => flowWhat(m, kind),
    subtitle: (m) => displayValue(m['createdAt'] ?? m['timestamp']),
    status: (m) => pick(m, <String>['status']),
    trailing: flowMoney,
    card: (context, m, onTap) => FlowCard(item: m, kind: kind, icon: icon, onTap: onTap),
  );
}

/// "M-Pesa deposit", "Ad subscription", "Transfer": what the record is, in words.
String flowWhat(Map<String, dynamic> m, String kind) {
  final provider = pick(m, <String>['provider']);
  if (provider.isNotEmpty) return '${brandWords(sentence(provider))} ${kind.toLowerCase()}';
  final what = pick(m, <String>['type', 'service']);
  if (what.isNotEmpty) return brandWords(sentence(what));
  return kind;
}

/// The amount with its currency, such as "USD 0.77".
String? flowMoney(Map<String, dynamic> m) {
  final amount = m['amount'];
  if (amount is! num) return null;
  return formatMoney(amount, pick(m, <String>['currency'], platformCurrency).toUpperCase());
}

/// The same money in the currency it was really paid in, when that is another one: what a person paid by M-Pesa in shillings
/// next to what their wallet was credited in dollars. Null when the record has only one amount.
String? flowPaidAs(Map<String, dynamic> m) {
  final own = pick(m, <String>['currency'], platformCurrency).toUpperCase();
  for (final prefix in <String>['price', 'native']) {
    final amount = m['${prefix}Amount'];
    final currency = pick(m, <String>['${prefix}Currency']).toUpperCase();
    if (amount is num && currency.isNotEmpty && currency != own) {
      return '${prefix == 'price' ? 'Paid' : 'Paid out'} ${formatMoney(amount, currency)}';
    }
  }
  return null;
}

/// The code the record is known by, in capitals: the provider's own reference when there is one, then ours, then its id.
String flowCode(Map<String, dynamic> m) {
  final raw = pick(m, <String>['providerReference', 'mpesaReceiptNumber', 'reference', 'transactionId', 'id']);
  final code = raw.toUpperCase();
  if (code.length <= 22) return code;
  return '${code.substring(0, 10)}...${code.substring(code.length - 8)}';
}

class FlowCard extends StatelessWidget {
  const FlowCard({super.key, required this.item, required this.kind, required this.icon, required this.onTap});

  final Map<String, dynamic> item;
  final String kind;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final people = peopleOf(item);
    final main = people.isEmpty ? null : people.first.$2;
    final second = people.length > 1 ? people[1].$2 : null;
    final what = flowWhat(item, kind);
    final description = pick(item, <String>['description']);
    final status = pick(item, <String>['status']);
    final money = flowMoney(item);
    final paidAs = flowPaidAs(item);
    final code = flowCode(item);
    final when = displayValue(item['createdAt'] ?? item['timestamp']);
    final muted = TextStyle(fontSize: 12.5, color: context.mutedColor);

    Widget name() {
      const bold = TextStyle(fontWeight: FontWeight.w800, fontSize: 15);
      if (main == null) return Text(what, maxLines: 1, overflow: TextOverflow.ellipsis, style: bold);
      if (second == null) return PersonNameText(main, style: bold);
      // A transfer: the two people in it.
      return Row(
        children: <Widget>[
          Flexible(child: PersonNameText(main, style: bold)),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Text('to', style: TextStyle(fontSize: 13, color: context.mutedColor))),
          Flexible(child: PersonNameText(second, style: bold)),
        ],
      );
    }

    return PCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              main != null ? PersonAvatar(main, size: 44, preview: true, fallback: walletRowLeading(context, item, icon)) : walletRowLeading(context, item, icon),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    // Tapping the name opens the small profile, the rest of the card opens the record.
                    if (main == null)
                      name()
                    else
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _preview(context, main),
                        child: name(),
                      ),
                    if (main != null && second == null) PersonContactText(main),
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(main == null ? (description.isEmpty ? '' : description) : what, maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
                    ),
                    if (main != null && description.isNotEmpty)
                      Text(description, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: context.mutedColor.op(0.85))),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  if (money != null) Text(money, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                  if (paidAs != null) Text(paidAs, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: context.mutedColor)),
                  if (status.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 5), child: StatusChip(status)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(child: Text(when, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: context.mutedColor))),
              if (code.isNotEmpty)
                Flexible(
                  child: Text(
                    code,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: TextStyle(fontSize: 11, letterSpacing: 0.5, fontWeight: FontWeight.w700, color: context.mutedColor.op(0.9)),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  void _preview(BuildContext context, PersonRef person) {
    // A Consumer gives the pop-up a reference without making the whole card one.
    showPersonPreviewFrom(context, person);
  }
}
