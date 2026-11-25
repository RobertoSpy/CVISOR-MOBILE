import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../core/api/api.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/custom_select.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/widgets.dart';
import 'overlay_geometry.dart';
import 'reg_kit.dart';

/// Draws one page of the base PDF (tests replace it: no PDF engine there).
typedef PageRaster = Future<Uint8List> Function(Uint8List pdf, int page);
Future<Uint8List> rasterPage(Uint8List pdf, int page) async => (await Printing.raster(pdf, pages: [page], dpi: 150).first).toPng();
PageRaster pageRaster = rasterPage;

/// The PDF form overlay: the zones of a template over its base PDF. A finger draws (in draw mode), moves and
/// resizes zones; two fingers zoom the preview only.
class OverlayEditor extends StatefulWidget {
  const OverlayEditor({super.key, required this.access, required this.templateId});
  final RegAccess access;
  final int templateId;
  @override
  State<OverlayEditor> createState() => _OverlayEditorState();
}

class _OverlayEditorState extends State<OverlayEditor> {
  final _view = TransformationController();
  Map<String, dynamic>? _template;
  List<Map<String, dynamic>> _catalog = [];
  List<OverlayField> _fields = [];
  Uint8List? _pdf;
  final _images = <int, Uint8List>{};
  Object? _error;
  String? _rasterError;
  int _page = 0;
  bool _draw = false, _dirty = false;
  int _revision = 0;
  String? _selected;
  Offset? _from, _to;

  String get _path => regPath(widget.access.orgId, 'templates/${widget.templateId}');
  bool get _editable => _template?['status'] == 'draft';
  List<Map<String, dynamic>> get _pages => asList(_template?['pages']);
  Size get _size {
    final p = _pages[_page];
    return Size(toDouble(p['width'], 595), toDouble(p['height'], 842));
  }

  @override
  void initState() { super.initState(); _load(); }
  @override
  void dispose() { _view.dispose(); super.dispose(); }

