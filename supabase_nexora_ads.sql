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
 using (auth.uid()='3ec455f7-810c-42db-a51c-534393ba2856'::uuid);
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


-- Private owner-only saved list of existing accounts/pages.
-- This table is separate from paid advertising campaigns and never publishes anything.
create table if not exists public.nexora_owner_saved_targets (
 id uuid primary key default gen_random_uuid(),
 owner_id uuid not null references auth.users(id) on delete cascade,
 target_type text not null check (target_type in ('account','page')),
 target_id uuid not null,
 duration_days integer not null check (duration_days between 1 and 90),
 started_at timestamptz not null default now(),
 ends_at timestamptz not null,
 status text not null default 'active' check (status in ('active','paused','completed')),
 created_at timestamptz not null default now(),
 constraint nexora_owner_saved_targets_valid_dates check (ends_at > started_at)
);
create index if not exists nexora_owner_saved_targets_owner_created_idx
 on public.nexora_owner_saved_targets(owner_id, created_at desc);
alter table public.nexora_owner_saved_targets enable row level security;
drop policy if exists "nexora_owner_saved_targets_select" on public.nexora_owner_saved_targets;
create policy "nexora_owner_saved_targets_select"
 on public.nexora_owner_saved_targets for select to authenticated
 using (auth.uid() = '3ec455f7-810c-42db-a51c-534393ba2856'::uuid and owner_id = auth.uid());
drop policy if exists "nexora_owner_saved_targets_insert" on public.nexora_owner_saved_targets;
create policy "nexora_owner_saved_targets_insert"
 on public.nexora_owner_saved_targets for insert to authenticated
 with check (auth.uid() = '3ec455f7-810c-42db-a51c-534393ba2856'::uuid and owner_id = auth.uid());
drop policy if exists "nexora_owner_saved_targets_update" on public.nexora_owner_saved_targets;
create policy "nexora_owner_saved_targets_update"
 on public.nexora_owner_saved_targets for update to authenticated
 using (auth.uid() = '3ec455f7-810c-42db-a51c-534393ba2856'::uuid and owner_id = auth.uid())
 with check (auth.uid() = '3ec455f7-810c-42db-a51c-534393ba2856'::uuid and owner_id = auth.uid());
drop policy if exists "nexora_owner_saved_targets_delete" on public.nexora_owner_saved_targets;
create policy "nexora_owner_saved_targets_delete"
 on public.nexora_owner_saved_targets for delete to authenticated
 using (auth.uid() = '3ec455f7-810c-42db-a51c-534393ba2856'::uuid and owner_id = auth.uid());


-- NEXORA chat: allow a sender to unsend only their own message.
-- The message row is deleted for every participant in that conversation.
drop policy if exists "nexora_messages_sender_unsend" on public.messages;
create policy "nexora_messages_sender_unsend"
on public.messages
for delete to authenticated
using (
  sender_id = auth.uid()
  and exists (
    select 1
    from public.conversation_members cm
    where cm.conversation_id = messages.conversation_id
      and cm.user_id = auth.uid()
  )
);
