import '../../domain/entities/entities.dart';
import '../database/database.dart';

/// Column index mapping for parsing a CSV bank / mobile-wallet statement.
class CsvColumnMapping {
  const CsvColumnMapping({
    required this.dateCol,
    required this.amountCol,
    this.debitCol,
    this.creditCol,
    this.descriptionCol,
    this.typeCol,
    this.categoryCol,
    this.hasHeader = true,
  });

  final int dateCol;
  final int amountCol;
  final int? debitCol;
  final int? creditCol;
  final int? descriptionCol;
  final int? typeCol;
  final int? categoryCol;
  final bool hasHeader;

  bool get usesDebitCredit => debitCol != null || creditCol != null;

  CsvColumnMapping copyWith({
    int? dateCol,
    int? amountCol,
    int? debitCol,
    int? creditCol,
    int? descriptionCol,
    int? typeCol,
    int? categoryCol,
    bool? hasHeader,
  }) {
    return CsvColumnMapping(
      dateCol: dateCol ?? this.dateCol,
      amountCol: amountCol ?? this.amountCol,
      debitCol: debitCol ?? this.debitCol,
      creditCol: creditCol ?? this.creditCol,
      descriptionCol: descriptionCol ?? this.descriptionCol,
      typeCol: typeCol ?? this.typeCol,
      categoryCol: categoryCol ?? this.categoryCol,
      hasHeader: hasHeader ?? this.hasHeader,
    );
  }
}

/// Validated transaction candidate parsed from a single CSV data row.
class CsvParsedRow {
  const CsvParsedRow({
    required this.date,
    required this.type,
    required this.amountPaisa,
    required this.description,
    required this.category,
  });

  final DateTime date;
  final TransactionType type;
  final int amountPaisa; // integer paisa, always > 0
  final String description;
  final String category;
}

/// Initial inspection result returned before full CSV row conversion.
class CsvPreview {
  const CsvPreview({
    required this.headers,
    required this.sampleRows,
    required this.suggestedMapping,
    required this.totalDataRows,
  });

  final List<String> headers;
  final List<List<String>> sampleRows;
  final CsvColumnMapping suggestedMapping;
  final int totalDataRows;
}

/// Pure-Dart RFC-4180 CSV parser and transaction importer tailored for
/// Bangladesh bank, bKash, and Nagad CSV statements.
class CsvImportService {
  const CsvImportService();

  static const Map<String, int> _monthNames = <String, int>{
    'jan': 1,
    'january': 1,
    'feb': 2,
    'february': 2,
    'mar': 3,
    'march': 3,
    'apr': 4,
    'april': 4,
    'may': 5,
    'jun': 6,
    'june': 6,
    'jul': 7,
    'july': 7,
    'aug': 8,
    'august': 8,
    'sep': 9,
    'sept': 9,
    'september': 9,
    'oct': 10,
    'october': 10,
    'nov': 11,
    'november': 11,
    'dec': 12,
    'december': 12,
  };

  static const Set<String> _expenseTypes = <String>{
    'expense',
    'debit',
    'dr',
    'dr.',
    'out',
    'withdraw',
    'withdrawal',
    'payment',
    'make payment',
    'cash out',
    'send money',
    'bill pay',
    'mobile recharge',
    'purchase',
    'charge',
    'fee',
  };

  static const Set<String> _incomeTypes = <String>{
    'income',
    'credit',
    'cr',
    'cr.',
    'in',
    'deposit',
    'cash in',
    'received',
    'receive money',
    'add money',
    'salary',
    'refund',
    'cashback',
    'interest',
  };

