import '../entities/entities.dart';

/// Aggregated summary for a single person across open Pabo/Dibo entries.
class PersonIouSummary {
  const PersonIouSummary({
    required this.personName,
    required this.openPabo,
    required this.openDibo,
    required this.openCount,
    required this.paidCount,
  });

  final String personName;
  final int openPabo; // paisa owed to me
  final int openDibo; // paisa I owe
  final int openCount;
  final int paidCount;

  /// Positive = they owe me overall; negative = I owe them overall.
  int get net => openPabo - openDibo;
}

/// Pure calculator for the Pabo / Dibo (informal lending & borrowing) ledger.
class IouCalculator {
  const IouCalculator();

  /// Total unpaid remaining amount owed TO the user ("Pabo").
  int totalPabo(Iterable<IouView> ious) {
    return ious
        .where((i) => !i.isPaid && i.direction == IouDirection.pabo)
        .fold(0, (sum, i) => sum + i.remainingAmount);
  }

  /// Total unpaid remaining amount the user owes ("Dibo").
  int totalDibo(Iterable<IouView> ious) {
    return ious
        .where((i) => !i.isPaid && i.direction == IouDirection.dibo)
        .fold(0, (sum, i) => sum + i.remainingAmount);
  }

  /// Net unpaid Pabo − Dibo. Positive means others owe the user more.
  int netPaboDibo(Iterable<IouView> ious) => totalPabo(ious) - totalDibo(ious);

  /// Total already-paid Pabo amount (including partial payments).
  int paidPabo(Iterable<IouView> ious) {
    return ious
        .where((i) => i.direction == IouDirection.pabo)
        .fold(0, (sum, i) => sum + i.paidAmount);
  }

  /// Total already-paid Dibo amount (including partial payments).
  int paidDibo(Iterable<IouView> ious) {
    return ious
        .where((i) => i.direction == IouDirection.dibo)
        .fold(0, (sum, i) => sum + i.paidAmount);
  }

  int openCount(Iterable<IouView> ious) => ious.where((i) => !i.isPaid).length;

  int partialCount(Iterable<IouView> ious) =>
      ious.where((i) => i.isPartiallyPaid).length;

  int paidCount(Iterable<IouView> ious) => ious.where((i) => i.isPaid).length;

  /// Unpaid IOUs whose optional [IouView.dueDate] is strictly before [today].
  List<IouView> overdue(Iterable<IouView> ious, DateTime today) {
    final todayDay = DateTime.utc(today.year, today.month, today.day);
    return ious.where((i) {
      if (i.isPaid || i.dueDate == null) return false;
      final due = i.dueDate!.toUtc();
      final dueDay = DateTime.utc(due.year, due.month, due.day);
      return dueDay.isBefore(todayDay);
    }).toList();
  }

  /// Distinct known person names (for autocomplete suggestions), sorted.
  List<String> knownPeople(Iterable<IouView> ious) {
    final byLower = <String, String>{};
    for (final i in ious) {
      final trimmed = i.personName.trim();
      if (trimmed.isEmpty) continue;
      byLower.putIfAbsent(trimmed.toLowerCase(), () => trimmed);
    }
    final list = byLower.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return list;
  }

  /// Groups entries by person (case-insensitive) for per-person totals.
  List<PersonIouSummary> personSummaries(Iterable<IouView> ious) {
    final grouped = <String, List<IouView>>{};
    final displayName = <String, String>{};
    for (final i in ious) {
      final key = i.personName.trim().toLowerCase();
      if (key.isEmpty) continue;
      displayName.putIfAbsent(key, () => i.personName.trim());
      grouped.putIfAbsent(key, () => <IouView>[]).add(i);
    }
    final summaries = <PersonIouSummary>[
      for (final entry in grouped.entries)
        PersonIouSummary(
          personName: displayName[entry.key]!,
          openPabo: totalPabo(entry.value),
          openDibo: totalDibo(entry.value),
          openCount: openCount(entry.value),
          paidCount: paidCount(entry.value),
        ),
    ];
    summaries.sort((a, b) {
      final aTotal = a.openPabo + a.openDibo;
      final bTotal = b.openPabo + b.openDibo;
      final byOpen = bTotal.compareTo(aTotal);
      if (byOpen != 0) return byOpen;
      return a.personName.toLowerCase().compareTo(b.personName.toLowerCase());
    });
    return summaries;
  }
}