  Future<void> _load() async {
    try {
      final all = asMap(await regApi.get(regPath(widget.access.orgId, 'templates')));
      final t = asList(all['templates']).firstWhere((e) => toInt(e['id']) == widget.templateId);
      final catalog = asList(asMap(await regApi.get(regPath(widget.access.orgId, 'field-catalog'), {'kind': t['kind']}))['fields']);
      final pdf = await regApi.bytes('$_path/base');
      if (!mounted) return;
      setState(() { _template = t; _catalog = catalog; _pdf = pdf; _error = null; _fields = asList(t['fields']).map(OverlayField.fromJson).toList(); });
      await _show(0);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _show(int page) async {
    setState(() { _page = page; _selected = null; _from = _to = null; _view.value = Matrix4.identity(); _rasterError = null; });
    if (_images.containsKey(page)) return;
    try {
      final png = await pageRaster(_pdf!, page);
      if (mounted) setState(() => _images[page] = png);
    } catch (_) {
      if (mounted && page == _page) setState(() => _rasterError = 'PDF-ul nu a putut fi afișat.');
    }
  }

  void _change(VoidCallback work) => setState(() { work(); _dirty = true; _revision++; });
  OverlayField? get _field => _fields.where((f) => f.id == _selected).firstOrNull;
  String _label(String key) => str(_catalog.where((c) => c['key'] == key).firstOrNull?['label'], key);

  Future<void> _save({bool quiet = false}) async {
    if (!_dirty) return;
    final revision = _revision;
    final saved = _fields.map((f) => f.toJson()).toList();
    await regApi.patch<dynamic>(_path, {'fields': saved});
    if (mounted && revision == _revision) setState(() => _dirty = false);
    if (!quiet) toast('Salvat.', success: true);
  }

  Future<void> _preview() async {
    if (_editable) await _save(quiet: true);
    final data = await regApi.postBytes('$_path/preview');
    if (mounted) await openBytes(context, data, 'previzualizare');
  }

  Future<void> _publish() async {
    await _save(quiet: true);
    if (!mounted) return;
    final done = await regForm(context, title: 'Publică modelul', submit: 'Publică', note: 'O versiune publicată nu se mai modifică. Creează o versiune nouă.', fields: const [
      RegField('is_default', 'Folosește implicit', type: RegType.toggle, initial: true),
    ], onSubmit: (v) async => regApi.post<dynamic>('$_path/publish', {'is_default': v['is_default']}));
    if (done && mounted) { toast('Modelul a fost publicat.', success: true); Navigator.of(context).pop(); }
  }

  Future<void> _leave() async {
    if (_dirty && !await confirmSheet(context, title: 'Modificări nesalvate', message: 'Ieși fără să salvezi?', confirm: 'Ieși', danger: true)) return;
    if (mounted) Navigator.of(context).pop();
  }

  void _drawn() {
    final from = _from, to = _to;
    _from = _to = null;
    final zone = from == null || to == null ? null : drawnZone(from, to, _size);
    if (zone == null || _catalog.isEmpty) { setState(() {}); return; }
    final f = OverlayField(id: newClientKey(), key: str(_catalog.first['key']), page: _page, rect: zone);
    _change(() { _fields.add(f); _selected = f.id; _draw = false; });
    _edit();
  }

  Future<void> _edit() async {
    final f = _field;
    if (f == null || !_editable) return;
    await regForm(context, title: 'Câmp', submit: 'Gata', fields: [
      RegField('key', 'Câmp', type: RegType.select, required: true, initial: f.key,
          options: [for (final c in _catalog) (str(c['key']), '${c['label']}${truthy(c['sensitive']) ? ' · date sensibile' : ''}')]),
      RegField('text', 'Textul', type: RegType.multiline, initial: f.text ?? 'Scrie textul aici', visible: (v) => v['key'] == 'composed',
          hint: 'Scrie {volunteer_name} pentru o valoare, {volunteer_name|b} pentru aldin, **cuvinte** pentru text aldin și [ ... ] pentru o parte care dispare când valoarea ei lipsește.'),
      RegField('font', 'Font', type: RegType.select, required: true, initial: f.font, options: const [('sans', 'Fără serife'), ('serif', 'Cu serife')]),
      RegField('bold', 'Aldin', type: RegType.toggle, initial: f.bold),
      RegField('size', 'Mărime', type: RegType.decimal, required: true, initial: f.size),
      RegField('align', 'Aliniere', type: RegType.select, required: true, initial: f.align, options: const [('left', 'Stânga'), ('center', 'Centru'), ('right', 'Dreapta')]),
      RegField('overflow', 'La depășire', type: RegType.select, required: true, initial: f.overflow, options: const [('shrink', 'Micșorează textul'), ('wrap', 'Pe mai multe rânduri'), ('error', 'Semnalează eroare')]),
      RegField('x', 'X (pt)', type: RegType.decimal, required: true, initial: round2(f.rect.left)),
      RegField('y', 'Y (pt)', type: RegType.decimal, required: true, initial: round2(f.rect.top)),
      RegField('width', 'Lățime (pt)', type: RegType.decimal, required: true, initial: round2(f.rect.width)),
      RegField('height', 'Înălțime (pt)', type: RegType.decimal, required: true, initial: round2(f.rect.height)),
    ], onSubmit: (v) async {
      final r = Rect.fromLTWH(v['x'], v['y'], v['width'], v['height']);
      if (r.width < minZone.width || r.height < minZone.height) throw 'Lățimea și înălțimea trebuie să fie de cel puțin 4 pt.';
      if (r.left < 0 || r.top < 0 || r.right > _size.width + .01 || r.bottom > _size.height + .01) throw 'Zona trebuie să fie pe pagină.';
      if (v['size'] < 5 || v['size'] > 48) throw 'Mărimea textului: între 5 și 48.';
      if (v['key'] == 'composed' && '${v['text'] ?? ''}'.trim().isEmpty) throw 'Scrie textul câmpului.';
      _change(() { f.text = v['key'] == 'composed' ? '${v['text']}'.trim() : null; f.key = v['key']; f.font = v['font']; f.bold = v['bold']; f.size = v['size']; f.align = v['align']; f.overflow = v['overflow']; f.rect = r; });
    });
  }

  void _selectAt(Offset point, PageScale scale) {
    if (_draw) return;
    OverlayField? nearest;
    var distance = double.infinity;
    for (final field in _fields.where((field) => field.page == _page)) {
      final rect = scale.toScreen(field.rect);
      if (!_hitArea(rect).contains(point)) continue;
      final closest = Offset(point.dx.clamp(rect.left, rect.right), point.dy.clamp(rect.top, rect.bottom));
      final candidate = (point - closest).distanceSquared;
      if (candidate <= distance) {
        distance = candidate;
        nearest = field;
      }
    }
    _selectField(nearest);
  }

  void _selectField(OverlayField? field) {
    if (field != null && field.id == _selected) {
      _edit();
    } else {
      setState(() => _selected = field?.id);
    }
  }

  static const _targetSize = 44.0;
  Rect _hitArea(Rect rect) => Rect.fromCenter(
    center: rect.center,
    width: rect.width < _targetSize ? _targetSize : rect.width,
    height: rect.height < _targetSize ? _targetSize : rect.height,
  );

  Widget _canvas() => LayoutBuilder(builder: (context, box) {
        final width = box.maxWidth;
        final scale = PageScale(page: _size, view: Size(width, width * _size.height / _size.width));
        final draft = _from != null && _to != null ? scale.toScreen(Rect.fromPoints(_from!, _to!)) : null;
        final image = _images[_page];
        return InteractiveViewer(
          transformationController: _view, minScale: 1, maxScale: 5, panEnabled: !_draw, boundaryMargin: const EdgeInsets.all(40), constrained: false,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) => _selectAt(details.localPosition, scale),
            onPanStart: _draw && _editable ? (d) => setState(() => _from = _to = scale.toPoints(d.localPosition)) : null,
            onPanUpdate: _draw && _editable ? (d) => setState(() => _to = scale.toPoints(d.localPosition)) : null,
            onPanEnd: _draw && _editable ? (_) => _drawn() : null,
            child: SizedBox(key: const ValueKey('overlay-page'), width: scale.view.width, height: scale.view.height, child: Stack(clipBehavior: Clip.hardEdge, children: [
              Positioned.fill(child: ColoredBox(color: Colors.white, child: image == null ? (_rasterError != null ? Center(child: Text(_rasterError!)) : const PaSpinner()) : Image.memory(image, fit: BoxFit.fill, gaplessPlayback: true))),
              for (final f in _fields.where((f) => f.page == _page && f.id != _selected)) _zone(f, scale),
              if (_field case final selected? when !_draw) _zone(selected, scale),
              if (draft != null) Positioned.fromRect(rect: draft, child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(color: Pa.b600.withValues(alpha: .15), border: Border.all(color: Pa.b600))))),
            ])),
          ),
        );
      });

  Widget _zone(OverlayField f, PageScale scale) {
    final selected = f.id == _selected, movable = _editable && selected;
    final r = scale.toScreen(f.rect);
    final hitArea = _hitArea(r);
    final handle = Rect.fromLTWH(r.right - 8, r.bottom - 8, _targetSize, _targetSize);
    final bounds = movable ? hitArea.expandToInclude(handle) : hitArea;
    return Positioned.fromRect(
      key: ValueKey('zone-${f.id}'),
      rect: bounds,
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned.fromRect(rect: hitArea.shift(-bounds.topLeft), child: IgnorePointer(ignoring: _draw, child: Semantics(
          button: true, selected: selected, label: 'Zona ${_label(f.key)}', onTap: _draw ? null : () => _selectField(f),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onPanUpdate: movable ? (d) => _change(() => f.rect = moveZone(f.rect, scale.toPoints(d.delta), _size)) : null,
          ),
        ))),
        Positioned.fromRect(rect: r.shift(-bounds.topLeft), child: IgnorePointer(child: Container(
              alignment: switch (f.align) { 'center' => Alignment.center, 'right' => Alignment.centerRight, _ => Alignment.centerLeft },
              decoration: BoxDecoration(color: (selected ? Pa.b600 : Pa.e600).withValues(alpha: .14), border: Border.all(color: selected ? Pa.b600 : Pa.e600, width: selected ? 1.5 : 1)),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(_label(f.key), style: PaType.text(9, color: Pa.ink, height: 1))),
        ))),
        if (movable) Positioned.fromRect(rect: handle.shift(-bounds.topLeft), child: GestureDetector(
          key: const ValueKey('zone-handle'), behavior: HitTestBehavior.opaque,
          onPanUpdate: (d) => _change(() => f.rect = resizeZone(f.rect, scale.toPoints(d.delta), _size)),
          child: Align(alignment: Alignment.topLeft, child: Container(width: 16, height: 16, decoration: BoxDecoration(color: Pa.b600, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)))),
        )),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = _template;
    final f = _field;
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) { if (!didPop) _leave(); },
      child: Scaffold(
        backgroundColor: Pa.ground,
        body: SafeArea(child: Column(children: [
          Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 8), child: Row(children: [
            PaIconButton('back', label: 'Înapoi', onTap: _leave), const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(str(t?['name'], 'Model'), maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.title),
              if (t != null) Text('versiunea ${t['version']} · ${templateStatusLabels[t['status']] ?? ''}${_dirty ? ' · Modificări nesalvate' : ''}', style: PaType.hint),
            ])),
          ])),
          if (_error != null) Padding(padding: const EdgeInsets.all(16), child: PaError(message: regError(_error!), onRetry: _load))
          else if (t == null) const Expanded(child: PaSpinner())
          else if (_pages.isEmpty) const Padding(padding: EdgeInsets.all(16), child: PaNote('Modelul standard se completează automat și nu are zone de mapat.', tone: PaNoteTone.blue))
          else ...[
            if (!_editable) const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: PaNote('O versiune publicată nu se mai modifică. Creează o versiune nouă.', tone: PaNoteTone.blue)),
            if (_pages.length > 1) Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6), child: Row(children: [
              PaIconButton('back', small: true, flat: true, label: 'Pagina anterioară', onTap: _page == 0 ? null : () => _show(_page - 1)),
              Expanded(child: Text('Pagina ${_page + 1} din ${_pages.length}', textAlign: TextAlign.center, style: PaType.sub)),
              PaIconButton('chevron', small: true, flat: true, label: 'Pagina următoare', onTap: _page + 1 >= _pages.length ? null : () => _show(_page + 1)),
            ])),
            Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: ClipRect(child: _canvas()))),
            Container(
              width: double.infinity, color: Colors.white, padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: RegCol(gap: 8, [
                if (_editable) Text(_draw ? 'Trage pe pagină pentru o zonă nouă.' : f != null ? 'Trage zona ca s-o muți, colțul ca s-o redimensionezi; atinge din nou pentru proprietăți.' : 'Atinge o zonă ca s-o alegi. Cu două degete mărești doar previzualizarea.', style: PaType.hint),
                if (_editable) RegActions([
                  PaButton(_draw ? 'Renunță' : 'Adaugă câmp', icon: _draw ? null : 'plus', size: PaBtnSize.sm, kind: _draw ? PaBtnKind.soft : PaBtnKind.blue, onTap: () => setState(() { _draw = !_draw; _selected = null; })),
                  if (f != null) PaButton('Proprietăți', size: PaBtnSize.sm, kind: PaBtnKind.soft, onTap: _edit),
                  if (f != null) PaButton('Dublează', size: PaBtnSize.sm, kind: PaBtnKind.soft, onTap: () => _change(() {
                    final c = f.copyWith(id: newClientKey())..rect = moveZone(f.rect, const Offset(8, 8), _size);
                    _fields.add(c); _selected = c.id;
                  })),
                  if (f != null) PaButton('Șterge câmpul', size: PaBtnSize.sm, kind: PaBtnKind.red, onTap: () => _change(() { _fields.remove(f); _selected = null; })),
                ]),
                if (f != null && _editable) SizedBox(height: 44, child: CustomSelect(value: f.key, placeholder: 'Câmp', options: [for (final c in _catalog) (str(c['key']), str(c['label']))], onChanged: (v) => _change(() => f.key = v))),
                RegActions([
                  if (_editable) RegAction('Salvează ciorna', _dirty ? _save : null),
                  RegAction('Previzualizare PDF', _preview, icon: 'eye'),
                  if (_editable) RegAction('Publică', _publish, kind: PaBtnKind.em),
                ]),
              ]),
            ),
          ],
        ])),
      ),
    );
  }
}
