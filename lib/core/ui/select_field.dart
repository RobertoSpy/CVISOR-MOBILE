import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import '../theme/type.dart';
import 'motion.dart';
import 'pa_icon.dart';

// The select of the sheet forms. Android's own dropdown covers the whole screen on a long list (the cities),
// so the choices come up from the bottom instead: at most 65% of the screen, with a search when they are many.

const _searchAbove = 8;
const _rowHeight = 52.0;

/// `ă â î ș ț` match their plain letters, so "iasi" finds "Iași".
String _fold(String s) {
  var out = s.toLowerCase();
  for (final (from, to) in const [('ă', 'a'), ('â', 'a'), ('î', 'i'), ('ș', 's'), ('ş', 's'), ('ț', 't'), ('ţ', 't')]) {
    out = out.replaceAll(from, to);
  }
  return out;
}

class PaSelectField extends FormField<String> {
  PaSelectField({
    super.key,
    super.initialValue,
    super.validator,
    required String title,
    required List<(String, String)> options,
    required ValueChanged<String?>? onChanged,
    required InputDecoration decoration,
    TextStyle? style,
  }) : super(
          enabled: onChanged != null,
          builder: (state) {
            final label = options.where((o) => o.$1 == state.value).map((o) => o.$2).firstOrNull;
            Future<void> open() async {
              FocusManager.instance.primaryFocus?.unfocus();
              final picked = await showModalBottomSheet<String>(
                context: state.context,
                useRootNavigator: true,
                isScrollControlled: true,
                useSafeArea: true,
                backgroundColor: Colors.white,
                shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
                builder: (_) => _Choices(title: title, options: options, value: state.value),
              );
              if (picked == null || !state.mounted) return;
              state.didChange(picked);
              onChanged?.call(picked);
            }

            return Semantics(
              button: true,
              label: title,
              child: PressScale(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onChanged == null ? null : open,
                  child: InputDecorator(
                    decoration: decoration.copyWith(errorText: state.errorText, enabled: onChanged != null),
                    child: Row(children: [
                      Expanded(child: Text(label ?? 'Alege', maxLines: 1, overflow: TextOverflow.ellipsis, style: label == null ? PaType.text(15, weight: FontWeight.w500, color: Pa.soft) : style)),
                      const SizedBox(width: 8),
                      const PaIcon('down', size: 16, color: Pa.b700),
                    ]),
                  ),
                ),
              ),
            );
          },
        );
}

class _Choices extends StatefulWidget {
  const _Choices({required this.title, required this.options, required this.value});
  final String title;
  final List<(String, String)> options;
  final String? value;
  @override
  State<_Choices> createState() => _ChoicesState();
}

class _ChoicesState extends State<_Choices> {
  String _query = '';
  late final ScrollController _scroll;

  @override
  void initState() {
    super.initState();
    // the chosen one opens in view
    final at = widget.options.indexWhere((o) => o.$1 == widget.value);
    _scroll = ScrollController(initialScrollOffset: at > 3 ? (at - 2) * _rowHeight : 0);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final search = widget.options.length > _searchAbove;
    final shown = _query.isEmpty ? widget.options : widget.options.where((o) => _fold(o.$2).contains(_fold(_query))).toList();
    final full = mq.size.height * .65;
    final room = mq.size.height - mq.viewInsets.bottom - mq.padding.top - 24;
    final height = search ? (full < room ? full : room) : null;
    final list = ListView.builder(
      controller: _scroll,
      shrinkWrap: !search,
      padding: EdgeInsets.fromLTRB(12, 4, 12, 12 + mq.padding.bottom),
      itemCount: shown.length,
      itemExtent: _rowHeight,
      itemBuilder: (context, i) {
        final option = shown[i], selected = option.$1 == widget.value;
        return PressScale(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.of(context).pop(option.$1),
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 2),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(color: selected ? Pa.b50 : null, borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                Expanded(child: Text(option.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(15, weight: selected ? FontWeight.w700 : FontWeight.w500, color: selected ? Pa.b700 : Pa.ink))),
                if (selected) const PaIcon('fiCheck', size: 16, color: Pa.b600, strokeWidth: 2),
              ]),
            ),
          ),
        );
      },
    );
    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: SizedBox(
        height: height,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(height: 10),
          Center(child: Container(width: 44, height: 4, decoration: BoxDecoration(color: Pa.b100, borderRadius: BorderRadius.circular(99)))),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
            child: Text(widget.title.replaceAll(RegExp(r'\s*\*$'), ''), style: PaType.h3),
          ),
          if (search)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: TextField(
                onChanged: (v) => setState(() {
                  _query = v;
                  if (_scroll.hasClients) _scroll.jumpTo(0);
                }),
                style: PaType.text(15, weight: FontWeight.w500, color: Pa.ink),
                decoration: InputDecoration(
                  hintText: 'Caută',
                  hintStyle: PaType.text(15, weight: FontWeight.w500, color: Pa.soft),
                  isDense: true,
                  filled: true,
                  fillColor: Pa.b50,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none),
                ),
              ),
            ),
          if (search) Expanded(child: list) else Flexible(child: list),
        ]),
      ),
    );
  }
}
