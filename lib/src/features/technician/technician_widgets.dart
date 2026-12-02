import 'package:material_ui/material_ui.dart';

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/technician_models.dart';

/// The icon for a kind of work. Unknown kinds get a spanner.
IconData tradeIcon(String category) {
  switch (category.toUpperCase()) {
    case 'PLUMBING':
      return Icons.plumbing_rounded;
    case 'ELECTRICAL':
      return Icons.electrical_services_rounded;
    case 'CARPENTRY':
      return Icons.carpenter_rounded;
    case 'PAINTING':
      return Icons.format_paint_rounded;
    case 'MASONRY':
      return Icons.construction_rounded;
    case 'ROOFING':
      return Icons.roofing_rounded;
    case 'TILING':
      return Icons.grid_view_rounded;
    case 'WELDING':
      return Icons.local_fire_department_rounded;
    case 'HVAC':
      return Icons.ac_unit_rounded;
    case 'APPLIANCE_REPAIR':
      return Icons.kitchen_rounded;
    case 'LOCKSMITH':
      return Icons.key_rounded;
    case 'GLAZING':
      return Icons.window_rounded;
    case 'CLEANING':
      return Icons.cleaning_services_rounded;
    case 'PEST_CONTROL':
      return Icons.pest_control_rounded;
    case 'GARDENING':
      return Icons.yard_rounded;
    case 'WATER_AND_SOLAR':
      return Icons.solar_power_rounded;
    default:
      return Icons.handyman_rounded;
  }
}

/// A money amount in a job's currency. Cents show only when there are some.
String jobMoney(num? amount, [String currency = platformCurrency]) => formatMoney(amount, currency);

/// Read only stars with the rounded average and the count beside them.
class RatingStars extends StatelessWidget {
  const RatingStars({super.key, required this.value, this.count, this.size = 16, this.showNumber = true});

  final double value;
  final int? count;
  final double size;
  final bool showNumber;

  @override
  Widget build(BuildContext context) {
    final filled = value.round().clamp(0, 5);
    final none = (count ?? 1) == 0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var i = 1; i <= 5; i++)
          Icon(i <= filled && !none ? Icons.star_rounded : Icons.star_outline_rounded, size: size, color: i <= filled && !none ? Brand.gold : context.mutedColor.op(0.55)),
        if (showNumber) ...<Widget>[
          const SizedBox(width: 6),
          Text(
            none ? 'No ratings yet' : value.toStringAsFixed(1) + (count == null ? '' : ' (${count!})'),
            style: TextStyle(fontSize: size * 0.8, fontWeight: FontWeight.w700, color: context.mutedColor),
          ),
        ],
      ],
    );
  }
}

/// Tap a star to choose a rating from 1 to 5.
class StarPicker extends StatelessWidget {
  const StarPicker({super.key, required this.value, required this.onChanged, this.size = 40});

  final int value;
  final ValueChanged<int> onChanged;
  final double size;

  static const List<String> words = <String>['Tap a star', 'Poor', 'Fair', 'Good', 'Very good', 'Excellent'];

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            for (var i = 1; i <= 5; i++)
              IconButton(
                tooltip: '$i ${i == 1 ? 'star' : 'stars'}',
                visualDensity: VisualDensity.compact,
                onPressed: () => onChanged(i),
                icon: Icon(i <= value ? Icons.star_rounded : Icons.star_outline_rounded, size: size, color: i <= value ? Brand.gold : context.mutedColor),
              ),
          ],
        ),
        Text(words[value.clamp(0, 5)], style: TextStyle(fontWeight: FontWeight.w700, color: context.mutedColor)),
      ],
    );
  }
}

Color availabilityColor(BuildContext context, String availability) {
  switch (availability) {
    case 'AVAILABLE':
      return context.pal.good;
    case 'BUSY':
      return context.pal.warn;
    default:
      return context.mutedColor;
  }
}

class AvailabilityPill extends StatelessWidget {
  const AvailabilityPill({super.key, required this.availability, this.label, this.dense = true});

  final String availability;
  final String? label;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final text = (label != null && label!.isNotEmpty) ? label! : (availability == 'AVAILABLE' ? 'Available' : availability == 'BUSY' ? 'Busy' : 'Offline');
    return StatusPill(text, color: availabilityColor(context, availability), icon: Icons.circle, dense: dense);
  }
}

