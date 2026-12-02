import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/technician_models.dart';
import '../../state/technician_providers.dart';
import '../places/device_position.dart';
import 'request_job_sheet.dart';
import 'technician_widgets.dart';

/// Find a technician: only people approved as technicians are listed. The ones who are ready and nearest come first, and
/// each card says how far away they are, how they are rated and whether they can start soon.
class TechnicianFinder extends ConsumerStatefulWidget {
  const TechnicianFinder({super.key, this.draft = const JobDraft()});

  final JobDraft draft;

  @override
  ConsumerState<TechnicianFinder> createState() => _TechnicianFinderState();
}

class _TechnicianFinderState extends ConsumerState<TechnicianFinder> {
  final _search = TextEditingController();
  Timer? _debounce;
  final List<TechnicianCard> _items = <TechnicianCard>[];

  String? _category;
  bool _availableOnly = false;
  bool _within = false;
  double? _minRating;
  String _sort = 'nearest';
  double? _lat;
  double? _lng;
  String? _positionNote;
  bool _locating = false;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  int _page = 0;
  int _total = 0;
  Object? _error;

  static const _sorts = <(String, String)>[
    ('nearest', 'Nearest and ready'),
    ('rating', 'Best rated'),
    ('jobs', 'Most jobs done'),
    ('experience', 'Most experience'),
    ('newest', 'Newest on Premisave'),
  ];

