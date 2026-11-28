import 'package:intl/intl.dart';

/// Money formatting helpers. All internal money is integer paisa; this
/// class converts paisa → BDT display string using the user's chosen
/// number grouping (en_IN = South-Asian 10,00,000; en_US = western 1,000,000).
class MoneyFormat {
  const MoneyFormat._();

  /// Indian/South-Asian grouping pattern (groups of 2 after the last 3).
  static const String _indianPattern = '#,##,##0';
  static const String _westernPattern = '#,##0';

  static String _patternFor(String grouping, {bool decimals = false}) {
    final base =
        grouping == 'en_US' ? _westernPattern : _indianPattern;
    return decimals ? '$base.##' : base;
  }

  /// Format paisa as BDT string with ৳ prefix.
  /// Negative values render with a leading minus sign per the brief:
  /// "৳ prefix everywhere, red for negatives".
  static String taka(int paisa, {String grouping = 'en_IN'}) {
    final bdTaka = paisa / 100;
    final sign = bdTaka.isNegative ? '-' : '';
    final abs = bdTaka.abs();
    final fmt = NumberFormat(_patternFor(grouping, decimals: true), grouping);
    return '$sign৳${fmt.format(abs)}';
  }

  /// Whole-taka version (no paise shown).
  static String takaWhole(int paisa, {String grouping = 'en_IN'}) {
    final bdTaka = paisa ~/ 100;
    final sign = bdTaka.isNegative ? '-' : '';
    final abs = bdTaka.abs();
    final fmt = NumberFormat(_patternFor(grouping), grouping);
    return '$sign৳${fmt.format(abs)}';
  }

  /// Plain number for input fields.
  static String decimal(int paisa) {
    final bdTaka = paisa / 100;
    return bdTaka.toStringAsFixed(2);
  }
}