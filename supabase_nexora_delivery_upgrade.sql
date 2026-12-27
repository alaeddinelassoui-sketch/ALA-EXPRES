-- NEXORA Delivery upgrade
-- Adds courier availability, structured parcel contacts, order fees and tracking identifiers.
alter table public.nexora_delivery_couriers
 add column if not exists is_online boolean not null default false,
 add column if not exists last_seen_at timestamptz;

alter table public.nexora_delivery_orders
 add column if not exists customer_confirmed_at timestamptz,
 add column if not exists service_fee numeric,
 add column if not exists courier_earning numeric,
 add column if not exists discount_amount numeric not null default 0,
 add column if not exists tracking_code text;

alter table public.nexora_delivery_order_details
 add column if not exists sender_surname text,
 add column if not exists sender_wilaya text,
 add column if not exists sender_municipality text,
 add column if not exists sender_address text,
 add column if not exists pickup_method text not null default 'home',
 add column if not exists recipient_name text,
 add column if not exists recipient_surname text,
 add column if not exists recipient_phone text,
 add column if not exists recipient_wilaya text,
 add column if not exists recipient_municipality text,
 add column if not exists recipient_address text;

update public.nexora_delivery_orders
set tracking_code='NX-'||upper(substr(replace(id::text,'-',''),1,8))
where tracking_code is null;
create unique index if not exists nexora_delivery_orders_tracking_code_uidx
on public.nexora_delivery_orders(tracking_code) where tracking_code is not null;

drop policy if exists "Couriers view assigned delivery orders" on public.nexora_delivery_orders;
create policy "Couriers view assigned delivery orders" on public.nexora_delivery_orders for select to authenticated
using (exists(select 1 from public.nexora_delivery_assignments a join public.nexora_delivery_couriers c on c.id=a.courier_id where a.order_id=nexora_delivery_orders.id and c.user_id=auth.uid()));

drop policy if exists "Couriers view assigned order details" on public.nexora_delivery_order_details;
create policy "Couriers view assigned order details" on public.nexora_delivery_order_details for select to authenticated
using (exists(select 1 from public.nexora_delivery_assignments a join public.nexora_delivery_couriers c on c.id=a.courier_id where a.order_id=nexora_delivery_order_details.order_id and c.user_id=auth.uid()));

drop policy if exists "Couriers update own availability" on public.nexora_delivery_couriers;
create policy "Couriers update own availability" on public.nexora_delivery_couriers for update to authenticated using(user_id=auth.uid()) with check(user_id=auth.uid());

drop policy if exists "Couriers update own assignments" on public.nexora_delivery_assignments;
create policy "Couriers update own assignments" on public.nexora_delivery_assignments for update to authenticated
using(exists(select 1 from public.nexora_delivery_couriers c where c.id=nexora_delivery_assignments.courier_id and c.user_id=auth.uid()))
with check(exists(select 1 from public.nexora_delivery_couriers c where c.id=nexora_delivery_assignments.courier_id and c.user_id=auth.uid()));

drop policy if exists "Couriers add own delivery events" on public.nexora_delivery_events;
create policy "Couriers add own delivery events" on public.nexora_delivery_events for insert to authenticated
with check(exists(select 1 from public.nexora_delivery_assignments a join public.nexora_delivery_couriers c on c.id=a.courier_id where a.order_id=nexora_delivery_events.order_id and a.courier_id=nexora_delivery_events.courier_id and c.user_id=auth.uid()));

drop policy if exists "Customers view own delivery events" on public.nexora_delivery_events;
create policy "Customers view own delivery events" on public.nexora_delivery_events for select to authenticated
using(exists(select 1 from public.nexora_delivery_orders o where o.id=nexora_delivery_events.order_id and o.customer_id=auth.uid()));

drop policy if exists "Customers submit delivery complaints" on public.nexora_delivery_complaints;
create policy "Customers submit delivery complaints" on public.nexora_delivery_complaints for insert to authenticated
with check(submitted_by=auth.uid() and complainant_role='customer' and exists(select 1 from public.nexora_delivery_orders o where o.id=nexora_delivery_complaints.order_id and o.customer_id=auth.uid()));

drop policy if exists "Users view own delivery complaints" on public.nexora_delivery_complaints;
create policy "Users view own delivery complaints" on public.nexora_delivery_complaints for select to authenticated
using(submitted_by=auth.uid());

drop policy if exists "Customers rate completed delivery" on public.nexora_delivery_ratings;
create policy "Customers rate completed delivery" on public.nexora_delivery_ratings for insert to authenticated
with check(customer_id=auth.uid() and exists(select 1 from public.nexora_delivery_orders o where o.id=nexora_delivery_ratings.order_id and o.customer_id=auth.uid() and o.status='delivered') and exists(select 1 from public.nexora_delivery_assignments a where a.order_id=nexora_delivery_ratings.order_id and a.courier_id=nexora_delivery_ratings.courier_id));

drop policy if exists "Customers view own delivery ratings" on public.nexora_delivery_ratings;
create policy "Customers view own delivery ratings" on public.nexora_delivery_ratings for select to authenticated using(customer_id=auth.uid());

create or replace function public.nexora_delivery_courier_update_status(p_assignment_id uuid,p_status text,p_details text default null)
returns boolean language plpgsql security definer set search_path=public as $$
declare v_order uuid; v_courier uuid;
begin
 if p_status not in ('accepted','picked_up','in_transit','delivery_reported','customer_refused','return_requested','return_in_progress','returned') then raise exception 'حالة الطلب غير مسموحة'; end if;
 select a.order_id,a.courier_id into v_order,v_courier from public.nexora_delivery_assignments a join public.nexora_delivery_couriers c on c.id=a.courier_id where a.id=p_assignment_id and c.user_id=auth.uid() and c.status='active';
 if v_order is null then raise exception 'هذا الطلب غير معيّن لحسابك'; end if;
 update public.nexora_delivery_assignments set status=p_status,updated_at=now() where id=p_assignment_id;
 update public.nexora_delivery_orders set status=p_status,updated_at=now() where id=v_order;
 insert into public.nexora_delivery_events(order_id,courier_id,event_type,details) values(v_order,v_courier,p_status,nullif(left(coalesce(p_details,''),500),''));
 return true;
end; $$;
revoke all on function public.nexora_delivery_courier_update_status(uuid,text,text) from public;
grant execute on function public.nexora_delivery_courier_update_status(uuid,text,text) to authenticated;

create or replace function public.nexora_delivery_confirm_receipt(p_order_id uuid)
returns boolean language plpgsql security definer set search_path=public as $$
declare v_courier uuid;
begin
 update public.nexora_delivery_orders set status='delivered',customer_confirmed_at=now(),updated_at=now()
 where id=p_order_id and customer_id=auth.uid() and status='delivery_reported';
 if not found then raise exception 'لا يمكن تأكيد الاستلام لهذا الطلب حالياً'; end if;
 select courier_id into v_courier from public.nexora_delivery_assignments where order_id=p_order_id;
 update public.nexora_delivery_assignments set status='delivered',updated_at=now() where order_id=p_order_id;
 if v_courier is not null then insert into public.nexora_delivery_events(order_id,courier_id,event_type,details) values(p_order_id,v_courier,'delivered','أكد الزبون استلام الطرد'); end if;
 return true;
end; $$;
revoke all on function public.nexora_delivery_confirm_receipt(uuid) from public;
grant execute on function public.nexora_delivery_confirm_receipt(uuid) to authenticated;
