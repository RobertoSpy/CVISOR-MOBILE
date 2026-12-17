import 'package:flutter/material.dart';

import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/widgets.dart';
import '../../core/ui/motion.dart';

/// A place or a section of the register: its address, label, icon and what waits in it.
class RegNavItem {
  const RegNavItem(this.value, this.label, this.icon, {this.count = 0});
  final String value, label, icon;
  final int count;
}

/// The register's navigation, as the site's `.reg-nav`: one card, the places on top (two to a row on a phone, with what
/// waits in them) and, under them, the sections of the open place. Both wrap, so every tab stays reachable and nothing
/// is cut at the screen's edge.
class RegNav extends StatelessWidget {
  const RegNav({super.key, required this.zones, required this.zone, required this.onZone, this.sections = const [], this.section, this.onSection});
  final List<RegNavItem> zones, sections;
  final String zone;
  final String? section;
  final ValueChanged<String> onZone;
  final ValueChanged<String>? onSection;

  @override
  Widget build(BuildContext context) => MediaQuery.sizeOf(context).width <= 640 ? _phone(MediaQuery.sizeOf(context).width <= 360) : _wide();

  /// A phone (hub.css, max-width 640px): the places are one bar of equal segments, the icon over its label, like an
  /// app's tab bar, with what waits in a place as a dot on its icon; the open place's sections stand apart under it as a
  /// grid of two, the open one filled, an odd last one across the row. Every tab stays in sight, nothing scrolls sideways.
  Widget _phone(bool compact) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: EdgeInsets.all(compact ? 3 : 4),
          decoration: BoxDecoration(
            color: Colors.white, border: Border.all(color: Pa.line), borderRadius: BorderRadius.circular(18),
            boxShadow: const [BoxShadow(color: Color(0x0A0F172A), blurRadius: 10, offset: Offset(0, 2))],
          ),
          child: SlidingGroup(
            index: zones.indexWhere((z) => z.value == zone), count: zones.length,
            indicator: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(14)),
            builder: (_, tab) => Row(children: [
              for (final (i, z) in zones.indexed) ...[
                if (i > 0 && !compact) const SizedBox(width: 2),
                Expanded(child: tab(i, _ZoneTab(compact: compact, item: z, active: z.value == zone, onTap: () => onZone(z.value)))),
              ],
            ]),
          ),
        ),
        if (sections.isNotEmpty) ...[
          const SizedBox(height: 10),
          SlidingGroup(
            index: sections.indexWhere((s) => s.value == section), count: sections.length,
            indicator: BoxDecoration(color: Pa.b600, borderRadius: BorderRadius.circular(12)),
            tabBackground: BoxDecoration(color: Colors.white, border: Border.all(color: Pa.line), borderRadius: BorderRadius.circular(12),
                boxShadow: const [BoxShadow(color: Color(0x0A0F172A), blurRadius: 2, offset: Offset(0, 1))]),
            builder: (_, tab) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var i = 0; i < sections.length; i += 2) ...[
                if (i > 0) const SizedBox(height: 8),
                IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (var j = i; j < sections.length && j < i + 2; j++) ...[
                    if (j != i) const SizedBox(width: 8),
                    Expanded(child: tab(j, _SectionTile(item: sections[j], active: sections[j].value == section,
                        onTap: () => onSection?.call(sections[j].value)))),
                  ],
                ])),
              ],
            ]),
          ),
        ],
      ]);

  Widget _wide() => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white, border: Border.all(color: Pa.line), borderRadius: BorderRadius.circular(20),
          boxShadow: const [BoxShadow(color: Color(0x0A0F172A), blurRadius: 10, offset: Offset(0, 2))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.all(4), child: LayoutBuilder(builder: (context, box) => SlidingGroup(
                index: zones.indexWhere((z) => z.value == zone), count: zones.length,
                indicator: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(14)),
                builder: (_, tab) => Wrap(spacing: 4, runSpacing: 4, children: [
                  for (final (i, z) in zones.indexed)
                    // `flex: 1 1 calc(50% - 4px)`: two to a row, a last one alone takes the whole row.
                    SizedBox(width: i == zones.length - 1 && zones.length.isOdd ? box.maxWidth : (box.maxWidth - 4) / 2, child: tab(i, _Zone(item: z, active: z.value == zone, onTap: () => onZone(z.value)))),
                ]),
              ))),
          if (sections.isNotEmpty) Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: const BoxDecoration(color: Color(0xFFFBFCFE), border: Border(top: BorderSide(color: Pa.line))),
            child: SlidingGroup(
              index: sections.indexWhere((s) => s.value == section), count: sections.length,
              indicator: const BoxDecoration(border: Border(bottom: BorderSide(width: 2, color: Pa.b600))),
              builder: (_, tab) => Wrap(spacing: 14, children: [for (final (i, s) in sections.indexed) tab(i, _Section(item: s, active: s.value == section, onTap: () => onSection?.call(s.value)))]),
            ),
          ),
        ]),
      );
}

