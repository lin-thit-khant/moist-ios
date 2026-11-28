-- A contributor's resent post counts once, matching
-- rawdea_hold_post.

drop function public.rawdea_hold_contribution(
    text, uuid, public.post_kind
);

create function public.rawdea_hold_contribution(
    p_content text,
    p_project_id uuid,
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
        pg_catalog.hashtextextended('post:' || v_user::text, 13506)
    );

    select h.reason into v_reason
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

    if coalesce(p_kind, 'note') = 'decision'
       or not private.rawdea_member_can_post(v_user, p_project_id) then
        raise exception 'That Project is not available'
            using errcode = '42501';
    end if;

    -- Without an id, the same pending text does not queue twice.
    select h.reason into v_reason
    from private.rawdea_held_posts h
    where p_id is null
      and h.user_id = v_user
      and h.project_id = p_project_id
      and h.content = v_content
      and h.status = 'pending';

    if v_reason is not null then
        return v_reason;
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
        coalesce(p_id, gen_random_uuid()), v_user, p_project_id,
        v_content, coalesce(p_kind, 'note'), v_reason
    );

    return v_reason;
end;
$$;

revoke execute on function
    public.rawdea_hold_contribution(text, uuid, public.post_kind, uuid)
from public, anon, authenticated;

grant execute on function
    public.rawdea_hold_contribution(text, uuid, public.post_kind, uuid)
to authenticated;

notify pgrst, 'reload schema';
