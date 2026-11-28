-- Alabanza Music: esquema inicial de Supabase
create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text,
  created_at timestamptz not null default now()
);

create table if not exists public.songs (
  id uuid primary key default gen_random_uuid(),
  title text not null,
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
  created_at timestamptz not null default now()
);

create table if not exists public.favorites (
  user_id uuid not null references auth.users(id) on delete cascade,
  song_id uuid not null references public.songs(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, song_id)
);

alter table public.profiles enable row level security;
alter table public.songs enable row level security;
alter table public.favorites enable row level security;

create policy "Profiles readable by everyone" on public.profiles for select using (true);
create policy "Users create own profile" on public.profiles for insert with check (auth.uid() = id);
create policy "Users update own profile" on public.profiles for update using (auth.uid() = id) with check (auth.uid() = id);
create policy "Read approved songs or own submissions" on public.songs for select using (status = 'approved' or submitted_by = auth.uid());
create policy "Signed-in users submit pending songs" on public.songs for insert to authenticated with check (auth.uid() = submitted_by and status = 'pending');
create policy "Users read own favorites" on public.favorites for select using (auth.uid() = user_id);
create policy "Users manage own favorites" on public.favorites for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- Moderation administrative actions must run in a trusted server environment.
-- NEVER put the Supabase service_role key inside the mobile application.
