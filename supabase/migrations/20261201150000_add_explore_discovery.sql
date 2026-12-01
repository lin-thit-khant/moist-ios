-- RAWDEA Explore: posts waiting for a reply, recently active
-- Projects, and no default Projects in Project search.
--
-- SECURITY INVOKER throughout, so existing table permissions and
-- RLS (blocks, moderation, hidden and archived content) still apply.
-- Held posts are not in public.posts, so they never appear.
-- Existing indexes cover these: posts_created_id_idx,
-- post_comments_post_created_idx and posts_project_created_at_idx.

-- Other people's posts with fewer than two replies, newest first.
-- Posts the database wrote for a stage change are left out.
create or replace function public.rawdea_posts_waiting_for_reply(
    page_size integer default 5
)
returns table (id uuid)
language sql
stable
security invoker
set search_path = ''
as $$
    select p.id
    from public.posts p
    join public.projects pr on pr.id = p.project_id
    where p.user_id <> (select auth.uid())
      and p.is_hidden = false
      and p.owner_hidden = false
      and pr.is_hidden = false
      and pr.is_archived = false
      and (
          select count(*)
          from (
              select 1
              from public.post_comments c
              where c.post_id = p.id
              limit 2
          ) replies
      ) < 2
      and not exists (
          select 1
          from public.project_stage_events e
          where e.post_id = p.id
            and e.auto_post
      )
    order by p.created_at desc, p.id desc
    limit least(greatest(coalesce(page_size, 5), 1), 50);
$$;

-- Other people's Projects the viewer does not follow, ordered by
-- their newest visible post.
-- shortcut: one index lookup per visible Project. Store the newest
-- post time on projects when there are many thousands of them.
create or replace function public.rawdea_active_projects(
    stage_filter text default null,
    page_size integer default 10
)
returns table (id uuid)
language sql
stable
security invoker
set search_path = ''
as $$
    select pr.id
    from public.projects pr
    cross join lateral (
        select p.created_at
        from public.posts p
        where p.project_id = pr.id
          and p.is_hidden = false
          and p.owner_hidden = false
        order by p.created_at desc
        limit 1
    ) latest
    where pr.is_hidden = false
      and pr.is_archived = false
      and pr.is_default = false
      and pr.user_id <> (select auth.uid())
      and not exists (
          select 1
          from public.project_follows f
          where f.project_id = pr.id
            and f.follower_id = (select auth.uid())
      )
      and (stage_filter is null or pr.stage::text = stage_filter)
    order by latest.created_at desc, pr.id desc
    limit least(greatest(coalesce(page_size, 10), 1), 50);
$$;

-- As before, without each account's default Project.
create or replace function public.rawdea_search_projects(
    search_term text,
    page_size integer default 21,
    page_offset integer default 0
)
returns table (id uuid)
language sql
stable
security invoker
set search_path = ''
as $$
    select p.id
    from public.projects p
    where char_length(btrim(search_term)) >= 2
      and p.is_hidden = false
      and p.is_archived = false
      and p.is_default = false
      and strpos(
          lower(p.name),
          lower(btrim(search_term))
      ) > 0
    order by
        p.created_at desc,
        p.id desc
    limit least(greatest(coalesce(page_size, 21), 1), 50)
    offset greatest(coalesce(page_offset, 0), 0);
$$;

revoke execute on function
    public.rawdea_posts_waiting_for_reply(integer),
    public.rawdea_active_projects(text, integer)
from public, anon, authenticated;

grant execute on function
    public.rawdea_posts_waiting_for_reply(integer),
    public.rawdea_active_projects(text, integer)
to authenticated;

notify pgrst, 'reload schema';
