-- Profile photos and suspension. LOCAL SUPABASE ONLY.
-- Everything runs in one transaction and is rolled back.
--
--   docker exec -i supabase_db_Moist psql -U postgres -v ON_ERROR_STOP=1 -q < supabase/tests/avatars.sql

begin;

-- 1 account under test, 2 moderator.
create function pg_temp.uid(n int) returns uuid language sql immutable as $$
    select ('0000' || lpad(n::text, 2, '0') || 'aa-0000-4000-8000-000000000000')::uuid;
$$;

insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
select pg_temp.uid(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       n || '@avatartest.invalid', now(), now()
from generate_series(1, 2) n;

insert into private.rawdea_moderators (user_id) values (pg_temp.uid(2));

create function pg_temp.check_that(ok boolean, what text) returns void language plpgsql as $$
begin
    if ok is not true then raise exception 'FAILED: %', what; end if;
end $$;

-- Whether row level security lets the signed-in account run a write.
create function pg_temp.writes(sql text) returns boolean language plpgsql as $$
declare n int;
begin
    execute sql;
    get diagnostics n = row_count;
    return n > 0;
exception when insufficient_privilege then
    return false;
end $$;

create function pg_temp.upload() returns text language sql as $$
    select format('insert into storage.objects (bucket_id, name) values (''avatars'', %L)',
                  pg_temp.uid(1) || '/avatar.jpg');
$$;

create function pg_temp.replace() returns text language sql as $$
    select format('update storage.objects set updated_at = now() where bucket_id = ''avatars'' and name = %L',
                  pg_temp.uid(1) || '/avatar.jpg');
$$;

grant execute on all functions in schema pg_temp to authenticated;

select set_config('request.jwt.claims',
    json_build_object('sub', pg_temp.uid(1), 'role', 'authenticated')::text, true);

set local role authenticated;
select pg_temp.check_that(pg_temp.writes(pg_temp.upload()), 'an active account uploads');
select pg_temp.check_that(pg_temp.writes(pg_temp.replace()), 'an active account replaces');

reset role;
insert into public.content_reports (id, reporter_id, target_type, target_id, subject_user_id, reason)
values ('0000aaa2-0000-4000-8000-000000000001', pg_temp.uid(2), 'account', pg_temp.uid(1), pg_temp.uid(1), 'spam');
insert into private.moderation_enforcements (target_type, target_id, source_report_id, moderator_id)
values ('account', pg_temp.uid(1), '0000aaa2-0000-4000-8000-000000000001', pg_temp.uid(2));

set local role authenticated;
select pg_temp.check_that(not pg_temp.writes(pg_temp.replace()), 'a suspended account cannot replace');

-- With the file gone, a new upload is refused too. Deleting rows
-- directly is a test-only step; the app goes through the Storage API.
reset role;
set local storage.allow_delete_query = 'true';
delete from storage.objects where bucket_id = 'avatars' and name like pg_temp.uid(1) || '/%';
set local role authenticated;
select pg_temp.check_that(not pg_temp.writes(pg_temp.upload()), 'a suspended account cannot upload');

rollback;

select 'avatars: passed';
