/// A versioned row used by the sync merge. The DTO is what the Excel
/// reader produces and what the sync layer compares.
///
/// Positional constructor so tests can subclass with `super.id, …`.
class VersionedRow {
  const VersionedRow(this.id, this.updatedAt, this.deleted);

  final String id;
  final DateTime updatedAt;
  final bool deleted;
}

/// Pure sync merge algorithm. Implemented and tested in Phase 1 even
/// though it's only wired up in Phase 4 — keeping it pure means the
/// conflict resolution is unit-testable.
///
/// Rule: newest updatedAt wins. Deletions are tombstones (a deleted row
/// never resurrects unless the remote says so with a newer updatedAt).
class SyncMerger {
  const SyncMerger();

  /// Merge two collections of rows by id. Returns the merged set.
  List<T> merge<T extends VersionedRow>(
    Iterable<T> local,
    Iterable<T> remote,
  ) {
    final byId = <String, T>{};
    for (final l in local) {
      byId[l.id] = l;
    }
    for (final r in remote) {
      final existing = byId[r.id];
      if (existing == null) {
        byId[r.id] = r;
        continue;
      }
      // Newest updatedAt wins.
      if (!r.updatedAt.isBefore(existing.updatedAt)) {
        byId[r.id] = r;
      }
    }
    return byId.values.toList();
  }

  /// Whether the merge produced a conflict (same id, different updatedAt
  /// on both sides — whichever wins, the other side "lost").
  int conflictCount<T extends VersionedRow>(
    Iterable<T> local,
    Iterable<T> remote,
  ) {
    final localById = {for (final l in local) l.id: l};
    var conflicts = 0;
    for (final r in remote) {
      final l = localById[r.id];
      if (l != null && !l.updatedAt.isAtSameMomentAs(r.updatedAt)) {
        conflicts++;
      }
    }
    return conflicts;
  }

  /// Returns items from [merged] that still need applying to [baseline].
  ///
  /// An item is included when it is missing from [baseline], is strictly newer,
  /// or has an equal `updatedAt` but different content. The equal-timestamp
  /// content check makes two devices converge instead of remaining diverged
  /// when both wrote in the same millisecond.
  List<T> diffToApply<T extends VersionedRow>(
    Iterable<T> baseline,
    Iterable<T> merged, {
    bool Function(T a, T b)? sameContent,
  }) {
    final baseById = <String, T>{for (final b in baseline) b.id: b};
    return merged.where((m) {
      final existing = baseById[m.id];
      if (existing == null) return true;
      if (m.updatedAt.isAfter(existing.updatedAt)) return true;
      if (!m.updatedAt.isAtSameMomentAs(existing.updatedAt)) return false;
      if (sameContent != null) return !sameContent(existing, m);
      return m.deleted != existing.deleted || m != existing;
    }).toList();
  }

  /// Selects the local rows that must participate in an incremental sync.
  ///
  /// A row is retained when it exists remotely (so remote updates and
  /// two-sided conflicts are merged), was locally queued as dirty, or was
  /// touched at/after [since]. Unchanged local-only rows are omitted so they
  /// are never re-pushed on every incremental round.
  List<T> selectIncrementalLocalCandidates<T extends VersionedRow>({
    required Iterable<T> local,
    required Iterable<T> remote,
    required Set<String> dirtyLocalIds,
    required DateTime since,
  }) {
    final remoteById = <String, T>{for (final r in remote) r.id: r};
    final sinceUtc = since.toUtc();
    return local.where((row) {
      if (remoteById.containsKey(row.id)) return true;
      if (dirtyLocalIds.contains(row.id)) return true;
      return !row.updatedAt.toUtc().isBefore(sinceUtc);
    }).toList();
  }
}

/// Result of a sync round, for the Sync log screen.
class SyncRoundResult {
  const SyncRoundResult({
    required this.rowsPushed,
    required this.rowsPulled,
    required this.conflicts,
    required this.ok,
    this.message,
  });

  final int rowsPushed;
  final int rowsPulled;
  final int conflicts;
  final bool ok;
  final String? message;
}
