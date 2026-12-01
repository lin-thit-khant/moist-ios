-- A stage change can carry the owner's note, published as their
-- Progress post in the same transaction.

drop function public.rawdea_set_project_stage(
    uuid, public.project_stage, uuid
);

-- Security invoker: projects RLS decides who may change a stage,
-- and the note passes the same rules as any post. If it needs a
-- check, the stage does not change.
create function public.rawdea_set_project_stage(
    p_project_id uuid,
    p_stage public.project_stage,
    p_post_id uuid default null,
    p_note text default null
)
returns public.projects
language plpgsql
security invoker
set search_path = ''
as $$
declare
    v_user uuid := (select auth.uid());
    v_note text := nullif(btrim(coalesce(p_note, ''), E' \t\r\n'), '');
    v_post_id uuid := p_post_id;
    v_project public.projects;
begin
    -- A note with no change would be a stray post.
    if v_note is not null and v_post_id is null and exists (
        select 1
        from public.projects p
        where p.id = p_project_id
          and p.user_id = v_user
          and p.stage <> p_stage
    ) then
        insert into public.posts (user_id, project_id, content, kind)
        values (v_user, p_project_id, v_note, 'progress')
        returning id into v_post_id;
    end if;

    perform set_config(
        'rawdea.stage_post_id', coalesce(v_post_id::text, ''), true
    );

    update public.projects
    set stage = p_stage
    where id = p_project_id
      and user_id = v_user
    returning * into v_project;

    if not found then
        raise exception 'Project not found';
    end if;

    perform set_config('rawdea.stage_post_id', '', true);

    return v_project;
end;
$$;

revoke execute on function public.rawdea_set_project_stage(
    uuid, public.project_stage, uuid, text
) from public, anon, authenticated;

grant execute on function public.rawdea_set_project_stage(
    uuid, public.project_stage, uuid, text
) to authenticated;

notify pgrst, 'reload schema';
