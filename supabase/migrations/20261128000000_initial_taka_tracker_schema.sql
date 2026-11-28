-- Taka Tracker: Account-based multi-user Postgres schema with RLS
-- All money amounts are stored as BIGINT PAISA (1 BDT = 100 paisa).

create schema if not exists private;

-- 1. User profiles (auto-created on auth.users insert)
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '',
  email text not null default '',
  currency text not null default 'BDT',
  number_grouping text not null default 'en_IN',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

create policy "profiles_select_own" on public.profiles
  for select to authenticated
  using ((select auth.uid()) = id);

create policy "profiles_insert_own" on public.profiles
  for insert to authenticated
  with check ((select auth.uid()) = id);

create policy "profiles_update_own" on public.profiles
  for update to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

create policy "profiles_delete_own" on public.profiles
  for delete to authenticated
  using ((select auth.uid()) = id);

-- Trigger to auto-create profile on registration
create or replace function private.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name, email)
  values (
    new.id,
    coalesce(new.raw_user_meta_data ->> 'full_name', ''),
    coalesce(new.email, '')
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

revoke all on function private.handle_new_user() from public, anon, authenticated;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function private.handle_new_user();

-- 2. Accounts
create table if not exists public.accounts (
  user_id uuid not null references auth.users(id) on delete cascade,
  id text not null,
  name text not null,
  type text not null check (type in ('cash', 'bank', 'mobileWallet', 'creditCard')),
  opening_balance bigint not null default 0,
  notes text,
  updated_at timestamptz not null default now(),
  deleted boolean not null default false,
  primary key (user_id, id)
);

create index if not exists accounts_user_updated_idx
  on public.accounts (user_id, updated_at desc);

alter table public.accounts enable row level security;

create policy "accounts_select_own" on public.accounts
  for select to authenticated
  using ((select auth.uid()) = user_id);

create policy "accounts_insert_own" on public.accounts
  for insert to authenticated
  with check ((select auth.uid()) = user_id);

create policy "accounts_update_own" on public.accounts
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "accounts_delete_own" on public.accounts
  for delete to authenticated
  using ((select auth.uid()) = user_id);

-- 3. Transactions
create table if not exists public.transactions (
  user_id uuid not null references auth.users(id) on delete cascade,
  id text not null,
  date timestamptz not null,
  type text not null check (type in ('income', 'expense', 'debtPayment', 'transfer', 'savingsDeposit', 'savingsWithdrawal')),
  category text not null,
  description text not null default '',
  account_from text not null,
  amount bigint not null check (amount > 0),
  account_to text,
  linked_to text,
  notes text,
  updated_at timestamptz not null default now(),
  deleted boolean not null default false,
  primary key (user_id, id)
);

create index if not exists transactions_user_date_idx
  on public.transactions (user_id, date desc);

create index if not exists transactions_user_updated_idx
  on public.transactions (user_id, updated_at desc);

alter table public.transactions enable row level security;

create policy "transactions_select_own" on public.transactions
  for select to authenticated
  using ((select auth.uid()) = user_id);

create policy "transactions_insert_own" on public.transactions
  for insert to authenticated
  with check ((select auth.uid()) = user_id);

create policy "transactions_update_own" on public.transactions
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "transactions_delete_own" on public.transactions
  for delete to authenticated
  using ((select auth.uid()) = user_id);

-- 4. Loans / EMIs
create table if not exists public.loans (
  user_id uuid not null references auth.users(id) on delete cascade,
  id text not null,
  name text not null,
  type text not null,
  monthly_emi bigint not null check (monthly_emi >= 0),
  first_due_date timestamptz not null,
  installments_remaining_at_start integer not null check (installments_remaining_at_start >= 0),
  notes text,
  updated_at timestamptz not null default now(),
  deleted boolean not null default false,
  primary key (user_id, id)
);

create index if not exists loans_user_updated_idx
  on public.loans (user_id, updated_at desc);

alter table public.loans enable row level security;

create policy "loans_select_own" on public.loans
  for select to authenticated
  using ((select auth.uid()) = user_id);

create policy "loans_insert_own" on public.loans
  for insert to authenticated
  with check ((select auth.uid()) = user_id);

create policy "loans_update_own" on public.loans
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "loans_delete_own" on public.loans
  for delete to authenticated
  using ((select auth.uid()) = user_id);

-- 5. Savings Goals
create table if not exists public.savings_goals (
  user_id uuid not null references auth.users(id) on delete cascade,
  id text not null,
  name text not null,
  target bigint not null check (target >= 0),
  opening_saved bigint not null default 0,
  target_date timestamptz not null,
  notes text,
  updated_at timestamptz not null default now(),
  deleted boolean not null default false,
  primary key (user_id, id)
);

create index if not exists savings_goals_user_updated_idx
  on public.savings_goals (user_id, updated_at desc);

alter table public.savings_goals enable row level security;

create policy "savings_goals_select_own" on public.savings_goals
  for select to authenticated
  using ((select auth.uid()) = user_id);

create policy "savings_goals_insert_own" on public.savings_goals
  for insert to authenticated
  with check ((select auth.uid()) = user_id);

create policy "savings_goals_update_own" on public.savings_goals
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "savings_goals_delete_own" on public.savings_goals
  for delete to authenticated
  using ((select auth.uid()) = user_id);

-- 6. Budget Lines
create table if not exists public.budget_lines (
  user_id uuid not null references auth.users(id) on delete cascade,
  id text not null,
  category text not null,
  monthly_budget bigint not null check (monthly_budget >= 0),
  updated_at timestamptz not null default now(),
  deleted boolean not null default false,
  primary key (user_id, id)
);

create index if not exists budget_lines_user_updated_idx
  on public.budget_lines (user_id, updated_at desc);

alter table public.budget_lines enable row level security;

create policy "budget_lines_select_own" on public.budget_lines
  for select to authenticated
  using ((select auth.uid()) = user_id);

create policy "budget_lines_insert_own" on public.budget_lines
  for insert to authenticated
  with check ((select auth.uid()) = user_id);

create policy "budget_lines_update_own" on public.budget_lines
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "budget_lines_delete_own" on public.budget_lines
  for delete to authenticated
  using ((select auth.uid()) = user_id);

-- 7. User Settings
create table if not exists public.user_settings (
  user_id uuid not null references auth.users(id) on delete cascade,
  key text not null,
  value text not null,
  updated_at timestamptz not null default now(),
  primary key (user_id, key)
);

alter table public.user_settings enable row level security;

create policy "user_settings_select_own" on public.user_settings
  for select to authenticated
  using ((select auth.uid()) = user_id);

create policy "user_settings_insert_own" on public.user_settings
  for insert to authenticated
  with check ((select auth.uid()) = user_id);

create policy "user_settings_update_own" on public.user_settings
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "user_settings_delete_own" on public.user_settings
  for delete to authenticated
  using ((select auth.uid()) = user_id);
