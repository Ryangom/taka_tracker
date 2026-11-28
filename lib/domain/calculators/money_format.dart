import 'package:intl/intl.dart';

/// Money formatting helpers. All internal money is integer paisa; this
/// class converts paisa → BDT display string using the user's chosen
/// number grouping (en_IN = South-Asian 10,00,000; en_US = western).
class MoneyFormat {
  const MoneyFormat._();

  /// Format paisa as BDT string with ৳ prefix.
  /// Negative values render with ৳ and a leading minus sign per the
  /// brief: "৳ prefix everywhere, red for negatives".
  static String taka(int paisa, {String grouping = 'en_IN'}) {
    final bdTaka = paisa / 100;
    final sign = bdTaka.isNegative ? '-' : '';
    final abs = bdTaka.abs();
    final fmt = NumberFormat('#,##,##0.##', grouping);
    return '$sign৳${fmt.format(abs)}';
  }

  /// Whole-taka version (no paise shown).
  static String takaWhole(int paisa, {String grouping = 'en_IN'}) {
    final bdTaka = paisa ~/ 100;
    final sign = bdTaka.isNegative ? '-' : '';
    final abs = bdTaka.abs();
    final fmt = NumberFormat('#,##,##0', grouping);
    return '$sign৳${fmt.format(abs)}';
  }

  /// Plain number for input fields.
  static String decimal(int paisa) {
    final bdTaka = paisa / 100;
    return bdTaka.toStringAsFixed(2);
  }
}
