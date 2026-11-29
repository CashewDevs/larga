import 'jeep_route.dart';

/// Fare rule for one jeep type: a minimum fare for the first [baseKm], then [perKm]
/// for every started kilometre after that.
class FareRate {
  const FareRate({required this.baseFare, required this.baseKm, required this.perKm, required this.discountMin});

  factory FareRate.fromJson(Map<String, dynamic> json) => FareRate(
        baseFare: (json['base_fare'] as num).toDouble(),
        baseKm: (json['base_km'] as num).toDouble(),
        perKm: (json['per_km'] as num).toDouble(),
        discountMin: (json['discount_min'] as num).toDouble(),
      );

  final double baseFare;
  final double baseKm;
  final double perKm;

  /// Lowest discounted fare (student / senior / PWD).
  final double discountMin;
}

/// Fare matrix loaded from assets/data/fares.json.
class FareTable {
  const FareTable({
    required this.version,
    this.revision = 0,
    required this.effective,
    required this.note,
    required this.rounding,
    required this.discountLabel,
    required this.discountPercent,
    required this.rates,
  });

  factory FareTable.fromJson(Map<String, dynamic> json) {
    final discount = json['discount'] as Map<String, dynamic>;
    final types = json['types'] as Map<String, dynamic>;
    return FareTable(
      version: json['version'] as int,
      revision: json['revision'] as int? ?? 0,
      effective: json['effective'] as String,
      note: json['note'] as String? ?? '',
      rounding: (json['rounding'] as num?)?.toDouble() ?? 0.25,
      discountLabel: discount['label'] as String? ?? 'Discount',
      discountPercent: (discount['percent'] as num).toDouble(),
      rates: {
        for (final e in types.entries) JeepType.parse(e.key): FareRate.fromJson(e.value as Map<String, dynamic>),
      },
    );
  }

  /// Highest data-format version this app can read.
  static const supportedVersion = 1;

  final int version;

  /// Bumped by hand whenever the rates change; newer downloaded fares replace older ones.
  final int revision;

  /// Date the rates took effect (YYYY-MM-DD).
  final String effective;
  final String note;

  /// Fares are rounded to the nearest multiple of this (₱0.25).
  final double rounding;
  final String discountLabel;
  final double discountPercent;
  final Map<JeepType, FareRate> rates;

  FareRate rateFor(JeepType type) => rates[type] ?? rates[JeepType.traditional]!;

  /// Estimated fare in pesos for riding [meters] on a jeep of [type].
  ///
  /// fare = base + max(0, ceil(km − baseKm)) × perKm; the discount takes [discountPercent]
  /// off but never goes below the rate's discounted minimum; then rounded to [rounding].
  double fare(JeepType type, double meters, {bool discounted = false}) {
    final rate = rateFor(type);
    final km = meters / 1000;
    // Tolerance so 4.000000001 km (float noise) doesn't count as a started 5th km.
    final extraKm = (km - rate.baseKm - 1e-6).ceil().clamp(0, 1 << 20);
    var pesos = rate.baseFare + extraKm * rate.perKm;
    if (discounted) {
      pesos = pesos * (1 - discountPercent / 100);
      if (pesos < rate.discountMin) pesos = rate.discountMin;
    }
    return roundTo(pesos, rounding);
  }
}

double roundTo(double value, double step) => step <= 0 ? value : (value / step).round() * step;

/// "₱14", "₱11.25", "₱16.50".
String formatPeso(double pesos) {
  final cents = (pesos * 100).round();
  if (cents % 100 == 0) return '₱${cents ~/ 100}';
  return '₱${(cents / 100).toStringAsFixed(2)}';
}

/// "≈ ₱14", the way every estimated fare is shown in the app.
String formatFareEstimate(double pesos) => '≈ ${formatPeso(pesos)}';
