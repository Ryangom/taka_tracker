-- Add hands-off balance reconciliation transaction types.
-- `balanceAdjustmentIn` / `balanceAdjustmentOut` adjust an account balance
-- without counting as income or expense. Idempotent: the prior CHECK is
-- dropped by name (if present) before the expanded one is added.
alter table public.transactions
  drop constraint if exists transactions_type_check;

alter table public.transactions
  add constraint transactions_type_check
  check (type in (
    'income',
    'expense',
    'debtPayment',
    'transfer',
    'savingsDeposit',
    'savingsWithdrawal',
    'balanceAdjustmentIn',
    'balanceAdjustmentOut'
  ));
