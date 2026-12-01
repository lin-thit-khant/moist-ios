-- Account deletion hardening. LOCAL ONLY until approved for hosted.

-- ==========================================
-- 1. A FORMER MODERATOR CAN BE DELETED
-- ==========================================

-- The ids stay on the enforcement as an audit record, like
-- moderation_review_events.moderator_id, which never had a key.
-- Only the moderation functions write them.
alter table private.moderation_enforcements
    drop constraint moderation_enforcements_moderator_id_fkey,
    drop constraint moderation_enforcements_revoked_by_fkey;

-- ==========================================
-- 2. SUSPENDED ACCOUNTS CANNOT START OVER
-- ==========================================

-- Only a hash of the address is kept, and only for an account that
-- was suspended when its owner deleted it. To lift one, delete its
-- row with trusted SQL.
create table private.rawdea_blocked_signups (
    email_hash text primary key,
    created_at timestamptz not null default clock_timestamp()
);

alter table private.rawdea_blocked_signups enable row level security;

revoke all on private.rawdea_blocked_signups
from public, anon, authenticated;

create function private.rawdea_email_hash(p_email text)
returns text
language sql
immutable
set search_path = ''
as $$
    select encode(
        sha256(convert_to(lower(btrim(p_email)), 'UTF8')),
        'hex'
    );
$$;

revoke execute on function private.rawdea_email_hash(text)
from public, anon, authenticated;

create function private.rawdea_refuse_blocked_signup()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
    if new.email is not null
       and (tg_op = 'INSERT' or new.email is distinct from old.email)
       and exists (
           select 1
           from private.rawdea_blocked_signups b
           where b.email_hash = private.rawdea_email_hash(new.email)
       ) then
        raise exception 'This email address cannot be used'
            using errcode = '42501';
    end if;

    return new;
end;
$$;

revoke execute on function private.rawdea_refuse_blocked_signup()
from public, anon, authenticated;

create trigger rawdea_refuse_blocked_signup
before insert or update of email
on auth.users
for each row
execute function private.rawdea_refuse_blocked_signup();

-- ==========================================
-- 3. SELF-SERVICE DELETION
-- ==========================================

-- Same checks as before, plus the two new steps. Privileges are
-- kept by "create or replace".
create or replace function
public.rawdea_delete_my_account(
    p_confirmation text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare

    v_user uuid := (select auth.uid());
    v_deleted integer;

begin

    if v_user is null then
        raise exception 'Authentication required'
            using errcode = '42501';
    end if;

    if p_confirmation is distinct from 'DELETE' then
        raise exception 'Confirmation is required';
    end if;

    -- Prevent accidental deletion of the
    -- sole active moderation administrator.
    -- Disable their moderator membership
    -- through trusted SQL first.

    if public.rawdea_is_moderator() then
        raise exception
            'Remove moderator access before deleting this account';
    end if;

    -- A photo cannot outlive its account. SQL cannot delete the
    -- file itself, so the delete-account function removes it
    -- through the Storage API before calling this.
    if exists (
        select 1
        from storage.objects o
        where o.bucket_id = 'avatars'
          and (storage.foldername(o.name))[1] = v_user::text
    ) then
        raise exception 'Remove the profile photo before deleting this account';
    end if;

    if not private.rawdea_account_active(v_user) then
        insert into private.rawdea_blocked_signups (email_hash)
        select private.rawdea_email_hash(u.email)
        from auth.users u
        where u.id = v_user
          and u.email is not null
        on conflict do nothing;
    end if;

    -- Only delete the authenticated user.
    -- Auth and profile foreign-key cascades
    -- remove associated account content.
    --
    -- Existing moderation report evidence
    -- and audit records may be retained
    -- under the app's documented policy.

    delete from auth.users
    where id = v_user;

    get diagnostics v_deleted = row_count;

    if v_deleted <> 1 then
        raise exception 'Account deletion failed';
    end if;

end;
$$;

notify pgrst, 'reload schema';
