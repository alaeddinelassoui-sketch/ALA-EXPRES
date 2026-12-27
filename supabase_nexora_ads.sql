-- NEXORA Ads Manager: initial campaign requests and owner review
-- Run this entire script in Supabase SQL Editor.
create table if not exists public.nexora_ad_campaigns (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 campaign_type text not null check (campaign_type in ('business','page','post','song','video')),
 title text not null check (char_length(title) between 2 and 100),
 description text,
 creative_url text,
 target_url text,
 budget_dzd integer not null check (budget_dzd >= 100),
 duration_days integer not null check (duration_days between 1 and 90),
 payment_method text not null check (payment_method in ('edahabia','baridimob')),
 payment_reference text,
 payment_status text not null default 'pending' check (payment_status in ('pending','paid','rejected')),
 status text not null default 'pending_review' check (status in ('pending_review','active','rejected','paused','completed')),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 constraint nexora_ads_active_requires_paid check (status <> 'active' or payment_status = 'paid')
);
create index if not exists nexora_ad_campaigns_user_created_idx
 on public.nexora_ad_campaigns(user_id, created_at desc);
create index if not exists nexora_ad_campaigns_status_created_idx
 on public.nexora_ad_campaigns(status, created_at desc);
alter table public.nexora_ad_campaigns enable row level security;
drop policy if exists "nexora_ads_read_own_admin_active" on public.nexora_ad_campaigns;
create policy "nexora_ads_read_own_admin_active"
 on public.nexora_ad_campaigns for select to authenticated
 using (
   auth.uid() = user_id
   or auth.uid() = '3ec455f7-810c-42db-a51c-534393ba2856'::uuid
   or (status = 'active' and payment_status = 'paid')
 );
drop policy if exists "nexora_ads_insert_own_pending" on public.nexora_ad_campaigns;
create policy "nexora_ads_insert_own_pending"
 on public.nexora_ad_campaigns for insert to authenticated
 with check (
   auth.uid() = user_id
   and payment_status = 'pending'
   and status = 'pending_review'
 );
drop policy if exists "nexora_ads_owner_update" on public.nexora_ad_campaigns;
create policy "nexora_ads_owner_update"
 on public.nexora_ad_campaigns for update to authenticated
 using (auth.uid() = '3ec455f7-810c-42db-a51c-534393ba2856'::uuid)
 with check (auth.uid() = '3ec455f7-810c-42db-a51c-534393ba2856'::uuid);
drop policy if exists "nexora_ads_owner_delete" on public.nexora_ad_campaigns;
create policy "nexora_ads_owner_delete"
 on public.nexora_ad_campaigns for delete to authenticated
 using (auth.uid() = '3ec455f7-810c-42db-a51c-534393ba2856'::uuid);
