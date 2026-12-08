-- Taka Tracker Personal To-Do Tasks table + RLS policies.

create table if not exists public.todo_tasks (
  user_id uuid not null references auth.users(id) on delete cascade,
  id text not null,
  title text not null check (length(trim(title)) > 0),
  notes text,
  due_date timestamptz,
  due_time_minutes integer check (due_time_minutes is null or due_time_minutes between 0 and 1439),
  priority text not null default 'medium' check (priority in ('low', 'medium', 'high')),
  is_done boolean not null default false,
  completed_at timestamptz,
  sort_order integer not null default 0,
  updated_at timestamptz not null default now(),
  deleted boolean not null default false,
  primary key (user_id, id)
);

create index if not exists todo_tasks_user_updated_idx
  on public.todo_tasks (user_id, updated_at desc);
create index if not exists todo_tasks_user_done_idx
  on public.todo_tasks (user_id, is_done, due_date);

alter table public.todo_tasks enable row level security;

do $$
begin
  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'todo_tasks' and policyname = 'todo_tasks_select_own'
  ) then
    create policy "todo_tasks_select_own" on public.todo_tasks
      for select to authenticated using ((select auth.uid()) = user_id);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'todo_tasks' and policyname = 'todo_tasks_insert_own'
  ) then
    create policy "todo_tasks_insert_own" on public.todo_tasks
      for insert to authenticated with check ((select auth.uid()) = user_id);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'todo_tasks' and policyname = 'todo_tasks_update_own'
  ) then
    create policy "todo_tasks_update_own" on public.todo_tasks
      for update to authenticated
      using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'todo_tasks' and policyname = 'todo_tasks_delete_own'
  ) then
    create policy "todo_tasks_delete_own" on public.todo_tasks
      for delete to authenticated using ((select auth.uid()) = user_id);
  end if;
end $$;

grant select, insert, update, delete on public.todo_tasks to authenticated;
