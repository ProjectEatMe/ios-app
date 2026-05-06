create table if not exists public.weight_entries (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  weight_lbs integer not null check (weight_lbs > 0),
  date date not null,
  created_at timestamptz not null default now(),
  unique (user_id, date)
);

create index if not exists weight_entries_user_id_date_idx
  on public.weight_entries (user_id, date desc);

alter table public.weight_entries enable row level security;

drop policy if exists "Users can select their own weight entries" on public.weight_entries;
create policy "Users can select their own weight entries"
  on public.weight_entries
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "Users can insert their own weight entries" on public.weight_entries;
create policy "Users can insert their own weight entries"
  on public.weight_entries
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "Users can update their own weight entries" on public.weight_entries;
create policy "Users can update their own weight entries"
  on public.weight_entries
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "Users can delete their own weight entries" on public.weight_entries;
create policy "Users can delete their own weight entries"
  on public.weight_entries
  for delete
  to authenticated
  using ((select auth.uid()) = user_id);
