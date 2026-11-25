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
    return text.replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => vars.containsKey(m[1]) ? '${vars[m[1]] ?? ''}' : m[0]!);
  }

  bool get isEn => locale == 'en';
}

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