Color jobColor(BuildContext context, String status) {
  final pal = context.pal;
  switch (status) {
    case 'REQUESTED':
      return Brand.info;
    case 'NEGOTIATING':
      return pal.warn;
    case 'AGREED':
    case 'IN_PROGRESS':
      return Brand.goldDeep;
    case 'WORK_DONE':
      return pal.warn;
    case 'COMPLETED':
      return pal.good;
    case 'DECLINED':
    case 'CANCELLED':
      return pal.bad;
    default:
      return context.mutedColor;
  }
}

IconData jobIcon(String status) {
  switch (status) {
    case 'REQUESTED':
      return Icons.mark_email_unread_outlined;
    case 'NEGOTIATING':
      return Icons.forum_outlined;
    case 'AGREED':
      return Icons.handshake_outlined;
    case 'IN_PROGRESS':
      return Icons.build_rounded;
    case 'WORK_DONE':
      return Icons.task_alt_rounded;
    case 'COMPLETED':
      return Icons.verified_rounded;
    case 'DECLINED':
      return Icons.do_not_disturb_alt_rounded;
    case 'CANCELLED':
      return Icons.cancel_outlined;
    default:
      return Icons.circle_outlined;
  }
}

class JobStatusPill extends StatelessWidget {
  const JobStatusPill(this.job, {super.key, this.dense = true});

  final JobModel job;
  final bool dense;

  @override
  Widget build(BuildContext context) =>
      StatusPill(job.statusLabel.isEmpty ? job.status : job.statusLabel, color: jobColor(context, job.status), icon: jobIcon(job.status), dense: dense);
}

/// A row of chips for work types or skills.
class ChipWrap extends StatelessWidget {
  const ChipWrap({super.key, required this.labels, this.icons, this.max});

  final List<String> labels;
  final List<IconData>? icons;
  final int? max;

  @override
  Widget build(BuildContext context) {
    final shown = max == null ? labels : labels.take(max!).toList();
    final hidden = labels.length - shown.length;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: <Widget>[
        for (var i = 0; i < shown.length; i++) _Tag(shown[i], icon: icons != null && i < icons!.length ? icons![i] : null),
        if (hidden > 0) _Tag('+$hidden more', muted: true),
      ],
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.label, {this.icon, this.muted = false});

  final String label;
  final IconData? icon;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: muted ? Colors.transparent : pal.accentSoft, borderRadius: BorderRadius.circular(99), border: muted ? Border.all(color: context.borderColor) : null),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[Icon(icon, size: 14, color: pal.accent), const SizedBox(width: 5)],
          Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: muted ? context.mutedColor : pal.accent)),
        ],
      ),
    );
  }
}

/// The skills a technician lists, each with how good they are.
class SkillLevelChips extends StatelessWidget {
  const SkillLevelChips({super.key, required this.skills, this.onRemove});

  final List<TechSkill> skills;
  final ValueChanged<TechSkill>? onRemove;

  static int _rank(String level) {
    switch (level) {
      case 'EXPERT':
        return 4;
      case 'ADVANCED':
        return 3;
      case 'INTERMEDIATE':
        return 2;
      default:
        return 1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        for (final s in skills)
          Container(
            padding: EdgeInsets.fromLTRB(12, 7, onRemove == null ? 12 : 4, 7),
            decoration: BoxDecoration(color: context.surfaceColor, borderRadius: BorderRadius.circular(14), border: Border.all(color: context.borderColor)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Flexible(child: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5), overflow: TextOverflow.ellipsis)),
                const SizedBox(width: 8),
                // Four small bars show the level at a glance.
                for (var i = 1; i <= 4; i++)
                  Container(
                    width: 6,
                    height: 12 + i * 2.0,
                    margin: const EdgeInsets.only(right: 2),
                    decoration: BoxDecoration(color: i <= _rank(s.level) ? pal.accent : context.borderColor, borderRadius: BorderRadius.circular(2)),
                  ),
                const SizedBox(width: 6),
                Text(s.levelLabel, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: context.mutedColor)),
                if (s.years != null) Text(' · ${s.years}y', style: TextStyle(fontSize: 11.5, color: context.mutedColor)),
                if (onRemove != null)
                  IconButton(
                    tooltip: 'Remove ${s.name}',
                    visualDensity: VisualDensity.compact,
                    iconSize: 16,
                    onPressed: () => onRemove!(s),
                    icon: const Icon(Icons.close_rounded),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A small headline figure used inside cards.
class MiniFact extends StatelessWidget {
  const MiniFact(this.icon, this.text, {super.key, this.color});

  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.mutedColor;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icon, size: 15, color: c),
        const SizedBox(width: 5),
        Flexible(child: Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c), overflow: TextOverflow.ellipsis)),
      ],
    );
  }
}

