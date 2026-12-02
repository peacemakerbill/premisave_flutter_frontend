import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/brand.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/listing_models.dart';
import '../../state/providers.dart';
import '../../state/service_providers.dart';
import '../shared/person_widgets.dart';
import '../shared/service_widgets.dart';

/// The guest or host of a booking, with the picture and contacts the service sent.
PersonRef bookingPerson(Map<String, dynamic> m, String? name) {
  String? text(Object? v) => v is String && v.isNotEmpty ? v : null;
  return PersonRef(id: text(m['id']), email: text(m['email']), name: name, picture: text(m['profilePictureUrl']));
}

/// Bookings of short stays. [asOwner] switches from the stays the person booked to the stays booked on their listings.
class BookingsScreen extends ConsumerWidget {
  const BookingsScreen({super.key, this.asOwner = false});

  final bool asOwner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = asOwner ? receivedBookingsProvider : myBookingsProvider;
    return AsyncBody<List<BookingModel>>(
      value: ref.watch(provider),
      onRetry: () => ref.invalidate(provider),
      builder: (items) => PageBody(
        maxWidth: 760,
        onRefresh: () async => ref.invalidate(provider),
        children: items.isEmpty
            ? <Widget>[
                SizedBox(
                  height: 340,
                  child: EmptyState(
                    icon: Icons.event_available_outlined,
                    title: asOwner ? 'No bookings on your listings yet' : 'No bookings yet',
                    message: asOwner ? 'Stays booked on your listings appear here.' : 'Book a short stay from Explore and it appears here.',
                  ),
                ),
              ]
            : <Widget>[for (final b in items) BookingCard(booking: b, asOwner: asOwner)],
      ),
    );
  }
}

class BookingCard extends ConsumerStatefulWidget {
  const BookingCard({super.key, required this.booking, required this.asOwner});

  final BookingModel booking;
  final bool asOwner;

  @override
  ConsumerState<BookingCard> createState() => _BookingCardState();
}

class _BookingCardState extends ConsumerState<BookingCard> {
  bool _busy = false;

  Future<void> _cancel() async {
    final b = widget.booking;
    setState(() => _busy = true);
    try {
      final repo = ref.read(listingRepositoryProvider);
      final quote = await repo.cancellationQuote(b.id);
      if (!mounted) return;
      final ok = await confirmDialog(
        context,
        title: 'Cancel this booking?',
        message: quote.message ??
            'You get back ${formatMoney(quote.refundAmount, quote.currency)} (${quote.refundPercent}%) under the cancellation policy.',
        confirmLabel: 'Cancel booking',
        cancelLabel: 'Keep it',
        danger: true,
      );
      if (!ok || !mounted) return;
      final sure = await confirmDialog(
        context,
        title: 'Are you sure?',
        message: 'The booking is cancelled straight away and this cannot be taken back.',
        confirmLabel: 'Yes, cancel it',
        cancelLabel: 'Keep it',
        danger: true,
      );
      if (!sure) return;
      await repo.cancelBooking(b.id);
      ref.invalidate(myBookingsProvider);
      ref.invalidate(receivedBookingsProvider);
      ref.invalidate(walletProvider);
      if (mounted) showToast(context, 'Booking cancelled');
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _open(String title) {
    final b = widget.booking;
    showFormSheet<void>(
      context,
      title: title,
      subtitle: widget.asOwner ? 'Booked by ${b.tenantName ?? 'a guest'}' : 'Hosted by ${b.ownerName ?? 'the owner'}',
      child: _BookingDetails(
        booking: b,
        asOwner: widget.asOwner,
        busy: _busy,
        onCancel: () async {
          Navigator.of(context).pop();
          await _cancel();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.booking;
    final title = ref.watch(listingTitleProvider(b.listingId));
    final who = widget.asOwner ? b.tenantName : b.ownerName;
    final whoRef = bookingPerson(widget.asOwner ? b.tenant : b.owner, who);
    return PCard(
      margin: const EdgeInsets.only(bottom: 12),
      onTap: () => _open(title.maybeWhen(data: (t) => t, orElse: () => 'Booking')),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  title.maybeWhen(data: (t) => t, orElse: () => 'Booking'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
              StatusChip(b.status),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Icon(Icons.event_outlined, size: 16, color: context.mutedColor),
              const SizedBox(width: 6),
              Text('${formatDate(b.checkIn)} to ${formatDate(b.checkOut)}', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
            ],
          ),
          if (who != null || whoRef.isKnown)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: PersonLine(whoRef, size: 30, detail: widget.asOwner ? 'Guest' : 'Host'),
            ),
          const SizedBox(height: 8),
          KeyValueLine('Total', formatMoney(b.totalAmount, b.currency), bold: true),
          if (b.escrowStatus != null) KeyValueLine('Payment', sentence(b.escrowStatus)),
          if (b.refundAmount != null && b.status == 'CANCELLED') KeyValueLine('Refunded', formatMoney(b.refundAmount, b.currency)),
          if (b.status == 'NEEDS_REVIEW')
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: InlineMessage('The payment result could not be confirmed. Staff are checking it.', kind: MessageKind.warning),
            ),
          if (b.cancellable) ...<Widget>[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: PButton(label: 'Cancel booking', kind: PButtonKind.outline, small: true, loading: _busy, onPressed: _cancel),
            ),
          ],
        ],
      ),
    );
  }
}

