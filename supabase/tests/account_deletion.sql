-- Account deletion. LOCAL SUPABASE ONLY, rolled back.
--
--   scripts/db-scratch.sh .      (runs every SQL test in a throwaway database)

begin;

-- 1 former moderator, 2 reporter and subject, 3 with a photo,
-- 4 suspended, 5 active moderator.
insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
select format('00%sde1e-0000-4000-8000-000000000001', lpad(n::text, 2, '0'))::uuid,
       '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       format('user%s@deletetest.invalid', n), now(), now()
from generate_series(1, 5) n;

create function pg_temp.uid(n int) returns uuid language sql as $$
    select format('00%sde1e-0000-4000-8000-000000000001', lpad(n::text, 2, '0'))::uuid
$$;

create function pg_temp.check_that(ok boolean, what text) returns void language plpgsql as $$
begin
    if ok is not true then raise exception 'FAILED: %', what; end if;
end $$;

create function pg_temp.refused(statement text, expected text) returns void language plpgsql as $$
begin
    execute statement;
    raise exception 'FAILED: not refused: %', statement;
exception when others then
    if sqlerrm like 'FAILED:%' or position(expected in sqlerrm) = 0 then
        raise exception 'FAILED: % gave %', statement, sqlerrm;
    end if;
end $$;

create function pg_temp.act_as(n int) returns void language sql as $$
    select set_config('request.jwt.claims',
        json_build_object('sub', pg_temp.uid(n), 'role', 'authenticated')::text, true);
$$;

grant execute on all functions in schema pg_temp to authenticated, anon;

insert into private.rawdea_moderators (user_id, is_active)
values (pg_temp.uid(1), false), (pg_temp.uid(5), true);

-- One revoked enforcement by the former moderator.
insert into public.content_reports
    (id, reporter_id, target_type, target_id, subject_user_id, reason)
values ('000dde1e-0000-4000-8000-0000000000aa', pg_temp.uid(3), 'account',
        pg_temp.uid(2), pg_temp.uid(2), 'spam');

insert into private.moderation_enforcements
    (target_type, target_id, source_report_id, moderator_id,
     revoked_at, revoked_by, revocation_note)
values ('account', pg_temp.uid(2), '000dde1e-0000-4000-8000-0000000000aa',
        pg_temp.uid(1), now(), pg_temp.uid(1), 'Revoked in a test');

-- An active suspension on user 4.
insert into public.content_reports
    (id, reporter_id, target_type, target_id, subject_user_id, reason)
values ('000dde1e-0000-4000-8000-0000000000bb', pg_temp.uid(2), 'account',
        pg_temp.uid(4), pg_temp.uid(4), 'spam');

insert into private.moderation_enforcements
    (target_type, target_id, source_report_id, moderator_id)
values ('account', pg_temp.uid(4), '000dde1e-0000-4000-8000-0000000000bb',
        pg_temp.uid(5));

-- A row only: no file is stored, and the transaction rolls back.
insert into storage.objects (bucket_id, name)
values ('avatars', pg_temp.uid(3)::text || '/avatar.jpg');

-- WHO MAY CALL -----------------------------------------------------------

set local role anon;
select pg_temp.refused($q$select public.rawdea_delete_my_account('DELETE')$q$, 'permission denied');

set local role authenticated;
select pg_temp.act_as(3);
select pg_temp.refused($q$select public.rawdea_delete_my_account('delete')$q$, 'Confirmation is required');
select pg_temp.refused('select * from private.rawdea_blocked_signups', 'permission denied');

select pg_temp.act_as(5);
select pg_temp.refused($q$select public.rawdea_delete_my_account('DELETE')$q$, 'Remove moderator access');

-- PHOTO FIRST ------------------------------------------------------------

select pg_temp.act_as(3);
select pg_temp.refused($q$select public.rawdea_delete_my_account('DELETE')$q$, 'Remove the profile photo');

-- FORMER MODERATOR -------------------------------------------------------

select pg_temp.act_as(1);
select public.rawdea_delete_my_account('DELETE');

reset role;
select pg_temp.check_that(
    not exists (select 1 from auth.users where id = pg_temp.uid(1))
    and not exists (select 1 from public.profiles where id = pg_temp.uid(1)),
    'former moderator is deleted');
select pg_temp.check_that(
    (select moderator_id = pg_temp.uid(1) and revoked_by = pg_temp.uid(1)
     from private.moderation_enforcements where target_id = pg_temp.uid(2)),
    'the audit record is kept');
select pg_temp.check_that(
    (select count(*) = 0 from private.rawdea_blocked_signups
     where email_hash = private.rawdea_email_hash('user1@deletetest.invalid')),
    'an account in good standing may sign up again');

-- SUSPENDED --------------------------------------------------------------

set local role authenticated;
select pg_temp.act_as(4);
select public.rawdea_delete_my_account('DELETE');

reset role;
select pg_temp.check_that(
    not exists (select 1 from auth.users where id = pg_temp.uid(4)),
    'a suspended account can still be deleted');
select pg_temp.check_that(
    exists (select 1 from public.content_reports where subject_user_id = pg_temp.uid(4)),
    'reports are kept');

create function pg_temp.sign_up(address text) returns text language sql as $$
    select format($q$insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
        values (gen_random_uuid(), '00000000-0000-0000-0000-000000000000',
                'authenticated', 'authenticated', %L, now(), now())$q$, address)
$$;

select pg_temp.refused(pg_temp.sign_up('user4@deletetest.invalid'), 'cannot be used');
select pg_temp.refused(pg_temp.sign_up(' USER4@DeleteTest.invalid '), 'cannot be used');
select pg_temp.refused(
    format('update auth.users set email = %L where id = %L',
           'user4@deletetest.invalid', pg_temp.uid(2)),
    'cannot be used');

-- Other changes to an account are unaffected.
update auth.users set email = email, updated_at = now() where id = pg_temp.uid(2);

\echo 'account deletion: all checks passed'
rollback;
