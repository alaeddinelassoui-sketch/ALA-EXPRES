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
