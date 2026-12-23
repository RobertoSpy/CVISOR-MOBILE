import 'dart:async';

import 'package:flutter/material.dart';

import '../api/api.dart';
import '../theme/tokens.dart';
import '../theme/type.dart';
import 'motion.dart';
import 'pa_icon.dart';

// An address is chosen from OpenStreetMap's suggestions: the server accepts a new one only with the token that
// came with it. The forms keep just the text, so the tokens are remembered here and read when the form is sent.

final _tokens = <String, String>{};

/// The token of an address chosen in this run, or null (an address that was already saved needs none).
String? addressToken(String? value) => _tokens[(value ?? '').trim()];

/// A field that opens the address search. It writes the chosen address into [controller].
class PaAddressField extends StatelessWidget {
  const PaAddressField({
    super.key,
    required this.controller,
    required this.decoration,
    this.style,
    this.title = 'Adresa',
    this.city,
    this.allowOnline = false,
    this.enabled = true,
    this.validator,
    this.onPicked,
  });
  final TextEditingController controller;
  final InputDecoration decoration;
  final TextStyle? style;
  final String title;
  /// Narrows the search when the form already knows the city.
  final String Function()? city;
  /// Whether "Online" and https:// meeting links are accepted as-is (events/meetings, not physical addresses).
  final bool allowOnline;
  final bool enabled;
  final String? Function(String? value)? validator;
  final ValueChanged<String>? onPicked;

  Future<void> _open(BuildContext context) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => _Search(title: title, initial: controller.text, city: city?.call() ?? '', allowOnline: allowOnline),
    );
    if (picked == null) return;
    controller.text = picked;
    onPicked?.call(picked);
  }

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        readOnly: true,
        enabled: enabled,
        minLines: 1,
        maxLines: 2,
        style: style,
        validator: validator,
        onTap: enabled ? () => _open(context) : null,
        decoration: decoration.copyWith(suffixIcon: const Padding(padding: EdgeInsets.only(right: 12), child: PaIcon('down', size: 16, color: Pa.b700)), suffixIconConstraints: const BoxConstraints()),
      );
}

class _Search extends StatefulWidget {
  const _Search({required this.title, required this.initial, required this.city, required this.allowOnline});
  final String title, initial, city;
  final bool allowOnline;
  @override
  State<_Search> createState() => _SearchState();
}

class _SearchState extends State<_Search> {
  late final _query = TextEditingController(text: widget.initial);
  List<(String, String)>? _items;
  String? _error;
  Timer? _debounce;
  int _asked = 0;

  @override
  void initState() {
    super.initState();
    if (widget.initial.trim().length >= 3) _search(widget.initial);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _typed(String value) {
    _debounce?.cancel();
    _asked++;
    setState(() {
      _items = null;
      _error = null;
    });
    if (value.trim().length < 3) return;
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(value));
  }

  Future<void> _search(String value) async {
    final turn = ++_asked;
    final q = value.trim();
    try {
      final data = await api.get<dynamic>('/api/locations/search', {'q': q.length > 120 ? q.substring(0, 120) : q, 'city': widget.city, 'limit': '6'});
      if (!mounted || turn != _asked) return;
      final rows = data is Map ? data['items'] : null;
      setState(() => _items = [for (final r in rows is List ? rows : const []) if (r is Map && r['label'] is String && r['token'] is String) (r['label'] as String, r['token'] as String)]);
    } catch (e) {
      if (mounted && turn == _asked) setState(() => _error = '$e');
    }
  }

  void _pick(String label, String? token) {
    if (token != null) _tokens[label] = token;
    Navigator.of(context).pop(label);
  }

  Widget _row(String label, VoidCallback onTap) => PressScale(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14), child: Text(label, style: PaType.text(15, weight: FontWeight.w500, color: Pa.ink))),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final typed = _query.text.trim();
    // "Online" and a meeting link are not places on the map: they go in as written when allowed.
    final asWritten = widget.allowOnline && (typed.toLowerCase() == 'online' || typed.startsWith('https://'));
    final full = mq.size.height * .7;
    final room = mq.size.height - mq.viewInsets.bottom - mq.padding.top - 24;
    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: SizedBox(
        height: full < room ? full : room,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(height: 10),
          Center(child: Container(width: 44, height: 4, decoration: BoxDecoration(color: Pa.b100, borderRadius: BorderRadius.circular(99)))),
          Padding(padding: const EdgeInsets.fromLTRB(20, 14, 20, 10), child: Text(widget.title.replaceAll(RegExp(r'\s*\*$'), ''), style: PaType.h3)),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: TextField(
              controller: _query,
              autofocus: true,
              maxLength: 120,
              onChanged: _typed,
              style: PaType.text(15, weight: FontWeight.w500, color: Pa.ink),
              decoration: InputDecoration(
                hintText: 'Strada, număr, oraș',
                hintStyle: PaType.text(15, weight: FontWeight.w500, color: Pa.soft),
                counterText: '',
                isDense: true,
                filled: true,
                fillColor: Pa.b50,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none),
              ),
            ),
          ),
          Expanded(
            child: ListView(padding: EdgeInsets.fromLTRB(12, 4, 12, 12 + mq.padding.bottom), children: [
              if (asWritten) _row('Folosește „$typed”', () => _pick(typed, null)),
              for (final (label, token) in _items ?? const <(String, String)>[]) _row(label, () => _pick(label, token)),
              if (!asWritten && (_items?.isEmpty ?? true))
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    _error ?? (typed.length < 3 ? 'Scrie strada și numărul ca să vezi sugestiile.' : _items == null ? 'Căutăm…' : 'Nicio adresă găsită. Încearcă strada și numărul.'),
                    style: PaType.hint,
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}
