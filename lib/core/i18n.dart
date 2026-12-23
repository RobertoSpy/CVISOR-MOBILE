import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The web app's own dictionaries (frontend/src/shared/dictionaries/{ro,en}.json and the student
/// copy features/student/copy/{ro,en}.json), copied into assets/i18n so every string is the same.
class Dict {
  Dict(this.locale, this._main, this._student);
  final String locale;
  final Map<String, dynamic> _main;
  final Map<String, dynamic> _student;

  static dynamic _at(Map<String, dynamic> root, String path) {
    dynamic node = root;
    for (final key in path.split('.')) {
      if (node is Map<String, dynamic> && node.containsKey(key)) {
        node = node[key];
      } else if (node is List) {
        final i = int.tryParse(key);
        if (i == null || i >= node.length) return null;
        node = node[i];
      } else {
        return null;
      }
    }
    return node;
  }

  /// `t('orgApp.shell.home')`: a string of the shared dictionary; the path itself when missing.
  String t(String path, [Map<String, Object?> vars = const {}]) => interpolate((_at(_main, path) ?? path).toString(), vars);

  /// `s('shell.home')`: a string of the student copy.
  String s(String path, [Map<String, Object?> vars = const {}]) => interpolate((_at(_student, path) ?? path).toString(), vars);

  /// Raw node (lists, maps) of the shared dictionary.
  dynamic node(String path) => _at(_main, path);
  dynamic sNode(String path) => _at(_student, path);

  List<String> list(String path) => ((_at(_main, path) as List?) ?? const []).map((e) => e.toString()).toList();
  List<String> sList(String path) => ((_at(_student, path) as List?) ?? const []).map((e) => e.toString()).toList();

  /// shared/utils/interpolate.ts: `{name}` placeholders.
  static String interpolate(String text, Map<String, Object?> vars) {
    if (vars.isEmpty) return text;
    return _singularForms(text, vars).replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => vars.containsKey(m[1]) ? '${vars[m[1]] ?? ''}' : m[0]!);
  }

  bool get isEn => locale == 'en';
}

/// shared/utils/interpolate.ts SINGULAR: what a counted noun becomes after 1 ("1 ore" -> "1 oră"); longer phrases first.
const _singular = [
  ('taskuri sau ore confirmate', 'task sau oră confirmată'),
  ('locuri disponibile', 'loc disponibil'),
  ('locuri apropiate', 'loc apropiat'),
  ('recompense active', 'recompensă activă'),
  ('carduri active', 'card activ'),
  ('folosiri rămase', 'folosire rămasă'),
  ('evenimente', 'eveniment'),
  ('organizații', 'organizație'),
  ('credite', 'credit'),
  ('puncte', 'punct'),
  ('zile', 'zi'),
  ('ore', 'oră'),
  ('locuri', 'loc'),
  ('rezultate', 'rezultat'),
  ('urmăritori', 'urmăritor'),
  ('voluntari', 'voluntar'),
  ('volunteers', 'volunteer'),
  ('vizualizări', 'vizualizare'),
  ('activități', 'activitate'),
  ('experiențe', 'experiență'),
  ('studii', 'studiu'),
  ('linkuri', 'link'),
  ('dispozitive', 'dispozitiv'),
  ('oferte', 'ofertă'),
  ('folosiri', 'folosire'),
  ('tasks or hours confirmed', 'task or hour confirmed'),
  ('active cards', 'active card'),
  ('active days', 'active day'),
  ('active rewards', 'active reward'),
  ('nearby places', 'nearby place'),
  ('more credits', 'more credit'),
  ('more days', 'more day'),
  ('more organizations', 'more organization'),
  ('events', 'event'),
  ('organizations', 'organization'),
  ('credits', 'credit'),
  ('points', 'point'),
  ('days', 'day'),
  ('hours', 'hour'),
  ('spots', 'spot'),
  ('results', 'result'),
  ('followers', 'follower'),
  ('views', 'view'),
  ('activities', 'activity'),
  ('experiences', 'experience'),
  ('entries', 'entry'),
  ('links', 'link'),
  ('devices', 'device'),
  ('offers', 'offer'),
  ('uses', 'use'),
];

/// The noun on its own, for a count written in another widget: countedNoun(1, 'evenimente') is 'eveniment'.
String countedNoun(int n, String plural) => _singularForms('{n} $plural', {'n': n}).substring(4);

/// Right after a `{name}` whose value is 1, a known plural is written in the singular.
String _singularForms(String text, Map<String, Object?> vars) => text.replaceAllMapped(RegExp(r'\{(\w+)\} ([^{}]+)'), (m) {
  if ('${vars[m[1]]}' != '1') return m[0]!;
  final rest = m[2]!;
  for (final (plural, one) in _singular) {
    if (rest.startsWith(plural) && !RegExp(r'^\p{L}', unicode: true).hasMatch(rest.substring(plural.length))) return '{${m[1]}} $one${rest.substring(plural.length)}';
  }
  return m[0]!;
});

const _storageKey = 'cvisor_lang';

Future<Dict> loadDict(String locale) async {
  final main = jsonDecode(await rootBundle.loadString('assets/i18n/$locale.json')) as Map<String, dynamic>;
  final student = jsonDecode(await rootBundle.loadString('assets/i18n/student_$locale.json')) as Map<String, dynamic>;
  return Dict(locale, main, student);
}

Future<String> savedLocale() async {
  try {
    final p = await SharedPreferences.getInstance();
    final v = p.getString(_storageKey);
    return v == 'en' ? 'en' : 'ro';
  } catch (_) {
    return 'ro';
  }
}

/// The dictionary in use; overridden in main() with the one loaded at start.
final dictProvider = NotifierProvider<DictNotifier, Dict>(DictNotifier.new);

class DictNotifier extends Notifier<Dict> {
  static late Dict initial;
  @override
  Dict build() => initial;

  Future<void> setLocale(String locale) async {
    if (locale == state.locale) return;
    state = await loadDict(locale);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_storageKey, locale);
    } catch (_) {}
  }
}
