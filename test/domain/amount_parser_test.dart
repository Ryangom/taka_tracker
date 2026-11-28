import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/domain/calculators/amount_parser.dart';

void main() {
  group('AmountParser.tryParsePaisa', () {
    test('parses plain integer taka', () {
      expect(AmountParser.tryParsePaisa('250'), 25000);
    });

    test('parses comma-grouped with decimals', () {
      expect(AmountParser.tryParsePaisa('1,250.50'), 125050);
    });

    test('parses taka sign and spaces', () {
      expect(AmountParser.tryParsePaisa('৳ 18,212'), 1821200);
    });

    test('parses leading-dot paise only', () {
      expect(AmountParser.tryParsePaisa('.75'), 75);
    });

    test('parses South-Asian grouping with paise', () {
      expect(AmountParser.tryParsePaisa('10,00,000.05'), 100000005);
    });

    test('rounds a third decimal digit half-up', () {
      expect(AmountParser.tryParsePaisa('12.345'), 1235);
      expect(AmountParser.tryParsePaisa('12.344'), 1234);
    });

    test('rejects empty, negative, non-numeric and zero', () {
      expect(AmountParser.tryParsePaisa(''), isNull);
      expect(AmountParser.tryParsePaisa('   '), isNull);
      expect(AmountParser.tryParsePaisa('-50'), isNull);
      expect(AmountParser.tryParsePaisa('abc'), isNull);
      expect(AmountParser.tryParsePaisa('0'), isNull);
      expect(AmountParser.tryParsePaisa('0.00'), isNull);
    });

    test('handles a bare taka sign with no digits', () {
      expect(AmountParser.tryParsePaisa('৳'), isNull);
    });
  });
}