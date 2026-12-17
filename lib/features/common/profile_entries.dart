import 'dart:async';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/widgets.dart';
import 'profile_editor.dart';

/// Education, experience, languages, contacts and FAQ use the same add/edit/remove transaction.
/// A row is validated before joining the draft; only Save sends the whole section to the API.
Future<void> editProfileEntries(
  BuildContext context, {
  required String title,
  required List<Map<String, dynamic>> entries,
  required List<ProfileField> fields,
  required String addLabel,
  required String saveLabel,
  required String removeLabel,
  required String emptyLabel,
  required String Function(Map<String, dynamic>) summary,
  required Future<void> Function(List<Map<String, dynamic>>) onSave,
  int maxEntries = 10,
  /// The values a new entry starts with (the verified university, the first language as native).
  Map<String, dynamic> Function(List<Map<String, dynamic>> entries)? newEntry,
  /// Saves the draft 1.2 s after an entry is added, changed or removed; the sheet stays open, errors stay silent.
  Future<void> Function(List<Map<String, dynamic>>)? onAutosave,
}) async => showPaSheet<void>(
  context,
  title: title,
  builder: (_) => _Entries(
    entries: entries,
    fields: fields,
    title: title,
    addLabel: addLabel,
    saveLabel: saveLabel,
    removeLabel: removeLabel,
    emptyLabel: emptyLabel,
    summary: summary,
    onSave: onSave,
    maxEntries: maxEntries,
    newEntry: newEntry,
    onAutosave: onAutosave,
  ),
);

class _Entries extends StatefulWidget {
  const _Entries({
    required this.entries,
    required this.fields,
    required this.title,
    required this.addLabel,
    required this.saveLabel,
    required this.removeLabel,
    required this.emptyLabel,
    required this.summary,
    required this.onSave,
    required this.maxEntries,
    this.newEntry,
    this.onAutosave,
  });
  final Map<String, dynamic> Function(List<Map<String, dynamic>> entries)? newEntry;
  final Future<void> Function(List<Map<String, dynamic>>)? onAutosave;
  final List<Map<String, dynamic>> entries;
  final List<ProfileField> fields;
  final String title, addLabel, saveLabel, removeLabel, emptyLabel;
  final int maxEntries;
  final String Function(Map<String, dynamic>) summary;
  final Future<void> Function(List<Map<String, dynamic>>) onSave;
  @override
  State<_Entries> createState() => _EntriesState();
}

class _EntryItem {
  _EntryItem(this.key, this.data);
  final Object key;
  Map<String, dynamic> data;
}

class _EntriesState extends State<_Entries> {
  int _nextKey = 0;
  late final List<_EntryItem> _entries = [
    for (final entry in widget.entries) _EntryItem(_nextKey++, Map<String, dynamic>.from(entry)),
  ];
  late final _undo = UndoableDelete<Object>()..addListener(() { if (mounted) setState(() {}); });
  bool _saving = false;
  String? _error;
  Timer? _autosave;

  List<_EntryItem> get _visible => _undo.visible(_entries, (e) => e.key);
  List<Map<String, dynamic>> get _visibleData => [for (final e in _visible) Map<String, dynamic>.from(e.data)];

  @override
  void dispose() {
    _autosave?.cancel();
    _undo.dispose();
    super.dispose();
  }

  void _changed() {
    if (widget.onAutosave == null) return;
    _autosave?.cancel();
    _autosave = Timer(const Duration(milliseconds: 1200), () async {
      if (!mounted || _saving) return;
      try { await widget.onAutosave!(_visibleData); } catch (_) {}
    });
  }

  Future<void> _edit(_EntryItem? item) async {
    final entry = item == null
        ? <String, dynamic>{...?widget.newEntry?.call(_visibleData), 'id': const Uuid().v4()}
        : item.data;
    await editProfileSection(
      context,
      title: widget.title,
      values: entry,
      fields: widget.fields,
      saveLabel: widget.saveLabel,
      onSave: (changes) async {
        if (!mounted) return;
        setState(() {
          final next = {...entry, ...changes};
          if (item == null) {
            _entries.add(_EntryItem(_nextKey++, next));
          } else {
            item.data = next;
          }
        });
        _changed();
      },
    );
  }

  void _remove(_EntryItem item) {
    final en = widget.saveLabel.toLowerCase() == 'save';
    _undo.remove(
      context,
      item.key,
      message: en ? 'Item removed' : 'Înregistrare eliminată',
      undoLabel: en ? 'Undo' : 'Anulează',
      commit: () async {
        _entries.removeWhere((e) => e.key == item.key);
        if (_saving) return;
        if (mounted) {
          setState(() {});
          _changed();
        } else if (widget.onAutosave != null) {
          try { await widget.onAutosave!(_visibleData); } catch (_) {}
        }
      },
    );
  }

  Future<void> _save() async {
    if (_saving) return;
    _autosave?.cancel();
    final toSave = _visibleData;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(toSave);
      _undo.flush();
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '$error';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExpandableSection(
          open: visible.isEmpty,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(widget.emptyLabel, textAlign: TextAlign.center, style: PaType.sub),
          ),
        ),
        AnimatedReorderList<_EntryItem>(
          items: visible,
          keyOf: (item) => item.key,
          itemBuilder: (context, item) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: PaCard(
              pad: true,
              child: Row(
                children: [
                  Expanded(child: Text(widget.summary(item.data), style: PaType.title)),
                  PaIconButton('edit', small: true, flat: true, label: widget.title, color: _saving ? Pa.soft : Pa.b700,
                      onTap: _saving ? null : () => _edit(item)),
                  const SizedBox(width: 6),
                  PaIconButton('trash', small: true, flat: true, label: widget.removeLabel, color: _saving ? Pa.soft : Pa.danger,
                      onTap: _saving ? null : () => _remove(item)),
                ],
              ),
            ),
          ),
        ),
        ExpandableSection(
          open: visible.length < widget.maxEntries,
          child: PaButton(
            widget.addLabel,
            icon: 'plus',
            kind: PaBtnKind.soft,
            onTap: _saving ? null : () => _edit(null),
          ),
        ),
        const SizedBox(height: 16),
        ExpandableSection(
          open: _error != null,
          alignment: Alignment.topLeft,
          child: _error == null ? const SizedBox.shrink() : Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(_error!, style: PaType.text(13, color: Pa.danger)),
          ),
        ),
        PaButton(widget.saveLabel, block: true, busy: _saving, onTap: _save),
      ],
    );
  }
}