/// One technician in a list: picture, name, rating, distance, readiness and rates.
class TechnicianTile extends StatelessWidget {
  const TechnicianTile({super.key, required this.card, required this.categoryNames, this.onTap, this.trailing});

  final TechnicianCard card;
  final String Function(String category) categoryNames;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = card.technician;
    final pal = context.pal;
    final ready = card.readyNow;
    return PCard(
      onTap: onTap,
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  UserAvatar(initials: t.initials, imageUrl: t.profilePictureUrl, size: 56),
                  Positioned(
                    right: -1,
                    bottom: -1,
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(color: availabilityColor(context, t.availability), shape: BoxShape.circle, border: Border.all(color: context.surfaceColor, width: 2.5)),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(child: Text(t.fullName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                        if (t.identityVerified) ...<Widget>[const SizedBox(width: 6), Icon(Icons.verified_rounded, size: 17, color: pal.good)],
                      ],
                    ),
                    if (t.headline != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(t.headline!, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: context.mutedColor, height: 1.3))),
                    const SizedBox(height: 6),
                    RatingStars(value: t.ratingAverage, count: t.ratingCount, size: 15),
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: <Widget>[
              MiniFact(ready ? Icons.bolt_rounded : Icons.schedule_rounded, card.readyLabel.isEmpty ? t.availabilityLabel : card.readyLabel, color: ready ? pal.good : context.mutedColor),
              if (t.distanceKm != null) MiniFact(Icons.near_me_outlined, t.distanceKm! < 1 ? 'Under 1 km away' : '${t.distanceKm!.toStringAsFixed(t.distanceKm! < 10 ? 1 : 0)} km away'),
              if (t.place.isNotEmpty && t.distanceKm == null) MiniFact(Icons.place_outlined, t.place),
              MiniFact(Icons.task_alt_rounded, '${plural(t.jobsCompleted, 'job')} done'),
              if (t.callOutFee != null) MiniFact(Icons.payments_outlined, 'Call-out ${jobMoney(t.callOutFee, t.currency ?? platformCurrency)}'),
              if (t.hourlyRate != null) MiniFact(Icons.timer_outlined, '${jobMoney(t.hourlyRate, t.currency ?? platformCurrency)}/hour'),
            ],
          ),
          const SizedBox(height: 12),
          ChipWrap(labels: <String>[for (final c in t.categories) categoryNames(c)], icons: <IconData>[for (final c in t.categories) tradeIcon(c)], max: 4),
        ],
      ),
    );
  }
}

/// A "key: value" line for details.
class Fact extends StatelessWidget {
  const Fact(this.label, this.value, {super.key});

  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) {
    if (value == null || value!.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(width: 120, child: Text(label, style: TextStyle(fontSize: 13, color: context.mutedColor))),
          Expanded(child: Text(value!, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }
}

/// A review: who, how many stars, when and what they wrote.
class ReviewTile extends StatelessWidget {
  const ReviewTile(this.review, {super.key});

  final TechReview review;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: Text(review.raterName, style: const TextStyle(fontWeight: FontWeight.w800))),
              Text(timeAgo(review.createdAt), style: TextStyle(fontSize: 12, color: context.mutedColor)),
            ],
          ),
          const SizedBox(height: 3),
          RatingStars(value: review.stars.toDouble(), size: 15, showNumber: false),
          if (review.comment != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(review.comment!, style: const TextStyle(height: 1.4))),
        ],
      ),
    );
  }
}