class _Zone extends StatelessWidget {
  const _Zone({required this.item, required this.active, required this.onTap});
  final RegNavItem item;
  final bool active;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final color = active ? Pa.b700 : Pa.muted;
    return Semantics(selected: active, child: PaPressable(
      onTap: onTap, scale: 0.98, semanticLabel: item.label,
      child: Container(
        constraints: const BoxConstraints(minHeight: 38),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          PaIcon(item.icon, size: 18, color: color),
          const SizedBox(width: 8),
          Flexible(child: Text(item.label, style: PaType.text(14.5, weight: FontWeight.w600, color: color))),
          if (item.count > 0) ...[const SizedBox(width: 8), RegBadge(item.count)],
        ]),
      ),
    ));
  }
}

/// A place in the phone's bar (`.reg-zone` under 640 px): 58 tall, the 20 px icon over a 12 px label, b50 when open; what
/// waits in it is an 18 px dot at the icon's top right, ringed in the tile's colour.
class _ZoneTab extends StatelessWidget {
  const _ZoneTab({required this.compact, required this.item, required this.active, required this.onTap});
  final RegNavItem item;
  final bool active, compact;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final color = active ? Pa.b700 : Pa.muted;
    final ground = active ? Pa.b50 : Colors.white;
    return Semantics(selected: active, button: true, child: PaPressable(
      onTap: onTap, scale: 0.97, semanticLabel: item.count > 0 ? '${item.label}, ${item.count}' : item.label,
      child: LayoutBuilder(builder: (context, box) => Container(
        height: 58,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(child: Padding(
            padding: EdgeInsets.fromLTRB(compact ? 0 : 2, 6, compact ? 0 : 2, 5),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              PaIcon(item.icon, size: 18, color: color),
              const SizedBox(height: 4),
              // The whole label, never an ellipsis: on the narrowest phones it shrinks a little to fit its segment.
              FittedBox(fit: BoxFit.scaleDown, child: Text(item.label, maxLines: 1, softWrap: false, textAlign: TextAlign.center,
                  style: PaType.text(compact ? 11 : 12, weight: FontWeight.w600, color: color, height: 1.15).copyWith(letterSpacing: compact ? -.11 : null))),
            ]),
          )),
          // `top: 3px; left: calc(50% + 5px)` for the 18 px dot; its 2 px ring (the outer box here) starts 2 px earlier.
          if (item.count > 0) Positioned(
            top: 1, left: box.maxWidth / 2 + 3,
            child: Container(
              constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
              padding: const EdgeInsets.symmetric(horizontal: 2),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: ground, borderRadius: BorderRadius.circular(999)),
              child: Container(
                constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                padding: const EdgeInsets.symmetric(horizontal: 5),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: Pa.b600, borderRadius: BorderRadius.circular(999)),
                child: AnimatedNumberText('${item.count}', style: PaType.text(11, weight: FontWeight.w700, color: Colors.white, height: 1.15)),
              ),
            ),
          ),
        ]),
      )),
    ));
  }
}

