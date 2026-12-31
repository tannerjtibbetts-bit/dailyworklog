-- Daily Work Flow: accounts, the approval password and memberships (sign-in for every copy of the app).
-- Run once in Supabase: SQL Editor > New query > paste all of this > Run.
-- Before running, put the admin's email on the line marked ADMIN EMAIL near the end.
-- Safe to run again: it only adds what is missing and replaces the functions.

create extension if not exists pgcrypto with schema extensions;

-- ---------------------------------------------------------------- tables (no direct access; only the functions below)
create table if not exists public.admin_emails (email text primary key);
create table if not exists public.admins (
  user_id uuid primary key references auth.users on delete cascade,
  added_at timestamptz not null default now()
);
create table if not exists public.approval_passwords (
  id bigserial primary key,
  hash text not null,
  set_by uuid,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null
);
create table if not exists public.settings (
  id int primary key default 1 check (id = 1),
  default_years int not null default 1 check (default_years in (1, 2))
);
insert into public.settings (id) values (1) on conflict do nothing;
create table if not exists public.members (
  user_id uuid primary key references auth.users on delete cascade,
  email text,
  name text,
  phone text,
  years int not null default 1 check (years in (1, 2)),
  started_at timestamptz not null default now(),
  expires_at timestamptz not null,
  removed boolean not null default false
);
create table if not exists public.approval_attempts (
  user_id uuid not null,
  at timestamptz not null default now(),
  ok boolean not null
);
create index if not exists approval_attempts_user on public.approval_attempts (user_id, at);

alter table public.admin_emails enable row level security;
alter table public.admins enable row level security;
alter table public.approval_passwords enable row level security;
alter table public.settings enable row level security;
alter table public.members enable row level security;
alter table public.approval_attempts enable row level security;
revoke all on public.admin_emails, public.admins, public.approval_passwords, public.settings,
  public.members, public.approval_attempts from anon, authenticated;

-- ---------------------------------------------------------------- helpers
create or replace function public.dwf_is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.admins where user_id = auth.uid());
$$;

create or replace function public.dwf_need_admin() returns void
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.dwf_is_admin() then raise exception 'not_admin'; end if;
end $$;

-- ---------------------------------------------------------------- everyone (signed in)
-- What this person may do: member until when, admin or not, and (for admins) when the approval password runs out.
create or replace function public.dwf_status() returns json
language plpgsql stable security definer set search_path = '' as $$
declare
  m public.members;
  admin boolean := public.dwf_is_admin();
  pw timestamptz;
begin
  if auth.uid() is null then raise exception 'not_signed_in'; end if;
  select * into m from public.members where user_id = auth.uid();
  if admin then
    select max(expires_at) into pw from public.approval_passwords;
  end if;
  return json_build_object(
    'admin', admin,
    'member', m.user_id is not null,
    'removed', coalesce(m.removed, false),
    'expires_at', m.expires_at,
    'years', m.years,
    'name', m.name,
    'password_expires_at', pw,
    'admin_can_claim', not admin and exists (
      select 1 from public.admin_emails e join auth.users u on lower(u.email) = lower(e.email)
      where u.id = auth.uid())
  );
end $$;

-- The approval password from the admin: joins (or renews) this person's membership for 1 or 2 years.
create or replace function public.dwf_redeem(p_password text, p_name text default null, p_phone text default null)
returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  h text;
  m public.members;
  y int;
  v_ok boolean;
begin
  if uid is null then raise exception 'not_signed_in'; end if;
  if (select count(*) from public.approval_attempts
      where user_id = uid and not approval_attempts.ok and at > now() - interval '15 minutes') >= 5 then
    raise exception 'too_many_tries';
  end if;
  select * into m from public.members where user_id = uid;
  if m.removed then raise exception 'removed'; end if;
  select hash into h from public.approval_passwords where expires_at > now() order by created_at desc limit 1;
  if h is null then raise exception 'no_approval_password'; end if;
  v_ok := extensions.crypt(coalesce(p_password, ''), h) = h;
  insert into public.approval_attempts (user_id, ok) values (uid, v_ok);
  -- A wrong try is answered (not raised), so it stays counted for the 5-tries limit.
  if not v_ok then return json_build_object('error', 'wrong_password'); end if;
  y := coalesce(m.years, (select default_years from public.settings where id = 1), 1);
  insert into public.members as t (user_id, email, name, phone, years, started_at, expires_at)
  values (uid, (select email from auth.users where id = uid), nullif(trim(p_name), ''), nullif(trim(p_phone), ''),
          y, now(), now() + make_interval(years => y))
  on conflict (user_id) do update set
    email = excluded.email,
    name = coalesce(excluded.name, t.name),
    phone = coalesce(excluded.phone, t.phone),
    started_at = now(),
    expires_at = now() + make_interval(years => t.years),
    removed = false;
  return public.dwf_status();
