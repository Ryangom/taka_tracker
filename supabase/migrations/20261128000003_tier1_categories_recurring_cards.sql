-- Taka Tracker Tier 1: credit-card fields on accounts, plus categories and
-- recurring_rules tables. All money is BIGINT PAISA (1 BDT = 100 paisa).

-- 1. Credit-card columns on accounts
alter table public.accounts
  add column if not exists credit_limit bigint,
  add column if not exists billing_day integer,
  add column if not exists due_day integer;

-- 2. Categories
create table if not exists public.categories (
  user_id uuid not null references auth.users(id) on delete cascade,
  id text not null,
  name text not null,
  kind text not null check (kind in ('expense', 'income', 'both')),
  icon_key text not null default 'other',
  color_value bigint not null default 0,
  sort_order integer not null default 0,
  is_system boolean not null default false,
  updated_at timestamptz not null default now(),
  deleted boolean not null default false,
  primary key (user_id, id)
);

create index if not exists categories_user_updated_idx
  on public.categories (user_id, updated_at desc);

alter table public.categories enable row level security;

create policy "categories_select_own" on public.categories
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "categories_insert_own" on public.categories
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "categories_update_own" on public.categories
  for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "categories_delete_own" on public.categories
  for delete to authenticated using ((select auth.uid()) = user_id);

grant select, insert, update, delete on public.categories to authenticated;

-- 3. Recurring rules
create table if not exists public.recurring_rules (
  user_id uuid not null references auth.users(id) on delete cascade,
  id text not null,
  title text not null,
  type text not null check (type in ('expense', 'income')),
  category text not null,
  account_from text not null,
  amount bigint not null check (amount > 0),
  frequency text not null check (frequency in ('weekly', 'monthly', 'yearly')),
  day_of_month integer,
  next_due_date timestamptz not null,
  auto_log boolean not null default false,
  notes text,
  updated_at timestamptz not null default now(),
  deleted boolean not null default false,
  primary key (user_id, id)
);

create index if not exists recurring_rules_user_updated_idx
  on public.recurring_rules (user_id, updated_at desc);
create index if not exists recurring_rules_user_due_idx
  on public.recurring_rules (user_id, next_due_date asc);

alter table public.recurring_rules enable row level security;

create policy "recurring_rules_select_own" on public.recurring_rules
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "recurring_rules_insert_own" on public.recurring_rules
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "recurring_rules_update_own" on public.recurring_rules
  for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "recurring_rules_delete_own" on public.recurring_rules
  for delete to authenticated using ((select auth.uid()) = user_id);

grant select, insert, update, delete on public.recurring_rules to authenticated;