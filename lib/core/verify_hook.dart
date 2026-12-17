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
        final plain = span.toPlainText();
        final text = plain.replaceAll(RegExp(r'\s+'), ' ').trim();
        // An icon font's glyph (Private Use Area) is an icon, as the site's SVG icons are, not text.
        final iconGlyph = text.isNotEmpty && text.runes.every((r) => (r >= 0xE000 && r <= 0xF8FF) || r >= 0xF0000);
        if (text.isNotEmpty && !iconGlyph) {
          var bounds = Offset.zero & ro.size;
          if (ro is RenderParagraph) {
            final boxes = ro.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: plain.length));
            if (boxes.isNotEmpty) {
              final ink = boxes.map((box) => box.toRect()).reduce((a, b) => a.expandToInclude(b));
              bounds = Rect.fromLTRB(ink.left, 0, ink.right, ro.size.height);
            }
          }
          final rect = MatrixUtils.transformRect(ro.getTransformTo(null), bounds);
          out.add({
            't': text,
            'x': rect.left,
            'y': rect.top,
            'w': rect.width,
            'h': rect.height,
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
