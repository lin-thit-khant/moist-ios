-- Every stage change is a post, so it can be boosted, discussed,
-- saved, reported and moderated like any other.

-- ==========================================
-- 1. WHICH POSTS THE DATABASE WROTE
-- ==========================================

alter table public.project_stage_events
add column auto_post boolean not null default false;

-- ==========================================
-- 2. FILTER: SKIP ONLY THE DATABASE'S OWN POST
-- ==========================================

create or replace function private.rawdea_filter_post_trigger()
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

        -- A stage change's post: fixed text written by the stage
        -- trigger. It is not held and does not use up the posting
        -- limit. A client insert runs at depth 1, so it cannot
        -- reach this.
        if pg_trigger_depth() > 1
           and coalesce(
               current_setting('rawdea.stage_auto_post', true), ''
           ) = 'on' then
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
-- 3. A POST FOR EACH CHANGE
-- ==========================================

create function private.rawdea_stage_post_text(
    p_stage public.project_stage
)
returns text
language sql
immutable
set search_path = ''
as $$
    select 'Moved to ' || case p_stage
        when 'early' then 'Early'
        when 'in_progress' then 'In progress'
        when 'shipped' then 'Shipped'
    end;
$$;

create or replace function private.rawdea_record_stage_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_post_id uuid :=
        nullif(current_setting('rawdea.stage_post_id', true), '')::uuid;
    v_auto boolean := false;
begin
    if coalesce(current_setting('rawdea.undo_cycle', true), '') = 'on' then
        return new;
    end if;

    if v_post_id is not null and not exists (
        select 1
        from public.posts p
        where p.id = v_post_id
          and p.project_id = new.id
          and p.user_id = new.user_id
    ) then
        raise exception 'The post does not belong to this Project';
    end if;

    -- A new cycle is announced by its opening note instead.
    if v_post_id is null
       and coalesce(
           current_setting('rawdea.starts_cycle', true), ''
       ) <> 'on' then
        perform set_config('rawdea.stage_auto_post', 'on', true);

        insert into public.posts (user_id, project_id, content, kind)
        values (
            new.user_id,
            new.id,
            private.rawdea_stage_post_text(new.stage),
            'progress'
        )
        returning id into v_post_id;

        perform set_config('rawdea.stage_auto_post', '', true);
        v_auto := true;
    end if;

    insert into public.project_stage_events (
        project_id, from_stage, to_stage, post_id, auto_post
    )
    values (new.id, old.stage, new.stage, v_post_id, v_auto);

    return new;
end;
$$;

create function private.rawdea_link_opening_post()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
    update public.project_stage_events
    set post_id = new.opening_post_id
    where project_id = new.project_id
      and cycle = new.cycle
      and starts_cycle
      and post_id is null;

    return new;
end;
$$;

create trigger rawdea_link_opening_post
after update of opening_post_id on public.project_cycles
for each row
when (new.opening_post_id is not null)
execute function private.rawdea_link_opening_post();

revoke execute on function
    private.rawdea_stage_post_text(public.project_stage),
    private.rawdea_link_opening_post()
from public, anon, authenticated;

-- ==========================================
-- 4. EARLIER CHANGES
-- ==========================================

update public.project_stage_events e
set post_id = c.opening_post_id
from public.project_cycles c
where e.starts_cycle
  and e.post_id is null
  and c.project_id = e.project_id
  and c.cycle = e.cycle;

-- These posts keep the date and cycle of their change.
alter table public.posts disable trigger rawdea_stamp_post_cycle;

do $$
declare
    v_event record;
    v_post uuid;
begin
    for v_event in
        select e.id, e.project_id, e.to_stage, e.created_at, e.cycle,
               p.user_id
        from public.project_stage_events e
        join public.projects p on p.id = e.project_id
        where e.post_id is null
          and not e.starts_cycle
    loop
        insert into public.posts (
            user_id, project_id, content, kind, created_at, cycle
        )
        values (
            v_event.user_id,
            v_event.project_id,
            private.rawdea_stage_post_text(v_event.to_stage),
            'progress',
            v_event.created_at,
            v_event.cycle
        )
        returning id into v_post;

        update public.project_stage_events
        set post_id = v_post, auto_post = true
        where id = v_event.id;
    end loop;
end;
$$;

-- The deferred ownership check must run before the table changes.
set constraints all immediate;

alter table public.posts enable trigger rawdea_stamp_post_cycle;

notify pgrst, 'reload schema';
