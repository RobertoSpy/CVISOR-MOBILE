import 'package:flutter/material.dart';

/// Shows the complete paper at screen width. Zoom and pan act on the whole
/// document, including the space between pages.
Future<void> showPaperPreview(BuildContext context, {required String title, required Widget paper, List<Widget>? actions}) {
  FocusManager.instance.primaryFocus?.unfocus();
  return Navigator.of(context).push<void>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => Scaffold(
    backgroundColor: const Color(0xFFE9EEF8),
    appBar: AppBar(backgroundColor: Colors.white, surfaceTintColor: Colors.white, leading: const CloseButton(),
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis), actions: actions),
    body: SafeArea(child: LayoutBuilder(builder: (context, viewport) => InteractiveViewer(
      constrained: false,
      alignment: Alignment.topLeft,
      minScale: 1,
      maxScale: 5,
      child: ConstrainedBox(constraints: BoxConstraints(minHeight: viewport.maxHeight),
          child: SizedBox(width: viewport.maxWidth, child: Align(alignment: Alignment.topCenter, child: paper))),
    ))),
  )));
}
