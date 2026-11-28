import '../../domain/entities/entities.dart';

/// Builds the seed snapshot from the user's INOUT.txt (22 Nov 2026).
/// Pure and reusable: tests use this to construct the canonical seed,
/// and the seed-DAO layer mirrors these values into drift.
class SeedData {
  const SeedData._();

  static DateTime get trackingStart => DateTime.utc(2026, 11, 22);
  static DateTime get firstMonthShown => DateTime.utc(2026, 11, 1);

  static List<AccountView> accounts() => const [
        AccountView(
          id: 'seed-cash',
          name: 'Cash',
          type: AccountType.cash,
          openingBalance: 2900000,
        ),
        AccountView(
          id: 'seed-bank',
          name: 'Bank Account',
          type: AccountType.bank,
          openingBalance: 0,
        ),
        AccountView(
          id: 'seed-bkash',
          name: 'bKash Wallet',
          type: AccountType.mobileWallet,
          openingBalance: 0,
        ),
        AccountView(
          id: 'seed-dbbl',
          name: 'DBBL Gold',
          type: AccountType.creditCard,
          openingBalance: -1821200,
          creditLimit: 10000000, // ৳1,00,000
          billingDay: 1,
          dueDay: 15,
        ),
      ];

  static List<LoanView> loans() => [
        LoanView(
          id: 'seed-meghna',
          name: 'Meghna',
          monthlyEmi: 800000,
          firstDueDate: DateTime.utc(2026, 12, 8), // 8 Dec 2026
          installmentsRemainingAtStart: 12,
        ),
        LoanView(
          id: 'seed-bkash',
          name: 'bKash',
          monthlyEmi: 492000,
          firstDueDate: DateTime.utc(2026, 12, 2), // 2 Dec 2026
          installmentsRemainingAtStart: 3,
        ),
      ];

  static List<SavingsGoalView> savingsGoals() => [
        SavingsGoalView(
          id: 'seed-emergency',
          name: 'Emergency Fund',
          target: 10000000,
          openingSaved: 0,
          targetDate: DateTime.utc(2027, 11, 30),
        ),
      ];

  static List<BudgetLineView> budgetLines() => const [
        BudgetLineView(
            id: 'seed-b-food', category: 'Food & Groceries', monthlyBudget: 800000,),
        BudgetLineView(
            id: 'seed-b-transport', category: 'Transport', monthlyBudget: 300000,),
        BudgetLineView(
            id: 'seed-b-rent', category: 'Rent & Utilities', monthlyBudget: 500000,),
        BudgetLineView(
            id: 'seed-b-mobile', category: 'Mobile & Internet', monthlyBudget: 100000,),
        BudgetLineView(
            id: 'seed-b-health', category: 'Health', monthlyBudget: 150000,),
        BudgetLineView(
            id: 'seed-b-edu', category: 'Education', monthlyBudget: 200000,),
        BudgetLineView(
            id: 'seed-b-shop', category: 'Shopping', monthlyBudget: 200000,),
        BudgetLineView(
            id: 'seed-b-fun', category: 'Entertainment', monthlyBudget: 150000,),
        BudgetLineView(
            id: 'seed-b-gifts', category: 'Family & Gifts', monthlyBudget: 200000,),
        BudgetLineView(
            id: 'seed-b-bills', category: 'Bills & Fees', monthlyBudget: 100000,),
        BudgetLineView(
            id: 'seed-b-other', category: 'Other', monthlyBudget: 150000,),
      ];

  static const List<String> categories = [
    'Salary', 'Business', 'Freelance', 'Gift Received', 'Other Income',
    'Food & Groceries', 'Transport', 'Rent & Utilities', 'Mobile & Internet',
    'Health', 'Education', 'Shopping', 'Entertainment', 'Family & Gifts',
    'Bills & Fees', 'EMI / Loan', 'Credit Card Payment', 'Savings',
    'Transfer', 'Other',
  ];
}
