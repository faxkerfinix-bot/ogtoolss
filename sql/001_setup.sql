-- OGTOOLS schema for Supabase PostgreSQL.
-- Run once in Supabase Dashboard > SQL Editor.
create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default 'Member',
  balance bigint not null default 0 check (balance >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.deposits (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  provider_deposit_id text not null unique,
  amount bigint not null check (amount >= 10000),
  total_amount bigint not null,
  fee bigint not null default 0,
  qr_image text not null,
  qr_string text,
  status text not null default 'pending' check (status in ('pending','success','expired')),
  expired_at timestamptz not null,
  last_checked_at timestamptz,
  credited_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.transactions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  kind text not null check (kind in ('deposit','service')),
  description text not null,
  amount bigint not null check (amount > 0),
  status text not null default 'pending' check (status in ('pending','success','expired','failed')),
  provider_reference text,
  created_at timestamptz not null default now()
);

create unique index if not exists transactions_provider_reference_unique
on public.transactions(provider_reference) where provider_reference is not null;

create table if not exists public.service_orders (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  service_id text not null,
  service_name text not null,
  amount bigint not null check (amount > 0),
  form_data jsonb not null default '{}'::jsonb,
  status text not null default 'received' check (status in ('received','in_progress','completed','cancelled')),
  created_at timestamptz not null default now()
);

-- Create profile automatically after a Supabase Auth user signs up.
create or replace function public.og_handle_new_user()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, coalesce(nullif(new.raw_user_meta_data->>'display_name',''), split_part(new.email,'@',1), 'Member'))
  on conflict (id) do nothing;
  return new;
end;
$$;
revoke all on function public.og_handle_new_user() from public, anon, authenticated;
drop trigger if exists og_auth_user_created on auth.users;
create trigger og_auth_user_created after insert on auth.users
for each row execute procedure public.og_handle_new_user();

alter table public.profiles enable row level security;
alter table public.deposits enable row level security;
alter table public.transactions enable row level security;
alter table public.service_orders enable row level security;

drop policy if exists "profile owner can read" on public.profiles;
create policy "profile owner can read" on public.profiles for select to authenticated using ((select auth.uid()) = id);
drop policy if exists "owner reads deposits" on public.deposits;
create policy "owner reads deposits" on public.deposits for select to authenticated using ((select auth.uid()) = user_id);
drop policy if exists "owner reads transactions" on public.transactions;
create policy "owner reads transactions" on public.transactions for select to authenticated using ((select auth.uid()) = user_id);
drop policy if exists "owner reads service orders" on public.service_orders;
create policy "owner reads service orders" on public.service_orders for select to authenticated using ((select auth.uid()) = user_id);

-- No browser-side INSERT/UPDATE/DELETE policies are created for balances, deposits,
-- transactions or orders. All mutations must pass through authenticated Vercel APIs.

create or replace function public.og_credit_deposit(p_provider_deposit_id text)
returns boolean language plpgsql security definer set search_path = '' as $$
declare d public.deposits%rowtype;
begin
  select * into d from public.deposits where provider_deposit_id = p_provider_deposit_id for update;
  if not found then raise exception 'DEPOSIT_NOT_FOUND'; end if;
  if d.status = 'success' then return true; end if;
  if d.status = 'expired' then return false; end if;
  update public.profiles set balance = balance + d.amount, updated_at = now() where id = d.user_id;
  update public.deposits set status = 'success', credited_at = now() where id = d.id;
  update public.transactions set status = 'success' where provider_reference = d.provider_deposit_id and user_id = d.user_id;
  return true;
end;
$$;
revoke all on function public.og_credit_deposit(text) from public, anon, authenticated;
grant execute on function public.og_credit_deposit(text) to service_role;

create or replace function public.og_create_service_order(
  p_user_id uuid, p_service_id text, p_service_name text, p_price bigint, p_form_data jsonb
) returns uuid language plpgsql security definer set search_path = '' as $$
declare current_balance bigint; order_id uuid;
begin
  select balance into current_balance from public.profiles where id = p_user_id for update;
  if current_balance is null then raise exception 'PROFILE_NOT_FOUND'; end if;
  if current_balance < p_price then raise exception 'INSUFFICIENT_BALANCE'; end if;
  update public.profiles set balance = balance - p_price, updated_at = now() where id = p_user_id;
  insert into public.service_orders(user_id,service_id,service_name,amount,form_data)
  values(p_user_id,p_service_id,p_service_name,p_price,coalesce(p_form_data,'{}'::jsonb)) returning id into order_id;
  insert into public.transactions(user_id,kind,description,amount,status)
  values(p_user_id,'service',p_service_name,p_price,'success');
  return order_id;
end;
$$;
revoke all on function public.og_create_service_order(uuid,text,text,bigint,jsonb) from public, anon, authenticated;
grant execute on function public.og_create_service_order(uuid,text,text,bigint,jsonb) to service_role;

-- Grant read access to authenticated users; RLS limits each row to its owner.
grant select on public.profiles, public.deposits, public.transactions, public.service_orders to authenticated;