/// A section on a phone (`.reg-section` under 640 px): a tile of the two-column grid, at least 38 tall, its label
/// centred and allowed a second line; the open one is filled b600 with white text.
class _SectionTile extends StatelessWidget {
  const _SectionTile({required this.item, required this.active, required this.onTap});
  final RegNavItem item;
  final bool active;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final color = active ? Colors.white : Pa.muted;
    return Semantics(selected: active, button: true, child: PaPressable(
      onTap: onTap, scale: 0.98, semanticLabel: item.label,
      child: Container(
        constraints: const BoxConstraints(minHeight: 38),
        // Two painted 16 px Flutter lines occupy 32 px; the DOM's two 15.6 px lines occupy 31.2.
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5.6),
        // The fill and the outline come from the SlidingGroup around the tiles.
        decoration: BoxDecoration(border: Border.all(color: Colors.transparent), borderRadius: BorderRadius.circular(12)),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          PaIcon(item.icon, size: 16, color: color),
          const SizedBox(width: 6),
          Flexible(child: Text(item.label, textAlign: TextAlign.center,
              style: PaType.text(13, weight: FontWeight.w600, color: color, height: 1.2))),
        ]),
      ),
    ));
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.item, required this.active, required this.onTap});
  final RegNavItem item;
  final bool active;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final color = active ? Pa.b700 : Pa.muted;
    return Semantics(selected: active, child: PaPressable(
      onTap: onTap, scale: 0.98, semanticLabel: item.label,
      child: Container(
        constraints: const BoxConstraints(minHeight: 39),
        padding: const EdgeInsets.symmetric(horizontal: 2),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(width: 2, color: Colors.transparent))),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          PaIcon(item.icon, size: 16, color: color),
          const SizedBox(width: 7),
          Flexible(child: Text(item.label, style: PaType.text(14, weight: FontWeight.w600, color: color))),
        ]),
      ),
    ));
  }
}

/// `.reg-badge` / `.inbox-count`: a blue pill with how many wait.
class RegBadge extends StatelessWidget {
  const RegBadge(this.count, {super.key, this.size = 22});
  final int count;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        constraints: BoxConstraints(minWidth: size, minHeight: size),
        padding: const EdgeInsets.symmetric(horizontal: 7),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: Pa.b600, borderRadius: BorderRadius.circular(999)),
        child: AnimatedNumberText('$count', style: PaType.text(size >= 26 ? 13 : 12, weight: FontWeight.w700, color: Colors.white)),
      );
}

/// `.reg-row` under 760 px: the number and its date on the left; what it is, its period and its state beside them.
class RegRow extends StatelessWidget {
  const RegRow({super.key, required this.number, required this.numberSub, required this.title, this.sub = '', this.period = '', this.states = const [], this.onTap});
  final String number, numberSub, title, sub, period;
  final List<Widget> states;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final row = Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(children: [
        Expanded(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 64, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(number, style: PaType.text(16, weight: FontWeight.w800, color: Pa.ink)),
            Text(numberSub, style: PaType.text(12, weight: FontWeight.w500, color: Pa.soft)),
          ])),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: PaType.text(16, weight: FontWeight.w700, color: Pa.ink, height: 1.25)),
            if (sub.isNotEmpty) Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: PaType.text(12, weight: FontWeight.w500, color: Pa.soft)),
            if (period.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(period, style: PaType.text(14, color: Pa.muted))),
            if (states.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Wrap(spacing: 6, runSpacing: 6, children: states)),
          ])),
        ])),
        if (onTap != null) ...[const SizedBox(width: 14), const PaIcon('chevron', size: 18, color: Pa.soft)],
      ]),
    );
    return onTap == null ? row : Semantics(button: true, child: Material(color: Colors.transparent, child: PressScale(child: InkWell(onTap: onTap, hoverColor: Pa.b50, highlightColor: Pa.b50, child: row))));
  }
}
