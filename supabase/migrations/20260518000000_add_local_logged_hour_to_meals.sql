-- Add local_logged_hour column to meals table
-- Stores the local hour (0-23) when the meal was logged for timezone-aware categorization

ALTER TABLE public.meals
  ADD COLUMN IF NOT EXISTS local_logged_hour INTEGER;

ALTER TABLE public.meals
  ADD CONSTRAINT meals_local_logged_hour_check
  CHECK (local_logged_hour IS NULL OR (local_logged_hour >= 0 AND local_logged_hour < 24));

COMMENT ON COLUMN public.meals.local_logged_hour IS 'Local hour (0-23) when meal was logged, for timezone-aware categorization into Breakfast/Lunch/Dinner';
