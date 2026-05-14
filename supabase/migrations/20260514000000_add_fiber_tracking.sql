alter table public.meals
add column if not exists fiber_grams numeric not null default 0;

alter table public.nutrition_goals
add column if not exists fiber_grams numeric not null default 0;

update public.nutrition_goals
set fiber_grams = greatest(14::numeric, round((calories::numeric * 14) / 1000))
where fiber_grams = 0;
