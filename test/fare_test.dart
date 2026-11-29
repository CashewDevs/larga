import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lugar_lang/models/fare.dart';
import 'package:lugar_lang/models/jeep_route.dart';

void main() {
  late FareTable fares;

  setUpAll(() {
    final raw = File('assets/data/fares.json').readAsStringSync();
    fares = FareTable.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  });

  const trad = JeepType.traditional;
  const modern = JeepType.modern;

  test('bundled fares.json has the Sept 28, 2026 rates', () {
    expect(fares.effective, '2026-09-28');
    expect(fares.rateFor(trad).baseFare, 14);
    expect(fares.rateFor(trad).perKm, 2.0);
    expect(fares.rateFor(modern).baseFare, 17);
    expect(fares.rateFor(modern).perKm, 2.4);
    expect(fares.discountPercent, 20);
  });

  test('traditional: minimum fare covers the first 4 km', () {
    expect(fares.fare(trad, 300), 14);
    expect(fares.fare(trad, 3000), 14);
    expect(fares.fare(trad, 4000), 14);
  });

  test('traditional: every started km after 4 adds ₱2', () {
    expect(fares.fare(trad, 4001), 16);
    expect(fares.fare(trad, 6300), 20); // 14 + 3 × 2
    expect(fares.fare(trad, 10000), 26);
  });

  test('modern: ₱17 + ₱2.40 per km, rounded to ₱0.25', () {
    expect(fares.fare(modern, 3000), 17);
    expect(fares.fare(modern, 5000), 19.5); // 19.40 -> 19.50
    expect(fares.fare(modern, 6000), 21.75); // 21.80 -> 21.75
  });

  test('discount: 20% off with the discounted minimums', () {
    expect(fares.fare(trad, 3000, discounted: true), 11.25);
    expect(fares.fare(modern, 3000, discounted: true), 13.5);
    expect(fares.fare(trad, 6300, discounted: true), 16); // 20 × 0.8
    expect(fares.fare(trad, 5000, discounted: true), 12.75); // 16 × 0.8 = 12.80 -> 12.75
  });

  test('fare formatting', () {
    expect(formatPeso(14), '₱14');
    expect(formatPeso(11.25), '₱11.25');
    expect(formatPeso(19.5), '₱19.50');
    expect(formatFareEstimate(20), '≈ ₱20');
  });
}
