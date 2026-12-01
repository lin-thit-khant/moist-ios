-- Stage changes are posts. LOCAL SUPABASE ONLY, rolled back.
--
--   docker exec -i supabase_db_Moist psql -U postgres -v ON_ERROR_STOP=1 -q < supabase/tests/stage_posts.sql

begin;

insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
values ('000001dd-0000-4000-8000-000000000001', '00000000-0000-0000-0000-000000000000',
        'authenticated', 'authenticated', 'owner@stagetest.invalid', now(), now());

insert into public.projects (id, user_id, name)
values ('0000ddd1-0000-4000-8000-000000000001', '000001dd-0000-4000-8000-000000000001', 'Stage test');

create function pg_temp.check_that(ok boolean, what text) returns void language plpgsql as $$
begin
    if ok is not true then raise exception 'FAILED: %', what; end if;
end $$;

select set_config('request.jwt.claims',
    '{"sub":"000001dd-0000-4000-8000-000000000001","role":"authenticated"}', true);
set local role authenticated;

-- A new account may post 3 times an hour. Five stage changes still work.
select public.rawdea_set_project_stage('0000ddd1-0000-4000-8000-000000000001', s::public.project_stage)
from unnest(array['in_progress', 'early', 'in_progress', 'early', 'shipped']) s;

select pg_temp.check_that(
    (select count(*) = 5 and bool_and(e.auto_post and p.kind = 'progress'
            and p.content like 'Moved to %' and p.user_id = '000001dd-0000-4000-8000-000000000001')
     from public.project_stage_events e join public.posts p on p.id = e.post_id
     where e.project_id = '0000ddd1-0000-4000-8000-000000000001'),
    'each change has its own post');

insert into public.post_likes (post_id, user_id)
select post_id, '000001dd-0000-4000-8000-000000000001'
from public.project_stage_events
where project_id = '0000ddd1-0000-4000-8000-000000000001' limit 1;

-- The flag alone does not let a client skip the posting limit.
select set_config('rawdea.stage_auto_post', 'on', true);
do $$
begin
    for i in 1..4 loop
        insert into public.posts (user_id, project_id, content, kind)
        values ('000001dd-0000-4000-8000-000000000001',
                '0000ddd1-0000-4000-8000-000000000001', 'client post ' || i, 'note');
    end loop;
    raise exception 'FAILED: a client skipped the posting limit';
exception when others then
    if sqlerrm like 'FAILED:%' then raise; end if;
end $$;
select set_config('rawdea.stage_auto_post', '', true);

-- A new cycle is announced by its opening note, with no extra post.
select public.rawdea_start_cycle('0000ddd1-0000-4000-8000-000000000001', 'Round two begins', 'Two', 'early');

select pg_temp.check_that(
    (select not e.auto_post and p.content = 'Round two begins'
     from public.project_stage_events e join public.posts p on p.id = e.post_id
     where e.project_id = '0000ddd1-0000-4000-8000-000000000001' and e.starts_cycle),
    'cycle start links the opening note');

select public.rawdea_undo_cycle('0000ddd1-0000-4000-8000-000000000001');

select pg_temp.check_that(
    (select count(*) = 5 from public.posts
     where project_id = '0000ddd1-0000-4000-8000-000000000001'),
    'undo removes the opening note only');

-- A note becomes the change's own post, with no automatic one.
select public.rawdea_set_project_stage(
    '0000ddd1-0000-4000-8000-000000000001', 'early', null, '  Back to sketching  ');

select pg_temp.check_that(
    (select count(*) = 6 from public.posts
     where project_id = '0000ddd1-0000-4000-8000-000000000001')
    and exists (
        select 1 from public.project_stage_events e join public.posts p on p.id = e.post_id
        where e.project_id = '0000ddd1-0000-4000-8000-000000000001'
          and not e.auto_post and p.content = 'Back to sketching' and p.kind = 'progress'),
    'the note is the one post for its change');

-- A note for the current stage posts nothing.
select public.rawdea_set_project_stage(
    '0000ddd1-0000-4000-8000-000000000001', 'early', null, 'Still sketching');

select pg_temp.check_that(
    (select count(*) = 6 from public.posts
     where project_id = '0000ddd1-0000-4000-8000-000000000001'),
    'no change, no post');

-- A note that needs a check leaves the stage alone.
do $$
begin
    perform public.rawdea_set_project_stage(
        '0000ddd1-0000-4000-8000-000000000001', 'shipped', null,
        'See https://a.example and https://b.example');
    raise exception 'FAILED: a held note changed the stage';
exception when others then
    if sqlerrm like 'FAILED:%' then raise; end if;
    if sqlerrm not like 'RAWDEA_FILTER_HELD%' then raise; end if;
end $$;

select pg_temp.check_that(
    (select stage = 'early' from public.projects
     where id = '0000ddd1-0000-4000-8000-000000000001'),
    'the stage did not change');

rollback;
