import 'dart:convert';

String exportText(Object? value) => const HtmlEscape().convert('${value ?? ''}').replaceAll('\r\n', '\n').replaceAll('\n', '<br>');
String exportFields(Iterable<(String, Object?)> fields) => fields.map((f) => '<p><b>${exportText(f.$1)}:</b> ${exportText(f.$2 ?? '—')}</p>').join();
String exportTable(Iterable<Object?> headers, Iterable<Iterable<Object?>> rows) =>
    '<table><tr>${headers.map((h) => '<th>${exportText(h)}</th>').join()}</tr>${rows.map((r) => '<tr>${r.map((v) => '<td>${exportText(v)}</td>').join()}</tr>').join()}</table>';