  @override
  void initState() {
    super.initState();
    _category = widget.draft.category;
    if (widget.draft.hasPoint) {
      _lat = widget.draft.latitude;
      _lng = widget.draft.longitude;
      _load(reset: true);
    } else {
      _locate(first: true);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _locate({bool first = false}) async {
    setState(() => _locating = true);
    try {
      final p = await readDevicePosition();
      _lat = p.latitude;
      _lng = p.longitude;
      _positionNote = null;
    } catch (e) {
      _positionNote = 'Turn on location to see who is nearest.';
      _sort = _sort == 'nearest' ? 'rating' : _sort;
    } finally {
      if (mounted) setState(() => _locating = false);
    }
    if (mounted) await _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;
        _page = 0;
      });
    } else {
      setState(() => _loadingMore = true);
    }
    try {
      final res = await ref.read(technicianRepositoryProvider).search(
            category: _category,
            q: _search.text,
            lat: _lat,
            lng: _lng,
            availableOnly: _availableOnly,
            inServiceAreaOnly: _within,
            minRating: _minRating,
            sort: _sort,
            page: _page,
          );
      if (!mounted) return;
      setState(() {
        if (reset) _items.clear();
        _items.addAll(res.content);
        _hasMore = res.hasMore;
        _total = res.totalElements;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  /// Changes a filter and reloads the list.
  void _apply(VoidCallback change) {
    setState(change);
    _load(reset: true);
  }

  void _typed(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => _load(reset: true));
  }

  void _open(TechnicianCard c) {
    // The draft rides along in the link so the profile can offer the request form with the same details.
    final query = <String, String>{...Uri.parse(widget.draft.link).queryParameters, if (_lat != null) 'lat': '$_lat', if (_lng != null) 'lng': '$_lng'};
    context.push(Uri(path: '/technicians/${c.technician.userId}', queryParameters: query.isEmpty ? null : query).toString());
  }

  Future<void> _ask(TechnicianCard c, TechMeta meta) => showRequestJobSheet(context, technician: c.technician, meta: meta, draft: widget.draft);

  @override
  Widget build(BuildContext context) {
    final meta = ref.watch(technicianMetaProvider);
    final pal = context.pal;
    return PageBody(
      onRefresh: () => _load(reset: true),
      children: <Widget>[
        if (widget.draft.title != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: PCard(
              color: pal.accentSoft,
              child: Row(children: <Widget>[
                const IconBadge(Icons.build_circle_outlined, size: 42),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                    const Text('Finding someone for', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                    Text(widget.draft.title!, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                  ]),
                ),
              ]),
            ),
          ),
        PTextField(label: 'Search', controller: _search, hint: 'Skill, name or kind of work', prefixIcon: Icons.search_rounded, onChanged: _typed, textInputAction: TextInputAction.search, onSubmitted: (_) => _load(reset: true)),
        const SizedBox(height: 12),
        ChipRail(
          children: <Widget>[
            ChoiceChip(label: const Text('All work'), selected: _category == null, onSelected: (_) => _apply(() { _category = null; })),
            if (meta.valueOrNull != null)
              for (final c in meta.value!.categories)
                ChoiceChip(
                  avatar: Icon(tradeIcon(c.value), size: 17),
                  label: Text(c.label),
                  selected: _category == c.value,
                  onSelected: (_) => _apply(() { _category = _category == c.value ? null : c.value; }),
                ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            FilterChip(avatar: const Icon(Icons.bolt_rounded, size: 17), label: const Text('Available now'), selected: _availableOnly, onSelected: (v) => _apply(() { _availableOnly = v; })),
            FilterChip(avatar: const Icon(Icons.near_me_outlined, size: 17), label: const Text('Serves my area'), selected: _within, onSelected: _lat == null ? null : (v) => _apply(() { _within = v; })),
            FilterChip(avatar: const Icon(Icons.star_rounded, size: 17), label: const Text('4 stars and up'), selected: _minRating != null, onSelected: (v) => _apply(() { _minRating = v ? 4 : null; })),
            PopupMenuButton<String>(
              tooltip: 'Sort',
              onSelected: (v) => _apply(() { _sort = v; }),
              itemBuilder: (_) => <PopupMenuEntry<String>>[for (final s in _sorts) CheckedPopupMenuItem<String>(value: s.$1, checked: _sort == s.$1, child: Text(s.$2))],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[const Icon(Icons.sort_rounded, size: 19), const SizedBox(width: 6), Text(_sorts.firstWhere((s) => s.$1 == _sort).$2, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))]),
              ),
            ),
          ],
        ),
        if (_positionNote != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: InlineMessage(_positionNote!, actionLabel: _locating ? null : 'Try again', onAction: () => _locate()),
          ),
        const SizedBox(height: 10),
        if (_loading)
          const SkeletonList(shrink: true)
        else if (_error != null)
          ErrorState(error: _error!, onRetry: () => _load(reset: true))
        else if (_items.isEmpty)
          EmptyState(
            icon: Icons.person_search_outlined,
            title: 'No technicians found',
            message: 'Try another kind of work, or turn off a filter. New technicians join all the time.',
            actionLabel: _availableOnly || _within || _minRating != null || _category != null || _search.text.isNotEmpty ? 'Clear filters' : null,
            onAction: () {
              _search.clear();
              setState(() {
                _category = null;
                _availableOnly = false;
                _within = false;
                _minRating = null;
              });
              _load(reset: true);
            },
          )
        else ...<Widget>[
          Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(plural(_total, 'technician'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: context.mutedColor))),
          for (final c in _items)
            TechnicianTile(
              card: c,
              categoryNames: meta.valueOrNull?.categoryLabel ?? techCategoryName,
              onTap: () => _open(c),
              trailing: meta.hasValue
                  ? Tooltip(
                      message: 'Request a quote',
                      child: FilledButton.tonalIcon(
                        onPressed: () => _ask(c, meta.value!),
                        icon: const Icon(Icons.request_quote_outlined, size: 18),
                        label: const Text('Request', style: TextStyle(fontWeight: FontWeight.w800)),
                        style: FilledButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 12)),
                      ),
                    )
                  : null,
            ),
          if (_hasMore)
            Center(child: PButton(label: 'Show more', kind: PButtonKind.outline, loading: _loadingMore, onPressed: () { _page += 1; _load(); })),
        ],
      ],
    );
  }
}
