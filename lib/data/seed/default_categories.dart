import '../../domain/entities/entities.dart';

/// A single default category definition used to seed the Categories table.
class DefaultCategory {
  const DefaultCategory({
    required this.name,
    required this.kind,
    required this.iconKey,
    required this.colorValue,
    required this.sortOrder,
  });

  final String name;
  final CategoryKind kind;
  final String iconKey;
  final int colorValue;
  final int sortOrder;
}

/// The canonical 20 starter BDT categories (5 income, 13 expense, 2 both).
/// `colorValue` values come from the shared brand palette; `iconKey` values
/// map to `CategoryIconCatalog`.
const List<DefaultCategory> defaultCategories = [
  // Income
  DefaultCategory(name: 'Salary', kind: CategoryKind.income, iconKey: 'salary', colorValue: 0xFF1E8E5A, sortOrder: 0),
  DefaultCategory(name: 'Business', kind: CategoryKind.income, iconKey: 'business', colorValue: 0xFF1E8E5A, sortOrder: 1),
  DefaultCategory(name: 'Freelance', kind: CategoryKind.income, iconKey: 'freelance', colorValue: 0xFF0F8B8D, sortOrder: 2),
  DefaultCategory(name: 'Gift Received', kind: CategoryKind.income, iconKey: 'gift', colorValue: 0xFF8E44AD, sortOrder: 3),
  DefaultCategory(name: 'Other Income', kind: CategoryKind.income, iconKey: 'other', colorValue: 0xFF0F8B8D, sortOrder: 4),
  // Expense
  DefaultCategory(name: 'Food & Groceries', kind: CategoryKind.expense, iconKey: 'food', colorValue: 0xFF1E8E5A, sortOrder: 5),
  DefaultCategory(name: 'Transport', kind: CategoryKind.expense, iconKey: 'transport', colorValue: 0xFF12263F, sortOrder: 6),
  DefaultCategory(name: 'Rent & Utilities', kind: CategoryKind.expense, iconKey: 'rent', colorValue: 0xFFC0392B, sortOrder: 7),
  DefaultCategory(name: 'Mobile & Internet', kind: CategoryKind.expense, iconKey: 'mobile', colorValue: 0xFF0F8B8D, sortOrder: 8),
  DefaultCategory(name: 'Health', kind: CategoryKind.expense, iconKey: 'health', colorValue: 0xFFC0392B, sortOrder: 9),
  DefaultCategory(name: 'Education', kind: CategoryKind.expense, iconKey: 'education', colorValue: 0xFF12263F, sortOrder: 10),
  DefaultCategory(name: 'Shopping', kind: CategoryKind.expense, iconKey: 'shopping', colorValue: 0xFF8E44AD, sortOrder: 11),
  DefaultCategory(name: 'Entertainment', kind: CategoryKind.expense, iconKey: 'entertainment', colorValue: 0xFFD98E04, sortOrder: 12),
  DefaultCategory(name: 'Family & Gifts', kind: CategoryKind.expense, iconKey: 'family', colorValue: 0xFF8E44AD, sortOrder: 13),
  DefaultCategory(name: 'Bills & Fees', kind: CategoryKind.expense, iconKey: 'bills', colorValue: 0xFFD98E04, sortOrder: 14),
  DefaultCategory(name: 'EMI / Loan', kind: CategoryKind.expense, iconKey: 'emi', colorValue: 0xFFD98E04, sortOrder: 15),
  DefaultCategory(name: 'Credit Card Payment', kind: CategoryKind.expense, iconKey: 'emi', colorValue: 0xFFC0392B, sortOrder: 16),
  DefaultCategory(name: 'Other', kind: CategoryKind.expense, iconKey: 'other', colorValue: 0xFF6B7280, sortOrder: 17),
  // Both
  DefaultCategory(name: 'Savings', kind: CategoryKind.both, iconKey: 'savings', colorValue: 0xFF0F8B8D, sortOrder: 18),
  DefaultCategory(name: 'Transfer', kind: CategoryKind.both, iconKey: 'transfer', colorValue: 0xFF0F8B8D, sortOrder: 19),
];