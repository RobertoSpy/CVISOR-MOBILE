import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/widgets.dart';

/// The same section editor for every role; the caller owns its API payload and validation rules.
class ProfileField {
  const ProfileField(
    this.key,
    this.label, {
    this.lines = 1,
    this.maxLength = 255,
    this.required = false,
    this.options = const [],
    this.validator,
    this.enabled = true,
    this.keyboard,
    this.toggle = false,
    this.hideWhen,
    this.optionsFor,
    this.visibleWhen,
    this.enabledWhen,
    this.onPicked,
  });
  /// Options that depend on the other fields (the faculties of the chosen university); makes the field a select.
  final List<(String, String)> Function(Map<String, String> values)? optionsFor;
  /// Shown only while this holds (the "other" text under a select).
  final bool Function(Map<String, String> values)? visibleWhen;
  final bool Function(Map<String, String> values)? enabledWhen;
  /// After a pick in a select: values to set on other fields (clearing the faculty when the university changes).
  final Map<String, String> Function(String value)? onPicked;
  final String key, label;
  /// A checkbox ("Studii în curs"): its value is 'true' or ''.
  final bool toggle;
  /// The key of a toggle that hides this field while it is ticked (the end date of an ongoing entry); a hidden
  /// field is neither required nor saved.
  final String? hideWhen;
  final int lines, maxLength;
  final bool required;
  final List<(String, String)> options;
  final String? Function(String value)? validator;
  final bool enabled;
  final TextInputType? keyboard;
}

Future<void> editProfileSection(
  BuildContext context, {
  required String title,
  required Map<String, dynamic> values,
  required List<ProfileField> fields,
  required String saveLabel,
  required Future<void> Function(Map<String, String>) onSave,
  /// Shown under the fields and rebuilt as they change (the name's new CV link on the profile).
  Widget Function(Map<String, String> values)? footer,
  /// Saves 1.2 s after the last change while every visible field is valid; the sheet stays open and errors stay silent.
  Future<void> Function(Map<String, String>)? onAutosave,
}) async {
  await showPaSheet<void>(
    context,
    title: title,
    builder: (_) => _Editor(
      values: values,
      fields: fields,
      saveLabel: saveLabel,
      onSave: onSave,
      footer: footer,
      onAutosave: onAutosave,
    ),
  );
}

class _Editor extends StatefulWidget {
  const _Editor({
    required this.values,
    required this.fields,
    required this.saveLabel,
    required this.onSave,
    this.footer,
    this.onAutosave,
  });
  final Widget Function(Map<String, String> values)? footer;
  final Future<void> Function(Map<String, String>)? onAutosave;
  final Map<String, dynamic> values;
  final List<ProfileField> fields;
  final String saveLabel;
  final Future<void> Function(Map<String, String>) onSave;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  final _form = GlobalKey<FormState>();
  late final _controllers = {
    for (final field in widget.fields)
      field.key: TextEditingController(
        text: '${widget.values[field.key] ?? ''}',
      ),
  };
  bool _saving = false;
  String? _error;
  Timer? _autosave;
  late Map<String, String> _lastAutosaved = _values;

  Map<String, String> get _values => {for (final e in _controllers.entries) e.key: e.value.text.trim()};

  bool _visible(ProfileField field, Map<String, String> values) =>
      (field.hideWhen == null || values[field.hideWhen] != 'true') && (field.visibleWhen?.call(values) ?? true);

  @override
  void initState() {
    super.initState();
    if (widget.onAutosave != null) {
      for (final c in _controllers.values) {
        c.addListener(_scheduleAutosave);
      }
    }
  }

  void _scheduleAutosave() {
    _autosave?.cancel();
    _autosave = Timer(const Duration(milliseconds: 1200), () async {
      final values = _values;
      if (!mounted || _saving || _sameAs(values, _lastAutosaved)) return;
      final valid = widget.fields.where((f) => _visible(f, values) && !f.toggle).every((f) {
        final v = values[f.key] ?? '';
        return !(f.required && v.isEmpty) && f.validator?.call(v) == null;
      });
      if (!valid) return;
      _lastAutosaved = values;
      try { await widget.onAutosave!(values); } catch (_) {}
    });
  }

  static bool _sameAs(Map<String, String> a, Map<String, String> b) => a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

  @override
  void dispose() {
    _autosave?.cancel();
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    _autosave?.cancel();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave({
        for (final entry in _controllers.entries)
          entry.key: entry.value.text.trim(),
      });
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
    final values = _values;
    List<(String, String)> optionsOf(ProfileField f) => f.optionsFor?.call(values) ?? f.options;
    bool enabledOf(ProfileField f) => f.enabled && (f.enabledWhen?.call(values) ?? true);
    return Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final field in widget.fields)
          if (_visible(field, values)) Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: field.toggle
                ? Row(children: [
                    Expanded(child: Text(field.label, style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink))),
                    const SizedBox(width: 12),
                    PaSwitch(value: _controllers[field.key]!.text == 'true', onChanged: _saving || !field.enabled ? null : (v) => setState(() {
                      _controllers[field.key]!.text = v ? 'true' : '';
                      // Ongoing: the end date goes, as on the web.
                      if (v) { for (final f in widget.fields) { if (f.hideWhen == field.key) _controllers[f.key]!.clear(); } }
                    })),
                  ])
                : field.options.isNotEmpty || field.optionsFor != null
                ? DropdownButtonFormField<String>(
                    // Rebuilt when its options or its value change from another field.
                    key: field.optionsFor == null && field.onPicked == null ? null
                        : ValueKey('${field.key}|${optionsOf(field).map((o) => o.$1).join(',')}|${_controllers[field.key]!.text}'),
                    initialValue:
                        optionsOf(field).any(
                          (o) => o.$1 == _controllers[field.key]!.text,
                        )
                        ? _controllers[field.key]!.text
                        : null,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: field.label),
                    items: [
                      for (final option in optionsOf(field))
                        DropdownMenuItem(
                          value: option.$1,
                          child: Text(
                            option.$2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: _saving || !enabledOf(field)
                        ? null
                        : (value) => setState(() {
                              _controllers[field.key]!.text = value ?? '';
                              field.onPicked?.call(value ?? '').forEach((k, v) => _controllers[k]?.text = v);
                            }),
                    validator: (value) =>
                        field.required && (value?.isEmpty ?? true)
                        ? field.label
                        : field.validator?.call(value ?? ''),
                  )
                : TextFormField(
                    controller: _controllers[field.key],
                    maxLines: field.lines,
                    maxLength: field.maxLength,
                    enabled: !_saving && enabledOf(field),
                    keyboardType: field.keyboard,
                    decoration: InputDecoration(
                      labelText: field.label,
                      alignLabelWithHint: field.lines > 1,
                    ),
                    validator: (value) =>
                        field.required &&
                            (value == null || value.trim().isEmpty)
                        ? field.label
                        : field.validator?.call(value?.trim() ?? ''),
                  ),
          ),
        if (widget.footer != null)
          ListenableBuilder(
            listenable: Listenable.merge(_controllers.values.toList()),
            builder: (context, _) => widget.footer!({for (final e in _controllers.entries) e.key: e.value.text.trim()}),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        PaButton(widget.saveLabel, block: true, busy: _saving, onTap: _save),
      ],
    ),
  );
  }
}
