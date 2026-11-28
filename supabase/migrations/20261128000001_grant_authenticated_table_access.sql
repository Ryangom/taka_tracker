-- Expose public tables to authenticated users (RLS enforces per-user isolation)
grant select, insert, update, delete on table public.profiles to authenticated;
grant select, insert, update, delete on table public.accounts to authenticated;
grant select, insert, update, delete on table public.transactions to authenticated;
grant select, insert, update, delete on table public.loans to authenticated;
grant select, insert, update, delete on table public.savings_goals to authenticated;
grant select, insert, update, delete on table public.budget_lines to authenticated;
grant select, insert, update, delete on table public.user_settings to authenticated;
