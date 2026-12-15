-- Alabanza Music - esquema de producción para Supabase
-- Ejecutar completo en Supabase SQL Editor. Re-ejecutable sin duplicar políticas.

create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text,
  role text not null default 'member' check (role in ('member','moderator','admin')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.songs (
  id uuid primary key default gen_random_uuid(),
  title text not null check (length(trim(title)) between 1 and 160),
  artist text,
  category text not null default 'Adoración',
  song_key text,
  lyrics text,
  chords text,
  source_url text,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  submitted_by uuid references auth.users(id) on delete set null,
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  review_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.favorites (
  user_id uuid not null references auth.users(id) on delete cascade,
  song_id uuid not null references public.songs(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, song_id)
);

create table if not exists public.repertoires (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  name text not null check (length(trim(name)) between 1 and 100),
  description text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.repertoire_songs (
  repertoire_id uuid not null references public.repertoires(id) on delete cascade,
  song_id uuid not null references public.songs(id) on delete cascade,
  position integer not null default 0,
  added_at timestamptz not null default now(),
  primary key (repertoire_id, song_id)
);

-- Migración compatible con la primera versión del esquema si ya existía.
alter table public.profiles
  add column if not exists role text not null default 'member'
    check (role in ('member','moderator','admin'));
alter table public.profiles
  add column if not exists updated_at timestamptz not null default now();

alter table public.songs
  add column if not exists review_note text;
alter table public.songs
  add column if not exists updated_at timestamptz not null default now();


create index if not exists songs_status_created_idx on public.songs(status, created_at desc);
create index if not exists songs_title_idx on public.songs using gin (to_tsvector('simple', coalesce(title,'') || ' ' || coalesce(artist,'')));
create index if not exists repertoires_user_idx on public.repertoires(user_id, created_at desc);
create index if not exists repertoire_songs_song_idx on public.repertoire_songs(song_id);

-- Crear automáticamente el perfil al registrarse.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, display_name)
  values (
    new.id,
    coalesce(
      nullif(trim(new.raw_user_meta_data ->> 'display_name'), ''),
      split_part(coalesce(new.email, ''), '@', 1)
    )
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

-- Función segura para verificar moderadores sin recursión de RLS.
create or replace function public.is_moderator()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles
    where id = (select auth.uid())
      and role in ('moderator', 'admin')
  );
$$;

alter table public.profiles enable row level security;
alter table public.songs enable row level security;
alter table public.favorites enable row level security;
alter table public.repertoires enable row level security;
alter table public.repertoire_songs enable row level security;

-- Limpiar políticas de esta aplicación para que el script sea re-ejecutable.
do $$
declare p record;
begin
  for p in
    select schemaname, tablename, policyname
    from pg_policies
    where schemaname = 'public'
      and tablename in ('profiles','songs','favorites','repertoires','repertoire_songs')
  loop
    execute format('drop policy if exists %I on %I.%I', p.policyname, p.schemaname, p.tablename);
  end loop;
end $$;

create policy "Profiles select own" on public.profiles
  for select to authenticated using (id = (select auth.uid()));
create policy "Read approved songs or own submissions or moderator" on public.songs
  for select to authenticated
  using (status = 'approved' or submitted_by = (select auth.uid()) or public.is_moderator());
create policy "Signed-in users submit pending songs" on public.songs
  for insert to authenticated
  with check ((select auth.uid()) = submitted_by and status = 'pending');
create policy "Moderators review songs" on public.songs
  for update to authenticated
  using (public.is_moderator())
  with check (public.is_moderator());
create policy "Moderators delete songs" on public.songs
  for delete to authenticated using (public.is_moderator());

create policy "Users read own favorites" on public.favorites
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "Users add own favorites" on public.favorites
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "Users remove own favorites" on public.favorites
  for delete to authenticated using ((select auth.uid()) = user_id);

create policy "Users manage own repertoires" on public.repertoires
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "Users manage songs in own repertoires" on public.repertoire_songs
  for all to authenticated
  using (exists (
    select 1 from public.repertoires r
    where r.id = repertoire_id and r.user_id = (select auth.uid())
  ))
  with check (exists (
    select 1 from public.repertoires r
    where r.id = repertoire_id and r.user_id = (select auth.uid())
  ));

grant usage on schema public to anon, authenticated;
revoke select on public.songs from anon;
grant select on public.songs to authenticated;
grant insert, update, delete on public.songs to authenticated;
grant select on public.profiles to authenticated;
grant select, insert, delete on public.favorites to authenticated;
grant select, insert, update, delete on public.repertoires to authenticated;
grant select, insert, update, delete on public.repertoire_songs to authenticated;

-- IMPORTANTE: después de ejecutar el script, concede el rol de admin manualmente
-- a TU cuenta desde el SQL Editor, sustituyendo el correo:
-- update public.profiles p set role = 'admin'
-- from auth.users u where p.id = u.id and u.email = 'TU_CORREO';
-- No se debe asignar el rol admin desde la aplicación móvil.

 
-- STRA AI: almacenamiento privado y trabajos de análisis musical.
create table if not exists public.song_analyses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  original_filename text not null check (length(trim(original_filename)) between 1 and 255),
  storage_path text not null unique,
  mime_type text not null,
  file_size bigint not null check (file_size > 0 and file_size <= 41943040),
  status text not null default 'queued' check (status in ('queued','processing','completed','failed')),
  analysis_result jsonb,
  error_message text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists song_analyses_user_created_idx on public.song_analyses(user_id, created_at desc);
alter table public.song_analyses enable row level security;

drop policy if exists "Users read own song analyses" on public.song_analyses;
drop policy if exists "Users create own song analyses" on public.song_analyses;
drop policy if exists "Users delete own song analyses" on public.song_analyses;
create policy "Users read own song analyses" on public.song_analyses
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "Users create own song analyses" on public.song_analyses
  for insert to authenticated with check ((select auth.uid()) = user_id and status = 'queued');
create policy "Users delete own song analyses" on public.song_analyses
  for delete to authenticated using ((select auth.uid()) = user_id);
grant usage on schema public to authenticated;
grant select, insert, delete on public.song_analyses to authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('audio-uploads', 'audio-uploads', false, 41943040,
  array['audio/mpeg','audio/wav','audio/mp4','audio/aac','audio/flac','audio/ogg'])
on conflict (id) do update set public = false, file_size_limit = 41943040,
  allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Users upload own audio" on storage.objects;
drop policy if exists "Users read own audio" on storage.objects;
drop policy if exists "Users delete own audio" on storage.objects;
create policy "Users upload own audio" on storage.objects
  for insert to authenticated with check (
    bucket_id = 'audio-uploads' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "Users read own audio" on storage.objects
  for select to authenticated using (
    bucket_id = 'audio-uploads' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "Users delete own audio" on storage.objects
  for delete to authenticated using (
    bucket_id = 'audio-uploads' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- El helper de moderación vive fuera del esquema expuesto por la API.
create schema if not exists private;
create or replace function private.is_moderator()
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.profiles
    where id = (select auth.uid()) and role in ('moderator','admin')
  );
$$;
revoke all on function private.is_moderator() from public, anon;
grant usage on schema private to authenticated;
grant execute on function private.is_moderator() to authenticated;

drop policy if exists "Read approved songs or own submissions or moderator" on public.songs;
drop policy if exists "Moderators review songs" on public.songs;
drop policy if exists "Moderators delete songs" on public.songs;
create policy "Read approved songs or own submissions or moderator" on public.songs
  for select to authenticated
  using (status = 'approved' or submitted_by = (select auth.uid()) or private.is_moderator());
create policy "Moderators review songs" on public.songs
  for update to authenticated using (private.is_moderator())
  with check (private.is_moderator());
create policy "Moderators delete songs" on public.songs
  for delete to authenticated using (private.is_moderator());

revoke all on function public.handle_new_user() from public, anon, authenticated;
revoke all on function public.is_moderator() from public, anon, authenticated;
drop function if exists public.is_moderator();
