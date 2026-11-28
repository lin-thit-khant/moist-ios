-- RAWDEA hold for review, hardening:
-- a decision must match what the moderator loaded, a suspended
-- author's post cannot be approved, and resending is harmless.

-- ==========================================
-- 1. POSTS TRIGGER
-- ==========================================

create or replace function
private.rawdea_filter_post_trigger()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_reason text;
begin

    if tg_op = 'INSERT' then

        perform private.rawdea_assert_publication(
            'post',
            new.content
        );

        -- Trusted server writes carry no user.
        if (select auth.uid()) is null then
            return new;
        end if;

        -- A moderator is publishing exactly what was held.
        if exists (
            select 1
            from private.rawdea_held_posts h
            where h.id = new.id
              and h.user_id = new.user_id
              and h.content = new.content
              and h.status = 'approved'
              and h.published_at is null
        ) then
            return new;
        end if;

        -- A resend of something that already arrived, such as after
        -- a lost connection. Raising keeps it from counting twice.
        if exists (
            select 1
            from public.posts p
            where p.id = new.id
              and p.user_id = new.user_id
        ) then
            raise exception using
                errcode = 'P0001',
                message = 'RAWDEA_ALREADY_POSTED';
        end if;

        select h.reason
        into v_reason
        from private.rawdea_held_posts h
        where h.id = new.id
          and h.user_id = new.user_id
          and h.content = new.content;

        if v_reason is not null then
            raise exception using
                errcode = 'P0001',
                message = 'RAWDEA_FILTER_HELD:' || v_reason;
        end if;

        perform private.rawdea_count_post(new.user_id);

        v_reason := private.rawdea_hold_reason(
            new.user_id,
            new.content
        );

        if v_reason is not null then
            raise exception using
                errcode = 'P0001',
                message = 'RAWDEA_FILTER_HELD:' || v_reason;
        end if;

        return new;
    end if;

    if new.content is distinct from old.content

       or (
           old.is_hidden = true
           and new.is_hidden = false
       )

       or new.project_id
          is distinct from old.project_id then

        perform private.rawdea_assert_publication(
            'post',
            new.content
        );

    end if;

    -- Editing must not be a way around the check.
    if new.content is distinct from old.content
       and (select auth.uid()) is not null then

        v_reason := private.rawdea_hold_reason(
            new.user_id,
            new.content
        );

        if v_reason is not null then
            raise exception using
                errcode = 'P0001',
                message = 'RAWDEA_FILTER_HELD_EDIT:' || v_reason;
        end if;

    end if;

    return new;

end;
$$;

-- ==========================================
-- 2. HOLD, WITH A CLIENT SUBMISSION ID
-- ==========================================

drop function public.rawdea_hold_post(text, uuid, public.post_kind);

create function public.rawdea_hold_post(
    p_content text,
    p_project_id uuid default null,
    p_kind public.post_kind default 'note',
    p_id uuid default null
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_user uuid := (select auth.uid());
    v_content text := btrim(coalesce(p_content, ''), E' \t\r\n');
    v_reason text;
begin
    if v_user is null
       or not private.rawdea_account_active(v_user) then
        raise exception 'Posting is not available'
            using errcode = '42501';
    end if;

    -- Sends from one account wait their turn, so a resend sees
    -- the first one.
    perform pg_catalog.pg_advisory_xact_lock(
        pg_catalog.hashtextextended(
            'post:' || v_user::text,
            13506
        )
    );

    select h.reason
    into v_reason
    from private.rawdea_held_posts h
    where h.id = p_id
      and h.user_id = v_user
      and h.content = v_content;

    if v_reason is not null then
        return v_reason;
    end if;

    if exists (select 1 from public.posts p where p.id = p_id) then
        raise exception using
            errcode = 'P0001',
            message = 'RAWDEA_ALREADY_POSTED';
    end if;

    if p_project_id is not null
       and not exists (
           select 1
           from public.projects p
           where p.id = p_project_id
             and p.user_id = v_user
       ) then
        raise exception 'That Project is not available'
            using errcode = '42501';
    end if;

    perform private.rawdea_assert_publication('post', v_content);
    perform private.rawdea_count_post(v_user);

    v_reason := private.rawdea_hold_reason(v_user, v_content);

    if v_reason is null then
        raise exception 'This post does not need a check';
    end if;

    insert into private.rawdea_held_posts (
        id, user_id, project_id, content, kind, reason
    )
    values (
        coalesce(p_id, gen_random_uuid()), v_user, p_project_id, v_content,
        coalesce(p_kind, 'note'), v_reason
    );

    return v_reason;
end;
$$;

-- ==========================================
-- 3. DECIDE WHAT WAS LOADED
-- ==========================================

drop function public.rawdea_moderation_decide_held(uuid, boolean);

create function public.rawdea_moderation_decide_held(
    p_id uuid,
    p_approve boolean,
    p_appealed boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_moderator uuid := (select auth.uid());
    v_held private.rawdea_held_posts%rowtype;
begin
    if not public.rawdea_is_moderator() then
        raise exception 'Moderator access required'
            using errcode = '42501';
    end if;

    if p_approve is null or p_appealed is null then
        raise exception 'Invalid decision';
    end if;

    select *
    into v_held
    from private.rawdea_held_posts h
    where h.id = p_id
    for update;

    if not found or v_held.status <> 'pending' then
        raise exception using
            errcode = 'P0001',
            message = 'RAWDEA_HELD_CHANGED: already been decided';
    end if;

    -- The moderator must have seen the round they are deciding.
    if (v_held.appealed_at is not null) <> p_appealed then
        raise exception using
            errcode = 'P0001',
            message = 'RAWDEA_HELD_CHANGED: appealed since loaded';
    end if;

    if p_approve
       and not private.rawdea_account_active(v_held.user_id) then
        raise exception using
            errcode = 'P0001',
            message = 'RAWDEA_HELD_AUTHOR_SUSPENDED';
    end if;

    update private.rawdea_held_posts
    set status = case when p_approve then 'approved' else 'removed' end,
        decided_by = v_moderator,
        decided_at = clock_timestamp(),
        seen_at = null
    where id = p_id;

    if p_approve then
        -- A missing Project falls back to the author's default one.
        insert into public.posts (
            id, user_id, content, project_id, kind
        )
        values (
            v_held.id, v_held.user_id, v_held.content,
            v_held.project_id, v_held.kind
        );

        update private.rawdea_held_posts
        set published_at = clock_timestamp()
        where id = p_id;
    end if;

    insert into private.rawdea_held_post_events (
        held_id, actor_id, action
    )
    values (
        p_id, v_moderator,
        case when p_approve then 'approve' else 'remove' end
    );
end;
$$;

-- ==========================================
-- 4. EXECUTION PRIVILEGES
-- ==========================================

revoke execute on function
    public.rawdea_hold_post(text, uuid, public.post_kind, uuid),
    public.rawdea_moderation_decide_held(uuid, boolean, boolean)
from public, anon, authenticated;

grant execute on function
    public.rawdea_hold_post(text, uuid, public.post_kind, uuid),
    public.rawdea_moderation_decide_held(uuid, boolean, boolean)
to authenticated;

notify pgrst, 'reload schema';
