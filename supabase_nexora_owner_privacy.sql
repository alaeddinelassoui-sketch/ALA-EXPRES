-- NEXORA owner privacy hardening
-- Delivery owner identity is represented publicly as NEXORA only.

create or replace function public.nexora_is_delivery_owner_profile(p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.nexora_delivery_owner
    where singleton_id = true
      and owner_user_id = p_user_id
  );
$$;
revoke all on function public.nexora_is_delivery_owner_profile(uuid) from public, anon;
grant execute on function public.nexora_is_delivery_owner_profile(uuid) to authenticated;

drop policy if exists "Profiles visible to authenticated" on public.profiles;
drop policy if exists "Profiles visible except hidden NEXORA owner" on public.profiles;
create policy "Profiles visible except hidden NEXORA owner"
on public.profiles
for select
to authenticated
using (
  id = (select auth.uid())
  or not (select public.nexora_is_delivery_owner_profile(id))
);

create or replace view public.nexora_chat_messages_safe
with (security_invoker = true)
as
select
  m.id,
  m.conversation_id,
  m.content,
  m.created_at,
  (m.sender_id = (select auth.uid())) as is_own,
  case
    when public.nexora_is_delivery_owner_profile(m.sender_id) then 'NEXORA'
    else 'عضو'
  end as sender_label
from public.messages m;
grant select on public.nexora_chat_messages_safe to authenticated;

-- Do not expose the sender's account UUID through Delivery support messages.
revoke select on public.nexora_delivery_messages from authenticated;
grant select (id, conversation_id, order_id, sender_role, message, created_at)
on public.nexora_delivery_messages to authenticated;

-- Trigger functions are invoked by PostgreSQL triggers, not directly through the Data API.
revoke all on function public.nexora_guard_delivery_order_update() from public, anon, authenticated;

-- Let approved couriers and active staff contact the owner without exposing the owner's profile.
create or replace function public.nexora_delivery_open_owner_chat()
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_owner_id uuid;
  v_conversation_id uuid;
begin
  if auth.uid() is null then
    raise exception 'يجب تسجيل الدخول أولاً';
  end if;
  if not exists (
    select 1 from public.nexora_delivery_couriers c
    where c.user_id = auth.uid() and c.status = 'active'
  ) and not exists (
    select 1 from public.nexora_delivery_staff s
    where s.user_id = auth.uid() and s.is_active = true
  ) then
    raise exception 'هذه المحادثة مخصصة للمندوبين النشطين وموظفي NEXORA المعتمدين';
  end if;
  select owner_user_id into v_owner_id
  from public.nexora_delivery_owner where singleton_id = true;
  if v_owner_id is null then
    raise exception 'تعذر الوصول إلى إدارة NEXORA حالياً';
  end if;
  select c.id into v_conversation_id
  from public.conversations c
  where c.is_group = false
    and exists (select 1 from public.conversation_members m where m.conversation_id=c.id and m.user_id=auth.uid())
    and exists (select 1 from public.conversation_members m where m.conversation_id=c.id and m.user_id=v_owner_id)
    and (select count(*) from public.conversation_members m where m.conversation_id=c.id)=2
  order by c.created_at desc limit 1;
  if v_conversation_id is null then
    insert into public.conversations(title,is_group,created_by)
    values(null,false,auth.uid()) returning id into v_conversation_id;
    insert into public.conversation_members(conversation_id,user_id,role)
    values (v_conversation_id,v_owner_id,'admin'),(v_conversation_id,auth.uid(),'member')
    on conflict do nothing;
  end if;
  return v_conversation_id;
end;
$$;
revoke all on function public.nexora_delivery_open_owner_chat() from public, anon;
grant execute on function public.nexora_delivery_open_owner_chat() to authenticated;

-- Allow the customer to update their one rating for a completed delivery.
create or replace function public.nexora_customer_rate_courier(p_order_id uuid,p_rating integer,p_comment text default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_customer_id uuid := auth.uid();
  v_courier_id uuid;
  v_rating_id uuid;
begin
  if v_customer_id is null then raise exception 'يجب تسجيل الدخول'; end if;
  if p_rating is null or p_rating < 1 or p_rating > 5 then raise exception 'التقييم يجب أن يكون بين 1 و5'; end if;
  select a.courier_id into v_courier_id
  from public.nexora_delivery_orders o
  join public.nexora_delivery_assignments a on a.order_id=o.id
  where o.id=p_order_id and o.customer_id=v_customer_id
    and o.status in ('delivery_reported','delivered')
    and a.status in ('delivery_reported','delivered');
  if v_courier_id is null then raise exception 'لا يمكن تقييم هذا الطلب أو لم يتم الإبلاغ عن تسليمه'; end if;
  insert into public.nexora_delivery_ratings(order_id,courier_id,customer_id,rating,comment)
  values(p_order_id,v_courier_id,v_customer_id,p_rating,nullif(trim(p_comment),''))
  on conflict(order_id) do update set rating=excluded.rating,comment=excluded.comment
  returning id into v_rating_id;
  return v_rating_id;
end;
$$;
revoke all on function public.nexora_customer_rate_courier(uuid,integer,text) from public, anon;
grant execute on function public.nexora_customer_rate_courier(uuid,integer,text) to authenticated;
