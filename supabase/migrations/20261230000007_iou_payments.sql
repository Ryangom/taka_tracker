-- Taka Tracker Partial Payments for Pabo / Dibo (IOUs) + RLS policies.
-- All money is BIGINT PAISA (1 BDT = 100 paisa).

create table if not exists public.iou_payments (
  user_id uuid not null references auth.users(id) on delete cascade,
  id text not null,
  iou_id text not null,
  amount bigint not null check (amount > 0),
  paid_date timestamptz not null,
  notes text,
  updated_at timestamptz not null default now(),
  deleted boolean not null default false,
  primary key (user_id, id)
);

create index if not exists iou_payments_user_updated_idx
  on public.iou_payments (user_id, updated_at desc);
create index if not exists iou_payments_user_iou_idx
  on public.iou_payments (user_id, iou_id, paid_date desc);

alter table public.iou_payments enable row level security;

do $$
begin
  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'iou_payments' and policyname = 'iou_payments_select_own'
  ) then
    create policy "iou_payments_select_own" on public.iou_payments
      for select to authenticated using ((select auth.uid()) = user_id);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'iou_payments' and policyname = 'iou_payments_insert_own'
  ) then
    create policy "iou_payments_insert_own" on public.iou_payments
      for insert to authenticated with check ((select auth.uid()) = user_id);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'iou_payments' and policyname = 'iou_payments_update_own'
  ) then
    create policy "iou_payments_update_own" on public.iou_payments
      for update to authenticated
      using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'iou_payments' and policyname = 'iou_payments_delete_own'
  ) then
    create policy "iou_payments_delete_own" on public.iou_payments
      for delete to authenticated using ((select auth.uid()) = user_id);
  end if;
end $$;

grant select, insert, update, delete on public.iou_payments to authenticated;