/// Everything about one booking, shown when its card is opened.
class _BookingDetails extends StatelessWidget {
  const _BookingDetails({required this.booking, required this.asOwner, required this.busy, required this.onCancel});

  final BookingModel booking;
  final bool asOwner;
  final bool busy;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final nights = b.checkIn != null && b.checkOut != null ? b.checkOut!.difference(b.checkIn!).inDays : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (asOwner && (b.tenantName != null || b.tenant.isNotEmpty))
          PersonCard(bookingPerson(b.tenant, b.tenantName), role: 'Guest'),
        if (!asOwner && (b.ownerName != null || b.owner.isNotEmpty))
          PersonCard(bookingPerson(b.owner, b.ownerName), role: 'Host'),
        Align(alignment: Alignment.centerLeft, child: StatusChip(b.status)),
        const SizedBox(height: 12),
        if (b.checkIn != null) KeyValueLine('Check in', formatDate(b.checkIn!)),
        if (b.checkOut != null) KeyValueLine('Check out', formatDate(b.checkOut!)),
        if (nights != null && nights > 0) KeyValueLine('Length of stay', plural(nights, 'night')),
        if (b.units != null && b.units! > 1) KeyValueLine('Units', '${b.units}'),
        const Divider(height: 24),
        KeyValueLine('Total', formatMoney(b.totalAmount, b.currency), bold: true),
        if (b.priceUnit != null) KeyValueLine('Priced', sentence(b.priceUnit)),
        if (b.escrowStatus != null) KeyValueLine('Payment', sentence(b.escrowStatus)),
        if (b.refundAmount != null && b.status == 'CANCELLED') KeyValueLine('Refunded', formatMoney(b.refundAmount, b.currency)),
        if (b.cancellationPolicy != null) KeyValueLine('Cancellation policy', sentence(b.cancellationPolicy)),
        if (b.message != null && b.message!.isNotEmpty) ...<Widget>[
          const Divider(height: 24),
          Text('Message', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: context.mutedColor)),
          const SizedBox(height: 4),
          Text(b.message!, style: const TextStyle(fontSize: 14, height: 1.4)),
        ],
        if (b.status == 'NEEDS_REVIEW')
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: InlineMessage('The payment result could not be confirmed. Staff are checking it.', kind: MessageKind.warning),
          ),
        if (b.cancellable) ...<Widget>[
          const SizedBox(height: 16),
          PButton(label: 'Cancel booking', kind: PButtonKind.outline, loading: busy, expand: true, onPressed: onCancel),
        ],
      ],
    );
  }
}
