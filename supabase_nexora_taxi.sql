-- NEXORA Taxi: driver applications and customer ride requests
-- Run this script in the Supabase SQL Editor.

create table if not exists public.nexora_taxi_driver_applications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  first_name text not null,
  last_name text not null,
  phone text not null,
  residence text not null,
  vehicle_type text not null,
  status text not null default 'pending' check (status in ('pending','approved','rejected','suspended')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists nexora_taxi_driver_applications_user_created_idx
  on public.nexora_taxi_driver_applications(user_id, created_at desc);

alter table public.nexora_taxi_driver_applications enable row level security;

drop policy if exists "nexora_taxi_driver_insert_own" on public.nexora_taxi_driver_applications;
create policy "nexora_taxi_driver_insert_own"
  on public.nexora_taxi_driver_applications
  for insert to authenticated
  with check (user_id = auth.uid());

drop policy if exists "nexora_taxi_driver_read_own_or_owner" on public.nexora_taxi_driver_applications;
create policy "nexora_taxi_driver_read_own_or_owner"
  on public.nexora_taxi_driver_applications
  for select to authenticated
  using (
    user_id = auth.uid()
    or auth.uid() = '3ec455f7-810c-42db-a51c-534393ba2856'::uuid
  );

drop policy if exists "nexora_taxi_driver_owner_update" on public.nexora_taxi_driver_applications;
create policy "nexora_taxi_driver_owner_update"
  on public.nexora_taxi_driver_applications
  for update to authenticated
  using (auth.uid() = '3ec455f7-810c-42db-a51c-534393ba2856'::uuid)
  with check (auth.uid() = '3ec455f7-810c-42db-a51c-534393ba2856'::uuid);

create table if not exists public.nexora_taxi_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  first_name text not null,
  last_name text not null,
  phone text not null,
  pickup_location text not null,
  destination text not null,
  status text not null default 'pending' check (status in ('pending','assigned','accepted','on_the_way','arrived','completed','cancelled')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.nexora_taxi_requests
  add column if not exists passengers integer not null default 1
    check (passengers between 1 and 20);

alter table public.nexora_taxi_requests
  add column if not exists assigned_driver_id uuid references auth.users(id) on delete set null;

create index if not exists nexora_taxi_requests_assigned_driver_idx
  on public.nexora_taxi_requests(assigned_driver_id, created_at desc);

drop policy if exists "nexora_taxi_requests_read_own_or_owner" on public.nexora_taxi_requests;
create policy "nexora_taxi_requests_read_own_or_owner"
  on public.nexora_taxi_requests
  for select to authenticated
  using (
    user_id = auth.uid()
    or assigned_driver_id = auth.uid()
    or auth.uid() = '3ec455f7-810c-42db-a51c-534393ba2856'::uuid
  );

create index if not exists nexora_taxi_requests_user_created_idx
  on public.nexora_taxi_requests(user_id, created_at desc);

alter table public.nexora_taxi_requests enable row level security;

drop policy if exists "nexora_taxi_requests_insert_own" on public.nexora_taxi_requests;
create policy "nexora_taxi_requests_insert_own"
  on public.nexora_taxi_requests
  for insert to authenticated
  with check (user_id = auth.uid());

drop policy if exists "nexora_taxi_requests_read_own_or_owner" on public.nexora_taxi_requests;
create policy "nexora_taxi_requests_read_own_or_owner"
  on public.nexora_taxi_requests
  for select to authenticated
  using (
    user_id = auth.uid()
    or assigned_driver_id = auth.uid()
    or auth.uid() = '3ec455f7-810c-42db-a51c-534393ba2856'::uuid
  );

drop policy if exists "nexora_taxi_requests_owner_update" on public.nexora_taxi_requests;
create policy "nexora_taxi_requests_owner_update"
  on public.nexora_taxi_requests
  for update to authenticated
  using (auth.uid() = '3ec455f7-810c-42db-a51c-534393ba2856'::uuid)
  with check (auth.uid() = '3ec455f7-810c-42db-a51c-534393ba2856'::uuid);

-- Allow signed-in users to use the Data API; RLS policies above restrict rows.
grant select, insert, update on table public.nexora_taxi_driver_applications to authenticated;
grant select, insert, update on table public.nexora_taxi_requests to authenticated;
