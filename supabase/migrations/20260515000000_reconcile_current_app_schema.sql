create extension if not exists pgcrypto with schema extensions;

create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text,
  phone text,
  display_name text,
  gender text,
  activity_level text,
  age integer,
  weight_lbs integer,
  goal_weight_lbs integer,
  weekly_weight_change_rate numeric,
  height_feet integer,
  height_inches integer,
  units_preference text,
  healthkit_enabled boolean,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.profiles
  add column if not exists email text,
  add column if not exists phone text,
  add column if not exists display_name text,
  add column if not exists gender text,
  add column if not exists activity_level text,
  add column if not exists age integer,
  add column if not exists weight_lbs integer,
  add column if not exists goal_weight_lbs integer,
  add column if not exists weekly_weight_change_rate numeric,
  add column if not exists height_feet integer,
  add column if not exists height_inches integer,
  add column if not exists units_preference text,
  add column if not exists healthkit_enabled boolean,
  add column if not exists created_at timestamptz not null default now(),
  add column if not exists updated_at timestamptz not null default now();

create table if not exists public.nutrition_goals (
  user_id uuid primary key references auth.users(id) on delete cascade,
  calories integer not null check (calories > 0),
  protein_grams numeric not null check (protein_grams >= 0),
  carb_grams numeric not null check (carb_grams >= 0),
  fat_grams numeric not null check (fat_grams >= 0),
  fiber_grams numeric not null default 0 check (fiber_grams >= 0),
  updated_at timestamptz not null default now()
);

alter table public.nutrition_goals
  add column if not exists calories integer not null default 2000,
  add column if not exists protein_grams numeric not null default 0,
  add column if not exists carb_grams numeric not null default 0,
  add column if not exists fat_grams numeric not null default 0,
  add column if not exists fiber_grams numeric not null default 0,
  add column if not exists updated_at timestamptz not null default now();

update public.nutrition_goals
set fiber_grams = greatest(14::numeric, round((calories::numeric * 14) / 1000))
where fiber_grams = 0;

create table if not exists public.meals (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  summary text,
  calories integer not null check (calories >= 0),
  protein_grams numeric not null check (protein_grams >= 0),
  carb_grams numeric not null check (carb_grams >= 0),
  fat_grams numeric not null check (fat_grams >= 0),
  fiber_grams numeric not null default 0 check (fiber_grams >= 0),
  detected_items text[] not null default '{}'::text[],
  thumbnail_url text,
  date date not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.meals
  add column if not exists user_id uuid references auth.users(id) on delete cascade,
  add column if not exists title text,
  add column if not exists summary text,
  add column if not exists calories integer not null default 0,
  add column if not exists protein_grams numeric not null default 0,
  add column if not exists carb_grams numeric not null default 0,
  add column if not exists fat_grams numeric not null default 0,
  add column if not exists fiber_grams numeric not null default 0,
  add column if not exists detected_items text[] not null default '{}'::text[],
  add column if not exists thumbnail_url text,
  add column if not exists date date not null default current_date,
  add column if not exists created_at timestamptz not null default now(),
  add column if not exists updated_at timestamptz not null default now();

create table if not exists public.meal_chats (
  id uuid primary key default gen_random_uuid(),
  meal_id uuid not null references public.meals(id) on delete cascade,
  role text not null check (role in ('user', 'assistant')),
  content text not null,
  created_at timestamptz not null default now()
);

alter table public.meal_chats
  add column if not exists meal_id uuid references public.meals(id) on delete cascade,
  add column if not exists role text,
  add column if not exists content text,
  add column if not exists created_at timestamptz not null default now();

create table if not exists public.weight_entries (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  weight_lbs integer not null check (weight_lbs > 0),
  date date not null,
  created_at timestamptz not null default now(),
  unique (user_id, date)
);

alter table public.weight_entries
  add column if not exists user_id uuid references auth.users(id) on delete cascade,
  add column if not exists weight_lbs integer,
  add column if not exists date date,
  add column if not exists created_at timestamptz not null default now();

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.profiles'::regclass and conname = 'profiles_gender_check'
  ) then
    alter table public.profiles
      add constraint profiles_gender_check
      check (gender is null or gender in ('male', 'female', 'other'));
  end if;

  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.profiles'::regclass and conname = 'profiles_activity_level_check'
  ) then
    alter table public.profiles
      add constraint profiles_activity_level_check
      check (
        activity_level is null
        or activity_level in ('sedentary', 'light', 'moderate', 'active', 'very_active', 'extra_active')
      );
  end if;

  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.profiles'::regclass and conname = 'profiles_units_preference_check'
  ) then
    alter table public.profiles
      add constraint profiles_units_preference_check
      check (units_preference is null or units_preference in ('imperial', 'metric'));
  end if;

  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.meal_chats'::regclass and conname = 'meal_chats_role_check'
  ) then
    alter table public.meal_chats
      add constraint meal_chats_role_check
      check (role in ('user', 'assistant'));
  end if;
end $$;

create index if not exists profiles_phone_idx
  on public.profiles (phone)
  where phone is not null;

create index if not exists meals_user_id_date_idx
  on public.meals (user_id, date desc, created_at desc);

