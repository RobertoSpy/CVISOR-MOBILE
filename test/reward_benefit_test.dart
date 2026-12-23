import 'package:cvisor/core/numbers.dart';
import 'package:cvisor/core/format.dart';
import 'package:cvisor/features/common/reward_benefit.dart';
import 'package:cvisor/features/organization/org_a_common.dart';
import 'package:cvisor/features/student/map_logic.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('ro'));

  final combo = <String, dynamic>{
    'regular_price': 35, 'benefit_type': 'fixed_price', 'my_percent': 14, 'my_price': 30,
    'levels': [{'level': 1, 'percent': 14, 'price': 30}, {'level': 3, 'percent': 21, 'price': '27.50'}],
  };
  final percent = <String, dynamic>{'my_percent': null, 'levels': [{'level': 1, 'percent': 10}, {'level': 4, 'percent': 25}]};

  test('a reward shows its price or its percent, as on the site', () {
    expect(shownBenefit(combo), '30 lei');
    expect(shownBenefit({...combo, 'my_percent': null, 'my_price': null}), '27,50 lei');
    expect(shownBenefit(percent), '−25%');
    expect([for (final l in [1, 2, 3, 5]) benefitAt(combo, l)], ['30', '30', '27,50', '27,50']);
    expect(benefitAt({'levels': [{'level': 2, 'percent': 10}]}, 1), '–');
    expect(cardBenefit({...percent, 'card': {'purchased_percent': 12}}), '−12%');
  });

  test('unlimited uses and days are written out', () {
    expect(usesLabel(null), 'folosiri nelimitate');
    expect(usesLabel(1), '1 folosire pe card');
    expect([daysLabel(1), daysLabel(7), daysLabel(30), daysLabel(100), daysLabel(101), daysLabel(30, 'en')], ['1 zi', '7 zile', '30 de zile', '100 de zile', '101 zile', '30 days']);
  });

  test('prices typed by hand are read or refused with the reason', () {
    final read = readPrices('35', {1: '30', 2: '', 3: '27,5'});
    expect(read.error, isNull);
    expect(read.regular, 35);
    expect(read.levels, [{'level': 1, 'price': 30}, {'level': 3, 'price': 27.5}]);
    expect(readPrices('', {1: '30'}).error, contains('prețul normal'));
    expect(readPrices('35', {1: '35'}).error, contains('mai mic'));
    expect(readPrices('35', {1: '20', 2: '25'}).error, contains('mai mare decât la nivelul 1'));
    expect(readPrices('35', {1: '1.234,5'}).error, contains('nu e corect'));
    expect(readPrices('35', {1: ''}).error, contains('cel puțin un nivel'));
    expect(typedAmount('27.50'), '27,5');
    expect(typedAmount(null), '');
  });

  test('the limits of a card are the server\'s', () {
    expect(rewardLimitsProblem(uses: '', days: '', daily: ''), isNull);
    expect(rewardLimitsProblem(uses: '101', days: '30', daily: '1'), contains('1 și 100'));
    expect(rewardLimitsProblem(uses: '1', days: '366', daily: '1'), contains('365'));
    expect(rewardLimitsProblem(uses: '1', days: '30', daily: '0'), contains('1 și 50'));
  });

  test('"12,5" is a price, not free entry', () {
    expect(parseNumber('12,5'), 12.5);
    expect(parseNumber('12.5'), 12.5);
    expect(parseNumber(''), isNull);
    expect(eventNumbersProblem(price: '12,5', spots: '30', hours: '2'), isNull);
    expect(eventNumbersProblem(price: 'abc', spots: '', hours: ''), contains('Prețul'));
    expect(eventNumbersProblem(price: '', spots: '0', hours: ''), contains('locuri'));
    expect(eventNumbersProblem(price: '', spots: '', hours: '1,5'), contains('Durata'));
  });

  test('an event whose sign-ups closed is not over before its day', () {
    String day(int offset) => bucharestDay(DateTime.now().add(Duration(days: offset)));
    expect(oaIsOver({'deadline': day(-3), 'event_start_date': day(2)}), isFalse);
    expect(oaIsOver({'deadline': day(-3), 'event_start_date': day(-1)}), isTrue);
    expect(oaIsOver({'deadline': day(-1)}), isTrue);
    expect(oaIsOver({'deadline': day(0)}), isFalse);
    expect(oaIsOver({'is_program': true, 'deadline': day(-20), 'event_start_date': day(-10), 'event_end_date': day(5)}), isFalse);
    expect(oaIsOver({'status': 'archived', 'deadline': day(9)}), isTrue);
  });

  test('an hour picked in a form is Romania\'s, summer and winter', () {
    expect(romanianInstant('2026-07-01', '10:00')!.toIso8601String(), '2026-07-01T07:00:00.000Z');
    expect(romanianInstant('2026-12-23', '10:00')!.toIso8601String(), '2026-12-23T08:00:00.000Z');
    expect(romanianInstant('2026-02-31', '10:00'), isNull);
    expect(romanianInstant('2026-07-01', '25:00'), isNull);
    expect(endOfRomanianDay('2026-12-31')!.toIso8601String(), '2026-12-31T21:59:59.000Z');
    expect(endOfRomanianDay(''), isNull);
  });

  test('the city is not written twice after a picked address', () {
    expect(placeWithCity('Strada Lăpușneanu 14, 700057, Iași', 'Iasi'), 'Strada Lăpușneanu 14, 700057, Iași');
    expect(placeWithCity('Aula Magna', 'Iași'), 'Aula Magna, Iași');
    expect(placeWithCity(null, 'Iași'), 'Iași');
    expect(placeWithCity('Online', ''), 'Online');
  });

  test('days until an event follow Romania\'s calendar', () {
    expect(daysUntil('2026-12-24', DateTime(2026, 12, 23, 23, 50)), 1);
    expect(daysUntil(null), isNull);
  });
}
