-- NEXORA Delivery permanent customer conversation and quote approval
alter table public.nexora_delivery_staff add column if not exists can_reply_to_customers boolean not null default false;
alter table public.nexora_delivery_orders
 add column if not exists customer_approved_at timestamptz,
 add column if not exists customer_declined_at timestamptz;

create table if not exists public.nexora_delivery_conversations(
 id uuid primary key default gen_random_uuid(),
 customer_id uuid not null unique references auth.users(id) on delete cascade,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table if not exists public.nexora_delivery_messages(
 id uuid primary key default gen_random_uuid(),
 conversation_id uuid not null references public.nexora_delivery_conversations(id) on delete cascade,
 order_id uuid references public.nexora_delivery_orders(id) on delete set null,
 sender_id uuid not null references auth.users(id),
 sender_role text not null check(sender_role in ('customer','staff','system')),
 message text not null check(length(trim(message)) between 1 and 3000),
 created_at timestamptz not null default now()
);
create index if not exists nexora_delivery_messages_conversation_created_idx on public.nexora_delivery_messages(conversation_id,created_at);
alter table public.nexora_delivery_conversations enable row level security;
alter table public.nexora_delivery_messages enable row level security;

drop policy if exists "Customers create own delivery conversation" on public.nexora_delivery_conversations;
create policy "Customers create own delivery conversation" on public.nexora_delivery_conversations for insert to authenticated with check(customer_id=auth.uid());
drop policy if exists "Customers view own delivery conversation" on public.nexora_delivery_conversations;
create policy "Customers view own delivery conversation" on public.nexora_delivery_conversations for select to authenticated using(customer_id=auth.uid());
drop policy if exists "Owner manages delivery conversations" on public.nexora_delivery_conversations;
create policy "Owner manages delivery conversations" on public.nexora_delivery_conversations for all to authenticated using(public.nexora_is_delivery_owner()) with check(public.nexora_is_delivery_owner());
drop policy if exists "Authorized staff view delivery conversations" on public.nexora_delivery_conversations;
create policy "Authorized staff view delivery conversations" on public.nexora_delivery_conversations for select to authenticated using(exists(select 1 from public.nexora_delivery_staff s where s.user_id=auth.uid() and s.is_active and s.can_reply_to_customers));

drop policy if exists "Customers view own delivery messages" on public.nexora_delivery_messages;
create policy "Customers view own delivery messages" on public.nexora_delivery_messages for select to authenticated using(exists(select 1 from public.nexora_delivery_conversations c where c.id=conversation_id and c.customer_id=auth.uid()));
drop policy if exists "Customers send delivery messages" on public.nexora_delivery_messages;
create policy "Customers send delivery messages" on public.nexora_delivery_messages for insert to authenticated with check(sender_id=auth.uid() and sender_role='customer' and exists(select 1 from public.nexora_delivery_conversations c where c.id=conversation_id and c.customer_id=auth.uid()));
drop policy if exists "Owner manages delivery messages" on public.nexora_delivery_messages;
create policy "Owner manages delivery messages" on public.nexora_delivery_messages for all to authenticated using(public.nexora_is_delivery_owner()) with check(public.nexora_is_delivery_owner());
drop policy if exists "Authorized staff read delivery messages" on public.nexora_delivery_messages;
create policy "Authorized staff read delivery messages" on public.nexora_delivery_messages for select to authenticated using(exists(select 1 from public.nexora_delivery_staff s where s.user_id=auth.uid() and s.is_active and s.can_reply_to_customers));
drop policy if exists "Authorized staff send delivery messages" on public.nexora_delivery_messages;
create policy "Authorized staff send delivery messages" on public.nexora_delivery_messages for insert to authenticated with check(sender_id=auth.uid() and sender_role='staff' and exists(select 1 from public.nexora_delivery_staff s where s.user_id=auth.uid() and s.is_active and s.can_reply_to_customers));

create or replace function public.nexora_delivery_customer_quote_response(p_order_id uuid,p_accept boolean)
returns boolean language plpgsql security definer set search_path=public as $$
begin
 update public.nexora_delivery_orders set status=case when p_accept then 'accepted' else 'cancelled' end,
 customer_approved_at=case when p_accept then now() else null end,
 customer_declined_at=case when p_accept then null else now() end,updated_at=now()
 where id=p_order_id and customer_id=auth.uid() and status='under_review' and service_fee is not null;
 if not found then raise exception 'لا يوجد عرض سعر بانتظار موافقتك لهذا الطلب'; end if;
 return true;
end; $$;
revoke all on function public.nexora_delivery_customer_quote_response(uuid,boolean) from public;
grant execute on function public.nexora_delivery_customer_quote_response(uuid,boolean) to authenticated;
grant select,insert,update on public.nexora_delivery_conversations to authenticated;
grant select,insert on public.nexora_delivery_messages to authenticated;
