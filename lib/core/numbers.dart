import 'package:flutter/services.dart';

/// A number typed by hand: a Romanian keyboard writes "12,5" where the API reads 12.5. Null when it is not one.
num? parseNumber(Object? typed) => num.tryParse('${typed ?? ''}'.trim().replaceAll(',', '.'));

/// Only digits, for a field that takes whole numbers (places, days, uses).
final wholeNumberOnly = <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly];

/// Digits and one decimal mark, for an amount or a price.
final decimalNumberOnly = <TextInputFormatter>[
  TextInputFormatter.withFunction((before, after) => RegExp(r'^\d*[.,]?\d*$').hasMatch(after.text) ? after : before),
];

/// What the server would refuse about the numbers of an event, said before it is sent; null when they are fine.
String? eventNumbersProblem({required String price, required String spots, required String hours}) {
  bool whole(String typed, int min, int max) {
    final n = int.tryParse(typed.trim());
    return typed.trim().isEmpty || (n != null && n >= min && n <= max);
  }
  final cost = price.trim().isEmpty ? 0 : parseNumber(price);
  if (cost == null || cost < 0 || cost > 1000000) return 'Prețul trebuie să fie un număr între 0 și 1.000.000.';
  if (!whole(spots, 1, 100000)) return 'Numărul de locuri trebuie să fie între 1 și 100.000.';
  if (!whole(hours, 0, 1000)) return 'Durata trebuie să fie un număr întreg de ore, cel mult 1000.';
  return null;
}
