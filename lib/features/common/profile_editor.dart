import 'package:flutter/material.dart';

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
  });
  final String key, label;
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
}) async {
  await showPaSheet<void>(
    context,
    title: title,
    builder: (_) => _Editor(
      values: values,
      fields: fields,
      saveLabel: saveLabel,
      onSave: onSave,
    ),
  );
}

class _Editor extends StatefulWidget {
  const _Editor({
    required this.values,
    required this.fields,
    required this.saveLabel,
    required this.onSave,
  });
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

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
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
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final field in widget.fields)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: field.options.isNotEmpty
                ? DropdownButtonFormField<String>(
                    initialValue:
                        field.options.any(
                          (o) => o.$1 == _controllers[field.key]!.text,
                        )
                        ? _controllers[field.key]!.text
                        : null,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: field.label),
                    items: [
                      for (final option in field.options)
                        DropdownMenuItem(
                          value: option.$1,
                          child: Text(
                            option.$2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: _saving || !field.enabled
                        ? null
                        : (value) =>
                              _controllers[field.key]!.text = value ?? '',
                    validator: (value) =>
                        field.required && (value?.isEmpty ?? true)
                        ? field.label
                        : field.validator?.call(value ?? ''),
                  )
                : TextFormField(
                    controller: _controllers[field.key],
                    maxLines: field.lines,
                    maxLength: field.maxLength,
                    enabled: !_saving && field.enabled,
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
