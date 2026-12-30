import 'package:drift/drift.dart';

/// All money amounts are stored as INTEGER PAISA (1 BDT = 100 paisa).
/// This avoids floating-point errors entirely. Display layer divides by 100.

/// Mirror of the workbook "Transactions" sheet.
class Transactions extends Table {
  TextColumn get id => text()(); // UUID v4
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  DateTimeColumn get date => dateTime()();
  TextColumn get type => text()(); // TransactionType.name
  TextColumn get category => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get accountFrom => text()(); // account name
  IntColumn get amount => integer()(); // paisa, always > 0
  TextColumn get accountTo => text().nullable()(); // transfers only
  TextColumn get accountFromId => text().nullable()(); // UUID ref to Accounts.id
  TextColumn get accountToId => text().nullable()(); // UUID ref (transfers only)
  TextColumn get linkedTo => text().nullable()(); // loan or savings goal name
  TextColumn get notes => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Accounts extends Table {
  TextColumn get id => text()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  TextColumn get name => text()();
  TextColumn get type => text()(); // AccountType.name
  IntColumn get openingBalance => integer()(); // paisa (credit card owed = negative)
  TextColumn get notes => text().nullable()();

  // Credit-card specific (nullable; only meaningful for creditCard accounts).
  IntColumn get creditLimit => integer().nullable()(); // paisa
  IntColumn get billingDay => integer().nullable()(); // 1–31
  IntColumn get dueDay => integer().nullable()(); // 1–31

  // Phase 3 account lifecycle controls.
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  BoolColumn get includeInNetWorth =>
      boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Custom & system categories with icon/color for consistent rendering.
class Categories extends Table {
  TextColumn get id => text()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  TextColumn get name => text()();
  TextColumn get kind => text()(); // 'expense' | 'income' | 'both'
  TextColumn get iconKey => text()();
  IntColumn get colorValue => integer()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  BoolColumn get isSystem => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Recurring bills & salary rules.
class RecurringRules extends Table {
  TextColumn get id => text()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  TextColumn get title => text()();
  TextColumn get type => text()(); // 'expense' | 'income'
  TextColumn get category => text()();
  TextColumn get accountFrom => text()();
  TextColumn get accountFromId => text().nullable()();
  IntColumn get amount => integer()(); // paisa
  TextColumn get frequency => text()(); // 'weekly' | 'monthly' | 'yearly'
  IntColumn get dayOfMonth => integer().nullable()(); // 1–31
  DateTimeColumn get nextDueDate => dateTime()();
  BoolColumn get autoLog => boolean().withDefault(const Constant(false))();
  TextColumn get notes => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Loans extends Table {
  TextColumn get id => text()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  TextColumn get name => text()();
  TextColumn get type => text()(); // 'EMI' | 'Loan'
  IntColumn get monthlyEmi => integer()(); // paisa
  DateTimeColumn get firstDueDate => dateTime()(); // next due at tracking start
  IntColumn get installmentsRemainingAtStart => integer()();
  TextColumn get notes => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class SavingsGoals extends Table {
  TextColumn get id => text()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  TextColumn get name => text()();
  IntColumn get target => integer()(); // paisa
  IntColumn get openingSaved => integer().withDefault(const Constant(0))();
  DateTimeColumn get targetDate => dateTime()();
  TextColumn get notes => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class BudgetLines extends Table {
  TextColumn get id => text()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  TextColumn get category => text()();
  IntColumn get monthlyBudget => integer()(); // paisa

  @override
  Set<Column> get primaryKey => {id};
}

class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  DateTimeColumn get updatedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {key};
}

/// Informal Lending & Borrowing Ledger ("Pabo / Dibo" IOUs).
class Ious extends Table {
  TextColumn get id => text()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  TextColumn get direction => text()(); // 'pabo' (owed to me) | 'dibo' (I owe)
  TextColumn get personName => text()();
  IntColumn get amount => integer()(); // paisa, always > 0
  DateTimeColumn get givenDate => dateTime()();
  DateTimeColumn get dueDate => dateTime().nullable()();
  BoolColumn get isPaid => boolean().withDefault(const Constant(false))();
  DateTimeColumn get paidDate => dateTime().nullable()();
  TextColumn get notes => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Partial payments / installments recorded against an [Ious] entry.
/// Uses a logical foreign key (iouId) rather than a strict SQL FK so
/// out-of-order LWW cloud sync can upsert rows safely.
class IouPayments extends Table {
  TextColumn get id => text()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  TextColumn get iouId => text()();
  IntColumn get amount => integer()(); // paisa, always > 0
  DateTimeColumn get paidDate => dateTime()();
  TextColumn get notes => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Personal task list / time-based planning ("To-Do").
///
/// Tasks are independent of money: completing one never touches accounts,
/// budgets, or reports. [dueDate] and [dueTimeMinutes] drive the Today /
/// Upcoming / Overdue sections and reminders.
class TodoTasks extends Table {
  TextColumn get id => text()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  TextColumn get title => text()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get dueDate => dateTime().nullable()();
  IntColumn get dueTimeMinutes => integer().nullable()(); // 0–1439 (minute of day)
  TextColumn get priority => text().withDefault(const Constant('medium'))();
  BoolColumn get isDone => boolean().withDefault(const Constant(false))();
  DateTimeColumn get completedAt => dateTime().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Outbox for sync (Phase 4). Each row = one local change pending push.
class SyncOutbox extends Table {
  IntColumn get id => integer().autoIncrement()();
  DateTimeColumn get queuedAt => dateTime()();
  TextColumn get entity => text()(); // 'transaction' | 'account' | ...
  TextColumn get entityId => text()();
}

/// Sync log for the Sync log screen.
class SyncLogs extends Table {
  IntColumn get id => integer().autoIncrement()();
  DateTimeColumn get at => dateTime()();
  TextColumn get result => text()(); // 'ok' | 'conflict' | 'error'
  IntColumn get rowsPushed => integer().withDefault(const Constant(0))();
  IntColumn get rowsPulled => integer().withDefault(const Constant(0))();
  IntColumn get conflicts => integer().withDefault(const Constant(0))();
  TextColumn get message => text().nullable()();
}

/// Local-only inbox of parsed bank/wallet SMS alerts. `fingerprint` (SHA-256)
/// is the primary key, so a rescan can never insert the same alert twice.
/// Not synced to Supabase (raw SMS bodies stay on the device).
class SmsMessages extends Table {
  TextColumn get fingerprint => text()();
  TextColumn get source => text()(); // SmsSource.name
  TextColumn get sender => text().withDefault(const Constant(''))();
  TextColumn get direction => text().nullable()(); // credit | debit | null
  IntColumn get amount => integer()(); // paisa
  IntColumn get fee => integer().withDefault(const Constant(0))(); // paisa
  IntColumn get balance => integer().nullable()(); // paisa
  TextColumn get counterparty => text().nullable()();
  TextColumn get trxId => text().nullable()();
  TextColumn get label => text().withDefault(const Constant(''))();
  TextColumn get rawBody => text()();
  DateTimeColumn get occurredAt => dateTime()();
  RealColumn get confidence => real()();
  TextColumn get status => text()(); // pending | accepted | rejected
  TextColumn get transactionId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {fingerprint};
}