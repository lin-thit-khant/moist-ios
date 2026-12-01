-- A Project may carry one category tag, shown on its card.
-- Existing owner-only Project policies decide who may set it.

alter table public.projects
add column category text
check (category in (
    'software', 'design', 'writing', 'art', 'music',
    'craft', 'making', 'research', 'food_garden', 'other'
));

notify pgrst, 'reload schema';
