do $$
begin
  if to_regclass('public.meals') is not null then
    alter table public.meals
      add column if not exists fiber_grams numeric not null default 0;
  end if;

  if to_regclass('public.nutrition_goals') is not null then
    alter table public.nutrition_goals
      add column if not exists fiber_grams numeric not null default 0;

    update public.nutrition_goals
    set fiber_grams = greatest(14::numeric, round((calories::numeric * 14) / 1000))
    where fiber_grams = 0;
  end if;
end $$;

select pg_notify('pgrst', 'reload schema');
