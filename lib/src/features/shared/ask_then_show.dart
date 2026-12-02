import 'package:material_ui/material_ui.dart';

import '../../core/theme/brand.dart';
import '../../core/widgets/widgets.dart';
import 'export_records.dart';
import 'export_sheet.dart';
import 'resource_form.dart';
import 'resource_view.dart';

/// A form on the screen itself that asks for a few values and shows what the server answers. For questions such as
/// "can this amount be refunded" where the answer is the point.
class AskThenShow extends StatefulWidget {
  const AskThenShow({super.key, required this.fields, required this.submitLabel, required this.fetch, this.intro, this.resultBuilder, this.exportTitle});

  final List<FieldSpec> fields;
  final String submitLabel;
  final String? intro;
  final Future<Json> Function(Json values) fetch;

  /// Shows the answer in a way of its own, for example one that keeps asking until a late answer arrives. Without it the
  /// answer is listed field by field.
  final Widget Function(BuildContext context, Json answer)? resultBuilder;

  /// Offers an Export button above the plain answer, saving it as a file with this title.
  final String? exportTitle;

  @override
  State<AskThenShow> createState() => _AskThenShowState();
}

class _AskThenShowState extends State<AskThenShow> {
  Json? _answer;

  /// Counts the answers, so a second question starts a fresh result and not the old one's polling.
  int _round = 0;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: <Widget>[
        if (widget.intro != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(widget.intro!, style: TextStyle(color: context.mutedColor))),
        ResourceForm(
          fields: widget.fields,
          submitLabel: widget.submitLabel,
          popOnSuccess: false,
          onSubmit: (values) async {
            final r = await widget.fetch(values);
            if (mounted) {
              setState(() {
                _answer = r;
                _round++;
              });
            }
          },
        ),
        if (_answer != null) ...<Widget>[
          const SizedBox(height: 16),
          if (widget.resultBuilder != null)
            KeyedSubtree(key: ValueKey<int>(_round), child: widget.resultBuilder!(context, _answer!))
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (widget.exportTitle != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Align(alignment: Alignment.centerRight, child: ExportButton(tableBuilder: () => tableFromObject(_answer!, title: widget.exportTitle!))),
                  ),
                PCard(child: MapDetail(_answer!)),
              ],
            ),
        ],
      ],
    );
  }
}
