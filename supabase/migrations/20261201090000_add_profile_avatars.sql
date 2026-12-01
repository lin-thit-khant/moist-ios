-- Profile photos. LOCAL ONLY until approved for hosted.
--
-- One public file per account: avatars/<user id>/avatar.jpg.
-- The profiles policies are unchanged.

alter table public.profiles
    add column avatar_url text,
    -- Only this account's own avatar file, never an arbitrary address.
    add constraint profiles_avatar_url_check check (
        avatar_url is null
        or (
            char_length(avatar_url) <= 500
            and avatar_url ~ (
                '^https?://[^/?#[:space:]]+/storage/v1/object/public/avatars/'
                || id::text
                || '/avatar\.jpg(\?v=[0-9]+)?$'
            )
        )
    );

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', true, 2097152, array['image/jpeg'])
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

-- The public bucket serves each file by its URL to anyone. This policy
-- covers the API, which upsert and delete need, and lets nobody list
-- other people's files.
create policy "Avatar owners can see their file"
on storage.objects
for select to authenticated
using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
);

-- Suspended accounts cannot publish a new photo.
create policy "Avatar owners can upload their file"
on storage.objects
for insert to authenticated
with check (
    bucket_id = 'avatars'
    and name = (select auth.uid())::text || '/avatar.jpg'
    and private.rawdea_account_active((select auth.uid()))
);

create policy "Avatar owners can replace their file"
on storage.objects
for update to authenticated
using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and private.rawdea_account_active((select auth.uid()))
)
with check (
    bucket_id = 'avatars'
    and name = (select auth.uid())::text || '/avatar.jpg'
    and private.rawdea_account_active((select auth.uid()))
);

-- Removing stays open, so account deletion can always clear the file.
create policy "Avatar owners can delete their file"
on storage.objects
for delete to authenticated
using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
);
