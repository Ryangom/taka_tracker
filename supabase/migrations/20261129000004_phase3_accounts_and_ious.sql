-- Taka Tracker Phase 3 Account Hardening + Pabo/Dibo (IOUs) Ledger.
-- All money is BIGINT PAISA (1 BDT = 100 paisa).

-- 1. Account archiving, net-worth inclusion, and data-integrity CHECK constraints
alter table public.accounts
  add column if not exists is_archived boolean not null default false,
  add column if not exists include_in_net_worth boolean not null default true;

do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'accounts_name_not_blank_chk'
  ) then
    alter table public.accounts
      add constraint accounts_name_not_blank_chk check (length(trim(name)) > 0);
  end if;

  if not exists (
    select 1 from pg_constraint where conname = 'accounts_credit_limit_positive_chk'
  ) then
    alter table public.accounts
      add constraint accounts_credit_limit_positive_chk
      check (credit_limit is null or credit_limit > 0);
  end if;

  if not exists (
    select 1 from pg_constraint where conname = 'accounts_billing_day_range_chk'
  ) then
    alter table public.accounts
      add constraint accounts_billing_day_range_chk
      check (billing_day is null or billing_day between 1 and 31);
  end if;

  if not exists (
    select 1 from pg_constraint where conname = 'accounts_due_day_range_chk'
  ) then
    alter table public.accounts
      add constraint accounts_due_day_range_chk
      check (due_day is null or due_day between 1 and 31);
  end if;
end $$;

-- 2. UUID account references on transactions & recurring_rules (dual-written)
alter table public.transactions
  add column if not exists account_from_id text,
  add column if not exists account_to_id text;

alter table public.recurring_rules
  add column if not exists account_from_id text;

-- 3. Pabo / Dibo (Informal Lending & Borrowing Ledger)
create table if not exists public.ious (
  user_id uuid not null references auth.users(id) on delete cascade,
  id text not null,
  direction text not null check (direction in ('pabo', 'dibo')),
  person_name text not null check (length(trim(person_name)) > 0),
  amount bigint not null check (amount > 0),
  given_date timestamptz not null,
  due_date timestamptz,
  is_paid boolean not null default false,
  paid_date timestamptz,
  notes text,
  updated_at timestamptz not null default now(),
  deleted boolean not null default false,
  primary key (user_id, id)
);

create index if not exists ious_user_updated_idx
  on public.ious (user_id, updated_at desc);
create index if not exists ious_user_open_idx
  on public.ious (user_id, is_paid, given_date desc);

alter table public.ious enable row level security;

do $$
begin
  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'ious' and policyname = 'ious_select_own'
  ) then
    create policy "ious_select_own" on public.ious
      for select to authenticated using ((select auth.uid()) = user_id);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'ious' and policyname = 'ious_insert_own'
  ) then
    create policy "ious_insert_own" on public.ious
      for insert to authenticated with check ((select auth.uid()) = user_id);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'ious' and policyname = 'ious_update_own'
  ) then
    create policy "ious_update_own" on public.ious
      for update to authenticated
      using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'ious' and policyname = 'ious_delete_own'
  ) then
    create policy "ious_delete_own" on public.ious
      for delete to authenticated using ((select auth.uid()) = user_id);
  end if;
end $$;

grant select, insert, update, delete on public.ious to authenticated;
