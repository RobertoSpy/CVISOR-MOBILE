export '../../core/media_upload.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/custom_select.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/widgets.dart';
import 'faculty_ui.dart';

// Uploads (POST /api/upload, the Bunny video upload of shared/lib/media/uploadBunny.ts), the app-kit
// DateField, RomaniaCitySelect and the dashed `.upbox` the publishing and profile forms share.

/// `.upbox`: a 1.5px dashed b200 frame (radius 16, #fbfdff, padding 10).
class DashedBox extends StatelessWidget {
  const DashedBox({super.key, required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => PaPressable(
        onTap: onTap,
        child: CustomPaint(
          painter: _Dashes(),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: const Color(0xFFFBFDFF), borderRadius: BorderRadius.circular(16)),
            child: child,
          ),
        ),
      );
}

class _Dashes extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius((Offset.zero & size).deflate(.75), const Radius.circular(16));
    final paint = Paint()..color = Pa.b200..style = PaintingStyle.stroke..strokeWidth = 1.5;
    for (final metric in (Path()..addRRect(rrect)).computeMetrics()) {
      var t = 0.0;
      while (t < metric.length) {
        canvas.drawPath(metric.extractPath(t, (t + 4.5).clamp(0, metric.length)), paint);
        t += 9;
      }
    }
  }

  @override
  bool shouldRepaint(_Dashes oldDelegate) => false;
}

/// `.fill.thin` without the grow animation (a progress that moves on its own).
class ThinProgress extends StatelessWidget {
  const ThinProgress(this.percent, {super.key});
  final int percent;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Container(height: 8, color: Pa.b50, child: FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: (percent / 100).clamp(0, 1),
            child: const DecoratedBox(decoration: BoxDecoration(gradient: Pa.fillGradient)))),
      );
}

/// RomaniaCitySelect: the city list of /api/cities in a CustomSelect.
final citiesProvider = FutureProvider<List<String>>((ref) async {
  final r = asMap(await api.get('/api/cities'));
  return asList(r['cities']).map((c) => str(c['name'])).toList();
});

class FacCitySelect extends ConsumerWidget {
  const FacCitySelect({super.key, required this.value, required this.onChanged, required this.placeholder});
  final String value, placeholder;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(citiesProvider);
    final cities = v.value ?? const <String>[];
    return CustomSelect(
      value: value, onChanged: onChanged,
      options: [for (final c in cities) (c, c)],
      placeholder: v.isLoading ? 'Se încarcă orașele...' : placeholder,
      enabled: !v.isLoading && cities.isNotEmpty,
    );
  }
}

String _pad(int n) => n.toString().padLeft(2, '0');
String _iso(DateTime d) => '${d.year}-${_pad(d.month)}-${_pad(d.day)}';

/// DateField (app-kit): the date in words in a `.ctl`, a calendar in a sheet; value `YYYY-MM-DD` or ''.
class FacDateField extends ConsumerWidget {
  const FacDateField({super.key, required this.value, required this.onChanged, required this.title, this.min, this.max, this.isRequired = false, this.enabled = true});
  final String value, title;
  final String? min, max;
  final bool isRequired, enabled;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final v = value.length >= 10 ? value.substring(0, 10) : '';
    final label = v.isEmpty ? '' : fmtDate(v, 'd MMMM y', d.locale, capitalize: false);
    return Opacity(
      opacity: enabled ? 1 : .55,
      child: PaPressable(
        onTap: enabled ? () => _openCalendar(context, d) : null,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: const Color(0xFFFBFDFF), borderRadius: BorderRadius.circular(14), border: Border.all(color: Pa.b100)),
          child: Row(children: [
            Expanded(child: Text(label.isEmpty ? (d.isEn ? 'Pick a date' : 'Alege data') : label, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: PaType.text(15, weight: FontWeight.w500, color: label.isEmpty ? Pa.soft : Pa.ink, height: PaType.normalGeist))),
            const SizedBox(width: 8),
            const PaIcon('calendar', size: 18, color: Pa.soft),
          ]),
        ),
      ),
    );
  }

  void _openCalendar(BuildContext context, Dict d) {
    showFacSheet(context, builder: (ctx) => _Calendar(value: value.length >= 10 ? value.substring(0, 10) : '', min: min?.substring(0, 10), max: max?.substring(0, 10), clearable: !isRequired, title: title, en: d.isEn, locale: d.locale,
        onPick: (v) { onChanged(v); Navigator.of(ctx).pop(); }));
  }
}

