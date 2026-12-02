import 'package:flutter/material.dart';

import '../../core/api/api.dart' show str;
import 'reg_kit.dart';

class TemplatePreview extends StatelessWidget {
  const TemplatePreview({super.key, required this.access, required this.standard, this.published});
  final RegAccess access;
  final Map<String, dynamic> standard;
  final Map<String, dynamic>? published;

  @override
  Widget build(BuildContext context) {
    final own = published;
    return RegCard(
      title: str(standard['name']),
      lines: [
        if (own != null) "Se emite pe versiunea voastră: ${own['name']} · versiunea ${own['version']}",
      ],
      actions: [
        RegAction('Vezi PDF-ul', () async {
          final bytes = own == null
              ? await regApi.bytes(regPath(access.orgId, 'templates/standard/${standard['code']}/preview'))
              : await regApi.postBytes(regPath(access.orgId, 'templates/${own['id']}/preview'));
          if (context.mounted) await openBytes(context, bytes, str(standard['name']));
        }, icon: 'eye'),
      ],
    );
  }
}