create index if not exists meal_chats_meal_id_created_at_idx
  on public.meal_chats (meal_id, created_at asc);

create index if not exists weight_entries_user_id_date_idx
  on public.weight_entries (user_id, date desc);

drop trigger if exists set_profiles_updated_at on public.profiles;
create trigger set_profiles_updated_at
  before update on public.profiles
  for each row
  execute function public.set_updated_at();

drop trigger if exists set_nutrition_goals_updated_at on public.nutrition_goals;
create trigger set_nutrition_goals_updated_at
  before update on public.nutrition_goals
  for each row
  execute function public.set_updated_at();

drop trigger if exists set_meals_updated_at on public.meals;
create trigger set_meals_updated_at
  before update on public.meals
  for each row
  execute function public.set_updated_at();

alter table public.profiles enable row level security;
alter table public.nutrition_goals enable row level security;
alter table public.meals enable row level security;
alter table public.meal_chats enable row level security;
alter table public.weight_entries enable row level security;

drop policy if exists "Users can select their own profile" on public.profiles;
create policy "Users can select their own profile"
  on public.profiles
  for select
  to authenticated
  using ((select auth.uid()) = id);

drop policy if exists "Users can insert their own profile" on public.profiles;
create policy "Users can insert their own profile"
  on public.profiles
  for insert
  to authenticated
  with check ((select auth.uid()) = id);

drop policy if exists "Users can update their own profile" on public.profiles;
create policy "Users can update their own profile"
  on public.profiles
  for update
  to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

drop policy if exists "Users can delete their own profile" on public.profiles;
create policy "Users can delete their own profile"
  on public.profiles
  for delete
  to authenticated
  using ((select auth.uid()) = id);

drop policy if exists "Users can select their own nutrition goals" on public.nutrition_goals;
create policy "Users can select their own nutrition goals"
  on public.nutrition_goals
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "Users can insert their own nutrition goals" on public.nutrition_goals;
create policy "Users can insert their own nutrition goals"
  on public.nutrition_goals
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "Users can update their own nutrition goals" on public.nutrition_goals;
create policy "Users can update their own nutrition goals"
  on public.nutrition_goals
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "Users can delete their own nutrition goals" on public.nutrition_goals;
create policy "Users can delete their own nutrition goals"
  on public.nutrition_goals
  for delete
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "Users can select their own meals" on public.meals;
create policy "Users can select their own meals"
  on public.meals
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "Users can insert their own meals" on public.meals;
create policy "Users can insert their own meals"
  on public.meals
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "Users can update their own meals" on public.meals;
create policy "Users can update their own meals"
  on public.meals
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "Users can delete their own meals" on public.meals;
create policy "Users can delete their own meals"
  on public.meals
  for delete
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "Users can select chats for their meals" on public.meal_chats;
create policy "Users can select chats for their meals"
  on public.meal_chats
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.meals
      where meals.id = meal_chats.meal_id
        and meals.user_id = (select auth.uid())
    )
  );

drop policy if exists "Users can insert chats for their meals" on public.meal_chats;
create policy "Users can insert chats for their meals"
  on public.meal_chats
  for insert
  to authenticated
  with check (
    exists (
      select 1
      from public.meals
      where meals.id = meal_chats.meal_id
        and meals.user_id = (select auth.uid())
    )
  );

drop policy if exists "Users can update chats for their meals" on public.meal_chats;
create policy "Users can update chats for their meals"
  on public.meal_chats
  for update
  to authenticated
  using (
    exists (
      select 1
      from public.meals
      where meals.id = meal_chats.meal_id
        and meals.user_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1
      from public.meals
      where meals.id = meal_chats.meal_id
        and meals.user_id = (select auth.uid())
    )
  );

drop policy if exists "Users can delete chats for their meals" on public.meal_chats;
create policy "Users can delete chats for their meals"
  on public.meal_chats
  for delete
  to authenticated
  using (
    exists (
      select 1
      from public.meals
      where meals.id = meal_chats.meal_id
        and meals.user_id = (select auth.uid())
    )
  );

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

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('meal_photos', 'meal_photos', false, 10485760, array['image/jpeg', 'image/png', 'image/heic', 'image/heif'])
on conflict (id) do update
set
  name = excluded.name,
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Users can read their own meal photos" on storage.objects;
create policy "Users can read their own meal photos"
  on storage.objects
  for select
  to authenticated
  using (
    bucket_id = 'meal_photos'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists "Users can upload their own meal photos" on storage.objects;
create policy "Users can upload their own meal photos"
  on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id = 'meal_photos'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists "Users can update their own meal photos" on storage.objects;
create policy "Users can update their own meal photos"
  on storage.objects
  for update
  to authenticated
  using (
    bucket_id = 'meal_photos'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  )
  with check (
    bucket_id = 'meal_photos'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists "Users can delete their own meal photos" on storage.objects;
create policy "Users can delete their own meal photos"
  on storage.objects
  for delete
  to authenticated
  using (
    bucket_id = 'meal_photos'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

grant usage on schema public to anon, authenticated;
grant select, insert, update, delete on table
  public.profiles,
  public.nutrition_goals,
  public.meals,
  public.meal_chats,
  public.weight_entries
to authenticated;

select pg_notify('pgrst', 'reload schema');
