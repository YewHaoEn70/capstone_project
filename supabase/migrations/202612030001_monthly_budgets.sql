create table public.monthly_budgets (
  user_id uuid not null references auth.users(id) on delete cascade,
  month date not null check (extract(day from month) = 1),
  income bigint not null check (income >= 0),
  savings bigint not null check (savings >= 0),
  limits jsonb not null check (jsonb_typeof(limits) = 'object'),
  primary key (user_id, month)
);
alter table public.monthly_budgets enable row level security;
create policy own_monthly_budget on public.monthly_budgets
  for all to authenticated using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
grant select, insert, update on public.monthly_budgets to authenticated;