end $$;

-- The admin's own account becomes admin (only the email put in admin_emails).
create or replace function public.dwf_claim_admin() returns json
language plpgsql volatile security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not_signed_in'; end if;
  if not exists (select 1 from public.admin_emails e join auth.users u on lower(u.email) = lower(e.email)
                 where u.id = auth.uid()) then
    raise exception 'not_admin';
  end if;
  insert into public.admins (user_id) values (auth.uid()) on conflict do nothing;
  return public.dwf_status();
end $$;

-- Apple requires that people can delete their own account in the app.
create or replace function public.dwf_delete_my_account() returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not_signed_in'; end if;
  delete from auth.users where id = auth.uid();
end $$;

-- ---------------------------------------------------------------- admin
-- A new approval password. It lasts 1 year; the one before stops working.
create or replace function public.dwf_admin_set_password(p_password text) returns json
language plpgsql volatile security definer set search_path = '' as $$
begin
  perform public.dwf_need_admin();
  if length(coalesce(p_password, '')) < 6 then raise exception 'too_short'; end if;
  update public.approval_passwords set expires_at = now() where expires_at > now();
  insert into public.approval_passwords (hash, set_by, expires_at)
  values (extensions.crypt(p_password, extensions.gen_salt('bf')), auth.uid(), now() + interval '1 year');
  return public.dwf_status();
end $$;

create or replace function public.dwf_admin_members() returns json
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.dwf_need_admin();
  return coalesce((select json_agg(json_build_object(
      'user_id', m.user_id, 'email', m.email, 'name', m.name, 'phone', m.phone, 'years', m.years,
      'started_at', m.started_at, 'expires_at', m.expires_at, 'removed', m.removed,
      'admin', exists (select 1 from public.admins a where a.user_id = m.user_id))
    order by m.removed, lower(coalesce(m.name, m.email))) from public.members m), '[]'::json);
end $$;

create or replace function public.dwf_admin_settings() returns json
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.dwf_need_admin();
  return (select json_build_object('default_years', default_years) from public.settings where id = 1);
end $$;

create or replace function public.dwf_admin_set_default_years(p_years int) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  perform public.dwf_need_admin();
  if p_years not in (1, 2) then raise exception 'bad_years'; end if;
  update public.settings set default_years = p_years where id = 1;
end $$;

-- 1 or 2 years for one person, counted from when their membership started.
create or replace function public.dwf_admin_set_years(p_user uuid, p_years int) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  perform public.dwf_need_admin();
  if p_years not in (1, 2) then raise exception 'bad_years'; end if;
  update public.members set years = p_years, expires_at = started_at + make_interval(years => p_years)
  where user_id = p_user;
end $$;

-- Remove (or give back) someone's approval.
create or replace function public.dwf_admin_set_removed(p_user uuid, p_removed boolean) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  perform public.dwf_need_admin();
  if p_user = auth.uid() then raise exception 'not_yourself'; end if;
  update public.members set removed = p_removed where user_id = p_user;
end $$;

revoke execute on all functions in schema public from public, anon;
grant execute on function public.dwf_status(), public.dwf_redeem(text, text, text), public.dwf_claim_admin(),
  public.dwf_delete_my_account(), public.dwf_admin_set_password(text), public.dwf_admin_members(),
  public.dwf_admin_settings(), public.dwf_admin_set_default_years(int), public.dwf_admin_set_years(uuid, int),
  public.dwf_admin_set_removed(uuid, boolean) to authenticated;

-- ---------------------------------------------------------------- ADMIN EMAIL
-- The email you will sign up with in the app. Change it below, keep the quotes, then Run.
insert into public.admin_emails (email) values (lower('PUT-YOUR-EMAIL-HERE')) on conflict do nothing;
