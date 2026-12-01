-- ==========================================
-- 1. REPLY TO A COMMENT, ONE LEVEL DEEP
-- ==========================================

-- Deleting a comment keeps other people's replies;
-- they become ordinary comments.
alter table public.post_comments
add column parent_comment_id uuid
    references public.post_comments(id)
    on delete set null;

create index post_comments_parent_idx
on public.post_comments(parent_comment_id)
where parent_comment_id is not null;

-- Security invoker on purpose: the lookup runs under the
-- writer's own RLS, so a comment they cannot see (blocked,
-- removed, private post) cannot be replied to. Clients can
-- update only a comment's content, so insert is enough.
create function private.rawdea_check_comment_parent()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
    if not exists (
        select 1
        from public.post_comments c
        where c.id = new.parent_comment_id
          and c.post_id = new.post_id
          and c.parent_comment_id is null
    ) then
        raise exception 'That comment cannot be replied to'
            using errcode = '23514';
    end if;

    return new;
end;
$$;

create trigger rawdea_comment_parent
before insert on public.post_comments
for each row
when (new.parent_comment_id is not null)
execute function private.rawdea_check_comment_parent();

revoke execute on function private.rawdea_check_comment_parent()
from public, anon, authenticated;

-- ==========================================
-- 2. A HELPFUL REPLY ON ANY POST
-- ==========================================

-- best_reply_id now marks one reply on any post: the best
-- answer on a Question, the helpful reply elsewhere. Who may
-- write it is still the owner-only posts policy (and, for
-- Questions, rawdea_owner_set_best_reply). Only the
-- Question-only rule is removed.
create or replace function private.rawdea_check_best_reply()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
    if new.best_reply_id is null then
        return new;
    end if;

    if tg_op = 'UPDATE'
       and new.best_reply_id is not distinct from old.best_reply_id then

        -- Changing the kind of post clears the mark.
        if new.kind is distinct from old.kind then
            new.best_reply_id := null;
        end if;

        return new;
    end if;

    if not exists (
        select 1
        from public.post_comments c
        where c.id = new.best_reply_id
          and c.post_id = new.id
          and private.rawdea_account_active(c.user_id)
          and private.rawdea_target_allowed('comment', c.id)
          and (
              (select auth.uid()) is null
              or private.rawdea_can_access_user(c.user_id)
          )
    ) then
        raise exception 'That reply cannot be chosen';
    end if;

    return new;
end;
$$;

notify pgrst, 'reload schema';
