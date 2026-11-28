/// Strict BDT string → integer paisa parser.
///
/// Accepts user-friendly input such as `৳ 18,212`, `1,250.50`, `.75`,
/// `10,00,000.05` (South-Asian grouping) and converts it to exact integer
/// paisa (`1 BDT = 100 paisa`) without floating-point rounding drift.
///
/// Rejects empty strings, negatives, non-numeric text and zero/negative
/// results (returns `null`). A third decimal digit is rounded half-up so
/// `12.345` → `1235` paisa.
class AmountParser {
  const AmountParser._();

  static final RegExp _valid = RegExp(r'^\d*\.?\d*$');

  static int? tryParsePaisa(String raw) {
    // Strip currency symbols, grouping commas and all whitespace.
    final cleaned = raw
        .replaceAll('৳', '')
        .replaceAll(',', '')
        .replaceAll(' ', '')
        .replaceAll('\u00A0', '')
        .trim();
    if (cleaned.isEmpty) return null;
    // Reject signs and anything that is not digits with an optional dot.
    if (cleaned.contains('-') || cleaned.contains('+')) return null;
    if (!_valid.hasMatch(cleaned)) return null;

    final dotIndex = cleaned.indexOf('.');
    final intPartStr =
        dotIndex < 0 ? cleaned : cleaned.substring(0, dotIndex);
    final fracPartStr =
        dotIndex < 0 ? '' : cleaned.substring(dotIndex + 1);

    // Require at least one digit somewhere.
    if (intPartStr.isEmpty && fracPartStr.isEmpty) return null;

    final intPart = intPartStr.isEmpty ? 0 : int.tryParse(intPartStr);
    if (intPart == null) return null;

    var paisa = intPart * 100;
    if (fracPartStr.isNotEmpty) {
      if (fracPartStr.length <= 2) {
        final padded = fracPartStr.padRight(2, '0');
        paisa += int.parse(padded);
      } else {
        final firstTwo = int.parse(fracPartStr.substring(0, 2));
        final thirdDigit = fracPartStr.codeUnitAt(2) - 48; // '0' == 48
        paisa += firstTwo;
        if (thirdDigit >= 5) paisa += 1;
      }
    }

    if (paisa <= 0) return null;
    return paisa;
  }
}