  static final RegExp _isoDateRe = RegExp(
    r'^(\d{4})[-/](\d{1,2})[-/](\d{1,2})(?:[T\s].*)?$',
  );
  static final RegExp _slashOrDashDateRe = RegExp(
    r'^(\d{1,2})([/-])(\d{1,2})\2(\d{2,4})(?:\s+.*)?$',
  );
  static final RegExp _dayMonthYearRe = RegExp(
    r'^(\d{1,2})[\s/-]+([A-Za-z]{3,9}),?[\s/-]+(\d{2,4})(?:\s+.*)?$',
  );
  static final RegExp _monthDayYearRe = RegExp(
    r'^([A-Za-z]{3,9})[\s/-]+(\d{1,2}),?[\s/-]+(\d{2,4})(?:\s+.*)?$',
  );
  static final RegExp _currencyPrefixOrSuffixRe = RegExp(
    r'(?:৳|bdt|taka|tk\.?|rs\.?|\$)',
    caseSensitive: false,
  );
  static final RegExp _numericMoneyRe = RegExp(r'^\d+(?:\.\d+)?$');

  /// Parses an RFC-4180 CSV string into rows of string cells.
  ///
  /// Handles UTF-8 BOM, `\r\n` and `\n` line endings, quoted fields with
  /// escaped `""` quotes, embedded commas, and embedded newlines. Completely
  /// blank rows are skipped.
  List<List<String>> parseCsv(String content) {
    if (content.isEmpty) return <List<String>>[];

    final text = content.startsWith('\uFEFF') ? content.substring(1) : content;
    final rows = <List<String>>[];
    var currentRow = <String>[];
    final field = StringBuffer();
    var inQuotes = false;
    var atFieldStart = true;

    void finishField() {
      currentRow.add(field.toString());
      field.clear();
      atFieldStart = true;
    }

    void finishRow() {
      finishField();
      final isBlank = currentRow.every((cell) => cell.trim().isEmpty);
      if (!isBlank) {
        rows.add(currentRow);
      }
      currentRow = <String>[];
    }

    var i = 0;
    while (i < text.length) {
      final ch = text[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            field.write('"');
            i += 2;
            continue;
          }
          inQuotes = false;
          i++;
          continue;
        }
        field.write(ch);
        i++;
        continue;
      }

      if (ch == '"' && atFieldStart) {
        inQuotes = true;
        atFieldStart = false;
        i++;
        continue;
      }

      if (ch == ',') {
        finishField();
        i++;
        continue;
      }

      if (ch == '\r') {
        finishRow();
        if (i + 1 < text.length && text[i + 1] == '\n') {
          i += 2;
        } else {
          i++;
        }
        continue;
      }

      if (ch == '\n') {
        finishRow();
        i++;
        continue;
      }

