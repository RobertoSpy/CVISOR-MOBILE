import 'dart:ui';

/// A zone of a template: PDF points, origin at the top left of the visible page (as the API stores it).
class OverlayField {
  OverlayField({required this.id, required this.key, required this.page, required this.rect, this.font = 'sans', this.bold = false, this.size = 11, this.align = 'left', this.overflow = 'shrink', this.text, this.line, this.indent});
  factory OverlayField.fromJson(Map<String, dynamic> j) {
    double n(String k) => (j[k] as num?)?.toDouble() ?? 0;
    return OverlayField(id: '${j['id']}', key: '${j['key']}', page: (j['page'] as num?)?.toInt() ?? 0, rect: Rect.fromLTWH(n('x'), n('y'), n('width'), n('height')),
        font: '${j['font'] ?? 'sans'}', bold: j['bold'] == true, size: (j['size'] as num?)?.toDouble() ?? 11, align: '${j['align'] ?? 'left'}', overflow: '${j['overflow'] ?? 'shrink'}',
        text: j['text'] as String?, line: (j['line'] as num?)?.toDouble(), indent: (j['indent'] as num?)?.toDouble());
  }
  final String id;
  String key;
  final int page;
  Rect rect;
  String font, align, overflow;
  bool bold;
  double size;

  /// Of a 'composed' field: its text with values in it, the distance of its lines and the indent of the first.
  String? text;
  double? line, indent;

  Map<String, dynamic> toJson() => {
        'id': id, 'key': key, 'page': page, 'x': round2(rect.left), 'y': round2(rect.top), 'width': round2(rect.width), 'height': round2(rect.height),
        'font': font, 'bold': bold, 'size': size, 'align': align, 'overflow': overflow,
        if (key == 'composed') ...{'text': text ?? '', 'line': ?line, 'indent': ?indent},
      };
  OverlayField copyWith({required String id}) => OverlayField(id: id, key: key, page: page, rect: rect.translate(8, 8), font: font, bold: bold, size: size, align: align, overflow: overflow, text: text, line: line, indent: indent);
}

double round2(double v) => (v * 100).roundToDouble() / 100;

/// The page as drawn: [view] is its box on screen before the pinch zoom, which the gesture layer undoes by
/// itself, so zooming never reaches these numbers.
class PageScale {
  const PageScale({required this.page, required this.view});

  /// Points.
  final Size page;

  /// Logical pixels.
  final Size view;
  double get factor => view.width / page.width;
  Offset toPoints(Offset screen) => screen / factor;
  Rect toScreen(Rect points) => Rect.fromLTWH(points.left * factor, points.top * factor, points.width * factor, points.height * factor);
  Rect toPointsRect(Rect screen) => Rect.fromLTWH(screen.left / factor, screen.top / factor, screen.width / factor, screen.height / factor);
}

// The API accepts zones from 4 pt. Keep the draw gesture threshold separate from that limit.
const minZone = Size(4, 4);
const minDrawZone = Size(12, 8);

/// A zone moved by [delta] points, kept on the page.
Rect moveZone(Rect r, Offset delta, Size page) => Rect.fromLTWH(
      (r.left + delta.dx).clamp(0.0, (page.width - r.width).clamp(0.0, double.infinity)),
      (r.top + delta.dy).clamp(0.0, (page.height - r.height).clamp(0.0, double.infinity)), r.width, r.height);

/// A zone whose bottom right corner moved by [delta] points.
Rect resizeZone(Rect r, Offset delta, Size page) => Rect.fromLTWH(r.left, r.top,
    (r.width + delta.dx).clamp(minZone.width, (page.width - r.left).clamp(minZone.width, double.infinity)),
    (r.height + delta.dy).clamp(minZone.height, (page.height - r.top).clamp(minZone.height, double.infinity)));

/// The zone drawn between two points, in any direction; null when it is only a tap.
Rect? drawnZone(Offset a, Offset b, Size page) {
  final r = Rect.fromPoints(a, b).intersect(Offset.zero & page);
  return r.width < minDrawZone.width || r.height < minDrawZone.height ? null : r;
}