class _Calendar extends StatefulWidget {
  const _Calendar({required this.value, required this.min, this.max, required this.clearable, required this.title, required this.en, required this.locale, required this.onPick});
  final String value, title, locale;
  final String? min, max;
  final bool clearable, en;
  final ValueChanged<String> onPick;
  @override
  State<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<_Calendar> {
  late DateTime _view;
  final _today = _iso(DateTime.now());

  @override
  void initState() {
    super.initState();
    final start = DateTime.tryParse(widget.value.isNotEmpty ? widget.value : (widget.min != null && widget.min!.compareTo(_today) > 0 ? widget.min! : _today)) ?? DateTime.now();
    _view = DateTime(start.year, start.month);
  }

  bool _outside(String c) => (widget.min != null && c.compareTo(widget.min!) < 0) || (widget.max != null && c.compareTo(widget.max!) > 0);

  @override
  Widget build(BuildContext context) {
    final lead = (DateTime(_view.year, _view.month, 1).weekday + 6) % 7;
    final count = DateTime(_view.year, _view.month + 1, 0).day;
    final month = fmtDate(DateTime(_view.year, _view.month, 15), 'LLLL y', widget.locale);
    final weekdays = [for (var i = 0; i < 7; i++) fmtDate(DateTime(2024, 1, 1 + i, 12), 'EEEEE', widget.locale)];
    Widget ib(String icon, String label, int delta) => PaPressable(
          onTap: () => setState(() => _view = DateTime(_view.year, _view.month + delta)), semanticLabel: label,
          child: SizedBox(width: 44, height: 44, child: Center(child: PaIcon(icon, size: 22, color: Pa.ink))),
        );
    final cells = <Widget>[
      for (final w in weekdays) Padding(padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(w.toUpperCase(), textAlign: TextAlign.center, style: PaType.text(12, weight: FontWeight.w600, color: Pa.soft))),
      for (var i = 0; i < lead; i++) const SizedBox(),
      for (var day = 1; day <= count; day++) Builder(builder: (_) {
        final c = _iso(DateTime(_view.year, _view.month, day));
        final chosen = c == widget.value;
        final off = _outside(c);
        return Opacity(
          opacity: off ? .35 : 1,
          child: PaPressable(
            onTap: off ? null : () => widget.onPick(c), scale: .92,
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                gradient: chosen ? Pa.brandGradient : null,
                border: !chosen && c == _today ? Border.all(color: Pa.b200, width: 2) : null,
              ),
              child: Text('$day', style: PaType.text(15, weight: FontWeight.w600, color: chosen ? Colors.white : off ? Pa.soft : Pa.ink, height: PaType.normalGeist)),
            ),
          ),
        );
      }),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FacSheetHead(title: widget.title),
      Row(children: [
        ib('arrowLeft', widget.en ? 'Previous month' : 'Luna anterioară', -1),
        Expanded(child: Text(month, textAlign: TextAlign.center, style: PaType.text(17, weight: FontWeight.w700, color: Pa.ink))),
        ib('arrowRight', widget.en ? 'Next month' : 'Luna următoare', 1),
      ]),
      const SizedBox(height: 10),
      GridView.count(crossAxisCount: 7, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 4, crossAxisSpacing: 4,
          childAspectRatio: 1, children: cells),
      const SizedBox(height: 14),
      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        if (widget.clearable && widget.value.isNotEmpty) ...[
          PaButton(widget.en ? 'Clear' : 'Șterge', kind: PaBtnKind.ghost, onTap: () => widget.onPick('')),
          const SizedBox(width: 8),
        ],
        PaButton(widget.en ? 'Today' : 'Azi', kind: PaBtnKind.soft, onTap: _outside(_today) ? null : () => widget.onPick(_today)),
      ]),
    ]);
  }
}
