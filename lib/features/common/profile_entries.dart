import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../core/ui/overlays.dart';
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
  });
  final List<Map<String, dynamic>> entries;
  final List<ProfileField> fields;
  final String title, addLabel, saveLabel, removeLabel, emptyLabel;
  final int maxEntries;
  final String Function(Map<String, dynamic>) summary;
  final Future<void> Function(List<Map<String, dynamic>>) onSave;
  @override
  State<_Entries> createState() => _EntriesState();
}

class _EntriesState extends State<_Entries> {
  late final _entries = [
    for (final entry in widget.entries) Map<String, dynamic>.from(entry),
  ];
  bool _saving = false;
  String? _error;
  Future<void> _edit(int? index) async {
    final entry = index == null
        ? <String, dynamic>{'id': const Uuid().v4()}
        : _entries[index];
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
          if (index == null) {
            _entries.add(next);
          } else {
            _entries[index] = next;
          }
        });
      },
    );
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(_entries);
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
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_entries.isEmpty)
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(widget.emptyLabel),
        ),
      for (final (i, entry) in _entries.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: PaCard(
            pad: true,
            child: Row(
              children: [
                Expanded(child: Text(widget.summary(entry))),
                IconButton(
                  tooltip: widget.title,
                  onPressed: _saving ? null : () => _edit(i),
                  icon: const Icon(Icons.edit_outlined),
                ),
                IconButton(
                  tooltip: widget.removeLabel,
                  onPressed: _saving
                      ? null
                      : () => setState(() => _entries.removeAt(i)),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
          ),
        ),
      if (_entries.length < widget.maxEntries)
        PaButton(
          widget.addLabel,
          icon: 'plus',
          kind: PaBtnKind.soft,
          onTap: _saving ? null : () => _edit(null),
        ),
      const SizedBox(height: 16),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(_error!, style: const TextStyle(color: Colors.red)),
        ),
      PaButton(widget.saveLabel, block: true, busy: _saving, onTap: _save),
    ],
  );
}
