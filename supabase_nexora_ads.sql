-- NEXORA Ads Manager: create/update schema, owner-only review, campaign timing.
create table if not exists public.nexora_ad_campaigns (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 campaign_type text not null check (campaign_type in ('business','brand','product','page','post','song','video')),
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
 started_at timestamptz,
 ends_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 constraint nexora_ads_active_requires_paid check (status <> 'active' or payment_status = 'paid')
);
alter table public.nexora_ad_campaigns add column if not exists started_at timestamptz;
alter table public.nexora_ad_campaigns add column if not exists ends_at timestamptz;
create index if not exists nexora_ad_campaigns_user_created_idx on public.nexora_ad_campaigns(user_id, created_at desc);
create index if not exists nexora_ad_campaigns_status_created_idx on public.nexora_ad_campaigns(status, created_at desc);
create index if not exists nexora_ad_campaigns_ends_at_idx on public.nexora_ad_campaigns(ends_at) where status='active';
alter table public.nexora_ad_campaigns enable row level security;
drop policy if exists "nexora_ads_read_own_admin_active" on public.nexora_ad_campaigns;
create policy "nexora_ads_read_own_admin_active" on public.nexora_ad_campaigns for select to authenticated
 using (auth.uid()=user_id or auth.uid()='3ec455f7-810c-42db-a51c-534393ba2856'::uuid);
drop policy if exists "nexora_ads_insert_own_pending" on public.nexora_ad_campaigns;
create policy "nexora_ads_insert_own_pending" on public.nexora_ad_campaigns for insert to authenticated
 with check (auth.uid()=user_id and payment_status='pending' and status='pending_review' and started_at is null and ends_at is null);
drop policy if exists "nexora_ads_owner_update" on public.nexora_ad_campaigns;
create policy "nexora_ads_owner_update" on public.nexora_ad_campaigns for update to authenticated
 using (auth.uid()='3ec455f7-810c-42db-a51c-534393ba2856'::uuid)
 with check (auth.uid()='3ec455f7-810c-42db-a51c-534393ba2856'::uuid);
drop policy if exists "nexora_ads_owner_delete" on public.nexora_ad_campaigns;
create policy "nexora_ads_owner_delete" on public.nexora_ad_campaigns for delete to authenticated
 using (auth.uid()='3ec455f7-810c-42db-a51c-534393ba2856'::uuid);


-- Free owner-controlled promotion of existing member accounts or pages.
alter table public.nexora_ad_campaigns
  add column if not exists is_free boolean not null default false,
  add column if not exists promotion_target_type text,
  add column if not exists promotion_target_id uuid;

alter table public.nexora_ad_campaigns
  drop constraint if exists nexora_ad_campaigns_campaign_type_check,
  drop constraint if exists nexora_ad_campaigns_budget_dzd_check,
  drop constraint if exists nexora_ad_campaigns_payment_status_check,
  drop constraint if exists nexora_ads_active_requires_paid,
  drop constraint if exists nexora_ads_free_target_check;

alter table public.nexora_ad_campaigns
  add constraint nexora_ad_campaigns_campaign_type_check
    check (campaign_type in ('business','brand','product','page','post','song','video','account')),
  add constraint nexora_ad_campaigns_budget_dzd_check
    check (budget_dzd >= 0),
  add constraint nexora_ad_campaigns_payment_status_check
    check (payment_status in ('pending','paid','rejected','free')),
  add constraint nexora_ads_active_requires_paid
    check (status <> 'active' or payment_status = 'paid' or is_free),
  add constraint nexora_ads_free_target_check
    check (
      (not is_free and promotion_target_type is null and promotion_target_id is null)
      or
      (is_free and budget_dzd = 0 and payment_status = 'free'
       and promotion_target_type in ('account','page')
       and promotion_target_id is not null)
    );

alter table public.nexora_ad_campaigns
  alter column payment_method drop not null;

drop policy if exists "nexora_ads_owner_insert_free" on public.nexora_ad_campaigns;
create policy "nexora_ads_owner_insert_free"
on public.nexora_ad_campaigns
for insert to authenticated
with check (
  auth.uid() = '3ec455f7-810c-42db-a51c-534393ba2856'::uuid
  and is_free = true
  and budget_dzd = 0
  and payment_status = 'free'
  and status = 'active'
  and started_at is not null
  and ends_at is not null
  and promotion_target_type in ('account','page')
  and promotion_target_id is not null
);
