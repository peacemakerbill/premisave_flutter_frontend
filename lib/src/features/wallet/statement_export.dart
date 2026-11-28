import '../../core/export/export_models.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/money.dart';
import '../../data/models/wallet_models.dart';

/// A wallet statement as a table to export: the opening and closing balances and the totals above, every entry below.
ExportTable statementTable(WalletStatement s, {String? holder}) {
  final currency = s.transactions.isNotEmpty ? s.transactions.first.currency : platformCurrency;
  String when(DateTime? d) => d == null ? '' : formatDateTime(d);

  final period = <String>[
    if (s.fromDate != null) formatDate(s.fromDate),
    if (s.toDate != null) formatDate(s.toDate),
  ];
  final rows = <List<ExportCell>>[];
  for (final t in s.transactions) {
    final signed = t.isCredit ? t.amount : -t.amount;
    final who = <String>[
      if ((t.description ?? '').isNotEmpty) t.description!,
      if ((t.counterpartyName ?? '').isNotEmpty) t.counterpartyName! else if ((t.counterpartyEmail ?? '').isNotEmpty) t.counterpartyEmail!,
    ];
    rows.add(<ExportCell>[
      ExportCell(when(t.createdAt)),
      ExportCell(who.isEmpty ? sentence(t.type) : who.join(' - ')),
      ExportCell(sentence(t.type)),
      ExportCell(sentence(t.status)),
      ExportCell((t.reference ?? '').isNotEmpty ? t.reference! : (t.account ?? '')),
      ExportCell('${t.isCredit ? '+' : '-'}${formatMoney(t.amount, t.currency)}', number: signed, format: ExportNumberFormat.decimal),
    ]);
  }

  return ExportTable(
    title: 'Wallet statement',
    subtitle: <String>[
      if (holder != null && holder.trim().isNotEmpty) holder.trim(),
      if (period.isNotEmpty) period.join(' to '),
    ].join('   |   '),
    columns: const <ExportColumn>[
      ExportColumn('date', 'Date'),
      ExportColumn('description', 'Description'),
      ExportColumn('type', 'Type'),
      ExportColumn('status', 'Status'),
      ExportColumn('reference', 'Reference'),
      ExportColumn('amount', 'Amount', align: ExportAlign.right),
    ],
    rows: rows,
    summary: <ExportSummaryLine>[
      ExportSummaryLine('Opening balance', formatMoney(s.openingBalance, currency)),
      ExportSummaryLine('Money in', formatMoney(s.totalCredits, currency)),
      ExportSummaryLine('Money out', formatMoney(s.totalDebits, currency)),
      ExportSummaryLine('Closing balance', formatMoney(s.closingBalance, currency), emphasis: true),
    ],
    fileStem: 'wallet_statement',
  );
}
