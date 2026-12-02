import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/call_models.dart';
import '../../data/models/technician_models.dart';
import '../../state/session_controller.dart';
import '../../state/technician_providers.dart';
import '../../roles/permissions.dart';
import '../../roles/role_registry.dart';
import 'job_widgets.dart';
import 'request_job_sheet.dart';
import 'technician_widgets.dart';

/// A technician as a customer sees them: who they are, how they are rated, what they do and charge, what customers said,
/// with the buttons to request a quote, message or call.
class TechnicianProfileScreen extends ConsumerWidget {
  const TechnicianProfileScreen({super.key, required this.userId, this.draft = const JobDraft(), this.lat, this.lng});

  final String userId;
  final JobDraft draft;
  final double? lat;
  final double? lng;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(technicianDetailProvider(userId));
    final meta = ref.watch(technicianMetaProvider);
    final canHire = ref.watch(sessionProvider.select((s) => s.role)).can(Capability.hireTechnicians);
    return SubPage(
      title: 'Technician',
      fallbackRoute: '/repairs',
      body: AsyncBody<TechnicianDetail>(
        value: detail,
        onRetry: () => ref.invalidate(technicianDetailProvider(userId)),
        builder: (d) {
          final t = d.card.technician;
          final names = meta.valueOrNull?.categoryLabel ?? techCategoryName;
          final pal = context.pal;
          final cur = t.currency ?? platformCurrency;
          return PageBody(
            bottomPadding: 60,
            children: <Widget>[
              PCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        UserAvatar(initials: t.initials, imageUrl: t.profilePictureUrl, size: 76, ring: true),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(children: <Widget>[
                                Flexible(child: Text(t.fullName, style: context.display(size: 23, weight: FontWeight.w800, spacing: -0.5), overflow: TextOverflow.ellipsis)),
                                if (t.identityVerified) ...<Widget>[const SizedBox(width: 6), Icon(Icons.verified_rounded, size: 20, color: pal.good)],
                              ]),
                              if (t.headline != null) Padding(padding: const EdgeInsets.only(top: 3), child: Text(t.headline!, style: TextStyle(height: 1.35, color: context.mutedColor))),
                              const SizedBox(height: 8),
                              RatingStars(value: t.ratingAverage, count: t.ratingCount, size: 17),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        AvailabilityPill(availability: t.availability, label: d.card.readyLabel.isEmpty ? t.availabilityLabel : d.card.readyLabel, dense: false),
                        if (t.identityVerified) StatusPill('ID verified', color: pal.good, icon: Icons.badge_outlined, dense: false),
                        if (t.distanceKm != null) StatusPill('${t.distanceKm!.toStringAsFixed(t.distanceKm! < 10 ? 1 : 0)} km away', color: Colors.blueGrey, icon: Icons.near_me_outlined, dense: false),
                      ],
                    ),
                    if (t.availabilityNote != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text('"${t.availabilityNote}"', style: const TextStyle(fontStyle: FontStyle.italic))),
                    if (canHire) ...<Widget>[
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: <Widget>[
                          if (meta.hasValue) PButton(label: 'Request a quote', icon: Icons.request_quote_outlined, onPressed: () => showRequestJobSheet(context, technician: t, meta: meta.value!, draft: draft)),
                          PButton(label: 'Message', icon: Icons.chat_bubble_outline_rounded, kind: PButtonKind.outline, onPressed: () => messageOtherParty(context, ref, t.userId)),
                          PButton(label: 'Call', icon: Icons.call_outlined, kind: PButtonKind.outline, onPressed: () => callOtherParty(context, ref, t.userId, CallMedia.audio)),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              ResponsiveWrap(
                minItemWidth: 140,
                children: <Widget>[
                  StatTile(label: 'Jobs done', value: '${t.jobsCompleted}', icon: Icons.task_alt_rounded),
                  StatTile(label: 'Experience', value: t.yearsExperience == null ? '-' : '${t.yearsExperience} yrs', icon: Icons.history_rounded),
                  StatTile(label: 'Call-out', value: t.callOutFee == null ? '-' : formatMoney(t.callOutFee, cur), icon: Icons.directions_walk_rounded),
                  StatTile(label: 'Per hour', value: t.hourlyRate == null ? '-' : formatMoney(t.hourlyRate, cur), icon: Icons.timer_outlined),
                ],
              ),
              if (t.bio != null) ...<Widget>[const SectionHeader('About'), PCard(child: Text(t.bio!, style: const TextStyle(height: 1.55)))],
              const SectionHeader('Work'),
              PCard(child: ChipWrap(labels: <String>[for (final c in t.categories) names(c)], icons: <IconData>[for (final c in t.categories) tradeIcon(c)])),
              if (t.skills.isNotEmpty) ...<Widget>[const SectionHeader('Skills'), PCard(child: SkillLevelChips(skills: t.skills))],
              const SectionHeader('Where'),
              PCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                  Fact('Based in', t.place),
                  Fact('Travels up to', t.serviceRadiusKm == null ? null : '${t.serviceRadiusKm} km'),
                  Fact('Member since', t.memberSince == null ? null : formatDate(t.memberSince)),
                ]),
              ),
              SectionHeader('Reviews (${t.ratingCount})'),
              PCard(
                child: d.reviews.isEmpty
                    ? const EmptyState(icon: Icons.star_outline_rounded, title: 'No reviews yet', message: 'Reviews appear after customers pay for finished jobs.')
                    : Column(children: <Widget>[for (final r in d.reviews) ReviewTile(r)]),
              ),
            ],
          );
        },
      ),
    );
  }
}