      field.write(ch);
      atFieldStart = false;
      i++;
    }

    if (field.isNotEmpty || currentRow.isNotEmpty) {
      finishRow();
    }

    return rows;
  }

  /// Inspects CSV [content], detects column headers and suggests a
  /// [CsvColumnMapping] for common Bangladesh bank / bKash / Nagad exports.
  CsvPreview inspect(String content) {
    final allRows = parseCsv(content);
    if (allRows.isEmpty) {
      return const CsvPreview(
        headers: <String>[],
        sampleRows: <List<String>>[],
        suggestedMapping: CsvColumnMapping(dateCol: 0, amountCol: 1),
        totalDataRows: 0,
      );
    }

    final firstRow = allRows.first;
    final hasHeader = _looksLikeHeaderRow(firstRow);
    final headers = hasHeader
        ? firstRow.map((h) => h.trim()).toList()
        : List<String>.generate(
            firstRow.length,
            (idx) => 'Column ${idx + 1}',
          );
    final dataRows = hasHeader ? allRows.skip(1).toList() : allRows;

    final suggestedMapping = _suggestMapping(headers, hasHeader: hasHeader);
    final sampleRows = dataRows.take(5).toList();

    return CsvPreview(
      headers: headers,
      sampleRows: sampleRows,
      suggestedMapping: suggestedMapping,
      totalDataRows: dataRows.length,
    );
  }

  /// Converts CSV [content] into validated [CsvParsedRow] records using
  /// [mapping], collecting row-level error messages without throwing.
  ({List<CsvParsedRow> rows, List<String> errors}) buildRows(
    String content,
    CsvColumnMapping mapping, {
    String defaultExpenseCategory = 'Other',
    String defaultIncomeCategory = 'Other Income',
  }) {
    final rawRows = parseCsv(content);
    final parsedRows = <CsvParsedRow>[];
    final errors = <String>[];

    if (rawRows.isEmpty) {
      return (rows: parsedRows, errors: errors);
    }

    final startIndex = mapping.hasHeader ? 1 : 0;
    for (var i = startIndex; i < rawRows.length; i++) {
      final row = rawRows[i];
      final rowNum = i + 1;

      final rawDate = _cellAt(row, mapping.dateCol)?.trim() ?? '';
      if (rawDate.isEmpty) {
        errors.add('Row $rowNum: missing date');
        continue;
      }
      final date = _parseDate(rawDate);
      if (date == null) {
        errors.add('Row $rowNum: invalid date "$rawDate"');
        continue;
      }

      final amountAndType = _resolveAmountAndType(
        row: row,
        rowNum: rowNum,
        mapping: mapping,
        errors: errors,
      );
      if (amountAndType == null) {
        continue;
      }

      final description = (_cellAt(row, mapping.descriptionCol) ?? '').trim();
      final rawCategory = (_cellAt(row, mapping.categoryCol) ?? '').trim();
      final category = rawCategory.isNotEmpty
          ? rawCategory
          : switch (amountAndType.type) {
              TransactionType.income ||
              TransactionType.savingsWithdrawal =>
                defaultIncomeCategory,
              TransactionType.transfer => 'Transfer',
              TransactionType.expense ||
              TransactionType.debtPayment ||
              TransactionType.savingsDeposit ||
              TransactionType.balanceAdjustmentOut =>
                defaultExpenseCategory,
              TransactionType.balanceAdjustmentIn => defaultIncomeCategory,
            };

      parsedRows.add(
        CsvParsedRow(
          date: date,
          type: amountAndType.type,
          amountPaisa: amountAndType.amountPaisa,
          description: description,
          category: category,
        ),
      );
    }

    return (rows: parsedRows, errors: errors);
  }

  /// Inserts parsed CSV [rows] into [db] under [accountName] in a single
  /// database transaction and returns the number of rows imported.
  Future<int> importRows(
    AppDatabase db,
    List<CsvParsedRow> rows, {
    required String accountName,
  }) async {
    if (rows.isEmpty) return 0;

    final trimmedAccount = accountName.trim();
    final matchedAccount = await db.accountsDao.byName(trimmedAccount);
    final accountFromId = matchedAccount?.id;

    await db.transaction(() async {
      for (final row in rows) {
        await db.transactionsDao.upsert(
          date: row.date,
          type: row.type.name,
          category: row.category,
          accountFrom: trimmedAccount,
          accountFromId: accountFromId,
          amount: row.amountPaisa,
          description: row.description,
        );
      }
    });

    return rows.length;
  }

  ({TransactionType type, int amountPaisa})? _resolveAmountAndType({
    required List<String> row,
    required int rowNum,
    required CsvColumnMapping mapping,
    required List<String> errors,
  }) {
    final rawType = (_cellAt(row, mapping.typeCol) ?? '').trim();
    final explicitType = rawType.isEmpty ? null : _parseType(rawType);

    if (mapping.usesDebitCredit) {
      final rawDebit = (_cellAt(row, mapping.debitCol) ?? '').trim();
      final rawCredit = (_cellAt(row, mapping.creditCol) ?? '').trim();

      int? debitPaisa;
      if (rawDebit.isNotEmpty && !_isEmptyPlaceholder(rawDebit)) {
        debitPaisa = _parseMoneyToPaisa(rawDebit);
        if (debitPaisa == null) {
          errors.add('Row $rowNum: invalid debit amount "$rawDebit"');
          return null;
        }
      }

      int? creditPaisa;
      if (rawCredit.isNotEmpty && !_isEmptyPlaceholder(rawCredit)) {
        creditPaisa = _parseMoneyToPaisa(rawCredit);
        if (creditPaisa == null) {
          errors.add('Row $rowNum: invalid credit amount "$rawCredit"');
          return null;
        }
      }

      final debit = (debitPaisa ?? 0).abs();
      final credit = (creditPaisa ?? 0).abs();

      if (debit > 0 && credit > 0) {
        errors.add('Row $rowNum: both debit and credit amounts are non-zero');
        return null;
      }
      if (debit == 0 && credit == 0) {
        errors.add('Row $rowNum: missing or zero amount');
        return null;
      }

      if (debit > 0) {
        return (
          type: explicitType ?? TransactionType.expense,
          amountPaisa: debit,
        );
      }
      return (
        type: explicitType ?? TransactionType.income,
        amountPaisa: credit,
      );
    }

    final rawAmount = (_cellAt(row, mapping.amountCol) ?? '').trim();
    if (rawAmount.isEmpty || _isEmptyPlaceholder(rawAmount)) {
      errors.add('Row $rowNum: missing amount');
      return null;
    }

    final signedPaisa = _parseMoneyToPaisa(rawAmount);
    if (signedPaisa == null) {
      errors.add('Row $rowNum: invalid amount "$rawAmount"');
      return null;
    }
    if (signedPaisa == 0) {
      errors.add('Row $rowNum: amount must be non-zero');
      return null;
    }

    final type = explicitType ??
        (signedPaisa < 0 ? TransactionType.expense : TransactionType.income);
    return (type: type, amountPaisa: signedPaisa.abs());
  }

  static bool _looksLikeHeaderRow(List<String> row) {
    if (row.isEmpty) return true;
    var hasHeaderKeyword = false;
    var hasDateValue = false;
    var hasNumericValue = false;

    for (final raw in row) {
      final cell = raw.trim();
      if (cell.isEmpty) continue;
      final lower = cell.toLowerCase();
      if (_isKnownHeader(lower)) {
        hasHeaderKeyword = true;
      }
      if (_parseDate(cell) != null) {
        hasDateValue = true;
      }
      if (_parseMoneyToPaisa(cell) != null) {
        hasNumericValue = true;
      }
    }

    if (hasHeaderKeyword) return true;
    if (hasDateValue && hasNumericValue) return false;
    return true;
  }

  static bool _isKnownHeader(String lower) {
    return lower.contains('date') ||
        lower.contains('description') ||
        lower.contains('particular') ||
        lower.contains('narration') ||
        lower.contains('merchant') ||
        lower.contains('debit') ||
        lower.contains('withdraw') ||
        lower.contains('credit') ||
        lower.contains('deposit') ||
        lower.contains('amount') ||
        lower.contains('balance') ||
        lower == 'type' ||
        lower.contains('txn type') ||
        lower.contains('transaction type') ||
        lower.contains('category');
  }

  static CsvColumnMapping _suggestMapping(
    List<String> headers, {
    required bool hasHeader,
  }) {
    int? dateCol;
    int? descriptionCol;
    int? debitCol;
    int? creditCol;
    int? amountCol;
    int? typeCol;
    int? categoryCol;

    for (var i = 0; i < headers.length; i++) {
      final h = headers[i].trim().toLowerCase();
      if (h.isEmpty) continue;

      if (h.contains('date')) {
        final isPrimaryDate = h == 'date' ||
            h.contains('txn date') ||
            h.contains('transaction date') ||
            h.contains('trans date') ||
            h.contains('posting date');
        if (dateCol == null || isPrimaryDate) {
          dateCol = i;
        }
        continue;
      }

      if (debitCol == null &&
          (h.contains('debit') ||
              h.contains('withdraw') ||
              h == 'dr' ||
              h == 'dr.' ||
              h.startsWith('dr ') ||
              h.endsWith(' dr'))) {
        debitCol = i;
        continue;
      }

      if (creditCol == null &&
          (h.contains('credit') ||
              h.contains('deposit') ||
              h == 'cr' ||
              h == 'cr.' ||
              h.startsWith('cr ') ||
              h.endsWith(' cr'))) {
        creditCol = i;
        continue;
      }

      if (amountCol == null &&
          !h.contains('balance') &&
          (h.contains('amount') || h == 'amt' || h == 'taka' || h == 'bdt')) {
        amountCol = i;
        continue;
      }

      if (descriptionCol == null &&
          (h.contains('description') ||
              h.contains('particular') ||
              h.contains('narration') ||
              h.contains('merchant') ||
              h.contains('detail') ||
              h.contains('remark') ||
              h.contains('memo'))) {
        descriptionCol = i;
        continue;
      }

      if (typeCol == null &&
          (h == 'type' ||
              h.contains('txn type') ||
              h.contains('transaction type') ||
              h.contains('dr/cr') ||
              h.contains('cr/dr') ||
              h == 'drcr')) {
        typeCol = i;
        continue;
      }

      if (categoryCol == null && (h.contains('category') || h == 'cat')) {
        categoryCol = i;
        continue;
      }
    }

    final resolvedDateCol = dateCol ?? 0;
    final resolvedAmountCol =
        amountCol ?? debitCol ?? creditCol ?? (headers.length > 1 ? 1 : 0);

    return CsvColumnMapping(
      dateCol: resolvedDateCol,
      amountCol: resolvedAmountCol,
      debitCol: debitCol,
      creditCol: creditCol,
      descriptionCol: descriptionCol,
      typeCol: typeCol,
      categoryCol: categoryCol,
      hasHeader: hasHeader,
    );
  }

  static String? _cellAt(List<String> row, int? col) {
    if (col == null || col < 0 || col >= row.length) return null;
    return row[col];
  }

  static bool _isEmptyPlaceholder(String raw) {
    final lower = raw.trim().toLowerCase();
    return lower.isEmpty ||
        lower == '-' ||
        lower == '--' ||
        lower == '—' ||
        lower == 'n/a' ||
        lower == 'nil' ||
        lower == 'null';
  }

  static String _normalizeDigits(String input) {
    const banglaZero = 0x09E6;
    const banglaNine = 0x09EF;
    final buffer = StringBuffer();
    for (final unit in input.codeUnits) {
      if (unit >= banglaZero && unit <= banglaNine) {
        buffer.writeCharCode(0x30 + (unit - banglaZero));
      } else {
        buffer.writeCharCode(unit);
      }
    }
    return buffer.toString();
  }

  static DateTime? _parseDate(String raw) {
    final cleaned = _normalizeDigits(raw.trim());
    if (cleaned.isEmpty) return null;

    // 1. yyyy-MM-dd or yyyy/MM/dd (with optional time)
    final isoMatch = _isoDateRe.firstMatch(cleaned);
    if (isoMatch != null) {
      final year = int.tryParse(isoMatch.group(1)!);
      final month = int.tryParse(isoMatch.group(2)!);
      final day = int.tryParse(isoMatch.group(3)!);
      return _validatedUtcDate(year, month, day);
    }

    // 2. dd/MM/yyyy, dd-MM-yyyy, or MM/dd/yyyy (unambiguous US fallback)
    final numericMatch = _slashOrDashDateRe.firstMatch(cleaned);
    if (numericMatch != null) {
      final first = int.tryParse(numericMatch.group(1)!);
      final second = int.tryParse(numericMatch.group(3)!);
      final rawYear = int.tryParse(numericMatch.group(4)!);
      if (first == null || second == null || rawYear == null) return null;
      final year = rawYear < 100 ? 2000 + rawYear : rawYear;

      // Bangladesh statements default to dd/MM/yyyy; fall back to MM/dd/yyyy
      // when the second component exceeds 12 and the first is a valid month.
      if (second > 12 && first >= 1 && first <= 12) {
        return _validatedUtcDate(year, first, second);
      }
      return _validatedUtcDate(year, second, first);
    }

    // 3. d MMM yyyy / dd-MMM-yyyy / d MMMM, yyyy
    final dmyMatch = _dayMonthYearRe.firstMatch(cleaned);
    if (dmyMatch != null) {
      final day = int.tryParse(dmyMatch.group(1)!);
      final month = _monthNames[dmyMatch.group(2)!.toLowerCase()];
      final rawYear = int.tryParse(dmyMatch.group(3)!);
      if (day == null || month == null || rawYear == null) return null;
      final year = rawYear < 100 ? 2000 + rawYear : rawYear;
      return _validatedUtcDate(year, month, day);
    }

    // 4. MMM d, yyyy
    final mdyMatch = _monthDayYearRe.firstMatch(cleaned);
    if (mdyMatch != null) {
      final month = _monthNames[mdyMatch.group(1)!.toLowerCase()];
      final day = int.tryParse(mdyMatch.group(2)!);
      final rawYear = int.tryParse(mdyMatch.group(3)!);
      if (day == null || month == null || rawYear == null) return null;
      final year = rawYear < 100 ? 2000 + rawYear : rawYear;
      return _validatedUtcDate(year, month, day);
    }

    return null;
  }

  static DateTime? _validatedUtcDate(int? year, int? month, int? day) {
    if (year == null || month == null || day == null) return null;
    if (year < 1900 || year > 2200) return null;
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final dt = DateTime.utc(year, month, day);
    if (dt.year != year || dt.month != month || dt.day != day) {
      return null;
    }
    return dt;
  }

  /// Parses a currency-formatted amount string into exact signed integer paisa
  /// without floating-point rounding drift.
  static int? _parseMoneyToPaisa(String raw) {
    var s = _normalizeDigits(raw.trim());
    if (s.isEmpty) return null;

    var negative = false;
    if (s.startsWith('(') && s.endsWith(')')) {
      negative = true;
      s = s.substring(1, s.length - 1).trim();
    }

    // Remove currency symbols/codes before checking signs so "৳ -500" or "-৳500"
    // both parse cleanly.
    s = s.replaceAll(_currencyPrefixOrSuffixRe, '').trim();

    if (s.startsWith('-')) {
      negative = true;
      s = s.substring(1).trim();
    } else if (s.startsWith('+')) {
      s = s.substring(1).trim();
    } else if (s.endsWith('-')) {
      negative = true;
      s = s.substring(0, s.length - 1).trim();
    }

    // Strip thousands separators and internal whitespace.
    s = s.replaceAll(',', '').replaceAll(RegExp(r'\s+'), '');

    if (!_numericMoneyRe.hasMatch(s)) return null;

    final parts = s.split('.');
    final whole = int.tryParse(parts[0]);
    if (whole == null) return null;

    var fracPaisa = 0;
    if (parts.length == 2) {
      final frac = parts[1];
      if (frac.length == 1) {
        fracPaisa = int.parse(frac) * 10;
      } else if (frac.length == 2) {
        fracPaisa = int.parse(frac);
      } else {
        final firstTwo = int.parse(frac.substring(0, 2));
        final thirdDigit = int.parse(frac[2]);
        fracPaisa = firstTwo + (thirdDigit >= 5 ? 1 : 0);
      }
    }

    final totalPaisa = whole * 100 + fracPaisa;
    return negative ? -totalPaisa : totalPaisa;
  }

  static TransactionType? _parseType(String raw) {
    final normalized = raw.trim().toLowerCase();
    if (normalized.isEmpty) return null;

    for (final t in TransactionType.values) {
      if (t.name.toLowerCase() == normalized) {
        return t;
      }
    }
    if (_expenseTypes.contains(normalized)) {
      return TransactionType.expense;
    }
    if (_incomeTypes.contains(normalized)) {
      return TransactionType.income;
    }
    if (normalized.contains('transfer')) {
      return TransactionType.transfer;
    }
    return null;
  }
}
