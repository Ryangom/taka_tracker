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

  static const List<String> _banglaDigitChars = [
    '০',
    '১',
    '২',
    '৩',
    '৪',
    '৫',
    '৬',
    '৭',
    '৮',
    '৯',
  ];

  /// Converts ASCII digits `0–9` in [input] to Bengali digits `০–৯`.
  static String toBanglaDigits(String input) {
    final buf = StringBuffer();
    for (var i = 0; i < input.length; i++) {
      final code = input.codeUnitAt(i);
      if (code >= 48 && code <= 57) {
        buf.write(_banglaDigitChars[code - 48]);
      } else {
        buf.writeCharCode(code);
      }
    }
    return buf.toString();
  }

  /// Format paisa as BDT string with ৳ prefix.
  /// Negative values render with a leading minus sign per the brief:
  /// "৳ prefix everywhere, red for negatives".
  static String taka(
    int paisa, {
    String grouping = 'en_IN',
    bool banglaDigits = false,
  }) {
    final bdTaka = paisa / 100;
    final sign = bdTaka.isNegative ? '-' : '';
    final abs = bdTaka.abs();
    final fmt = NumberFormat(_patternFor(grouping, decimals: true), grouping);
    final raw = '$sign৳${fmt.format(abs)}';
    return banglaDigits ? toBanglaDigits(raw) : raw;
  }

  /// Whole-taka version (no paise shown).
  static String takaWhole(
    int paisa, {
    String grouping = 'en_IN',
    bool banglaDigits = false,
  }) {
    final bdTaka = paisa ~/ 100;
    final sign = bdTaka.isNegative ? '-' : '';
    final abs = bdTaka.abs();
    final fmt = NumberFormat(_patternFor(grouping), grouping);
    final raw = '$sign৳${fmt.format(abs)}';
    return banglaDigits ? toBanglaDigits(raw) : raw;
  }

  /// Plain number for input fields.
  static String decimal(int paisa) {
    final bdTaka = paisa / 100;
    return bdTaka.toStringAsFixed(2);
  }
}