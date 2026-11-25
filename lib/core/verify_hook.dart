import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

@JS('cvisorTexts')
external set _cvisorTexts(JSFunction f);

/// Layout checks (tool/verify): `window.cvisorTexts()` returns every painted paragraph with its text
/// and its rectangle on screen, so a script can compare it with the same text in the web app's DOM.
void installVerifyHook() {
  _cvisorTexts = (() {
    final out = <Map<String, Object>>[];
    void visit(Element e) {
      final ro = e is RenderObjectElement
          ? e.renderObject
          : null; // a widget element reports its child's render object too
      // Retained Navigator pages are attached and laid out, but are not painted or interactive.
      if ((ro is RenderOffstage && ro.offstage) ||
          (ro is RenderOpacity && ro.opacity == 0) ||
          (ro is RenderAnimatedOpacity && ro.opacity.value == 0)) {
        return;
      }
      final span = switch (ro) {
        RenderParagraph() => ro.text,
        RenderEditable() => ro.text,
        _ => null,
      };
      if (span != null && ro is RenderBox && ro.attached && ro.hasSize) {
        final o = ro.localToGlobal(Offset.zero);
        final text = span.toPlainText().replaceAll(RegExp(r'\s+'), ' ').trim();
        if (text.isNotEmpty) {
          out.add({
            't': text,
            'x': o.dx,
            'y': o.dy,
            'w': ro.size.width,
            'h': ro.size.height,
          });
        }
      }
      // Inspector traversal also excludes opaque-overlay and IndexedStack children kept offstage.
      e.debugVisitOnstageChildren(visit);
    }

    WidgetsBinding.instance.rootElement?.debugVisitOnstageChildren(visit);
    return jsonEncode(out).toJS;
  }).toJS;
}
