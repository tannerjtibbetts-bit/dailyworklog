-- Daily Work Flow: live sharing of projects (run AFTER setup.sql, in the Supabase SQL Editor; safe to run again).
-- A shared project is kept in pieces ("parts"): 'head' (the project's settings, lists, notes...) and one per
-- day ('log:<id>'). Every change gets the next number (seq), so each device asks for "everything after N".
-- Private things (crew phone numbers, emails, Employee / BP / DISN numbers) are never sent by the app.

create table if not exists public.shared_projects (
  id text primary key,
  owner uuid not null references auth.users (id) on delete cascade,
  name text not null default '',
  code text not null unique,
  created_at timestamptz not null default now()
);

create table if not exists public.project_members (
  project_id text not null references public.shared_projects (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  name text not null default '',
  phone text not null default '',
  email text not null default '',
  joined_at timestamptz not null default now(),
  primary key (project_id, user_id)
);
create index if not exists project_members_user on public.project_members (user_id);

create sequence if not exists public.dwf_seq;

create table if not exists public.project_parts (
  project_id text not null references public.shared_projects (id) on delete cascade,
  part text not null,
  data jsonb,
  version int not null default 1,
  deleted boolean not null default false,
  seq bigint not null default nextval('public.dwf_seq'),
  updated_by uuid,
  updated_at timestamptz not null default now(),
  primary key (project_id, part)
);
create index if not exists project_parts_seq on public.project_parts (seq);

alter table public.shared_projects enable row level security;
alter table public.project_members enable row level security;
alter table public.project_parts enable row level security;
revoke all on public.shared_projects, public.project_members, public.project_parts from anon, authenticated;
revoke all on sequence public.dwf_seq from anon, authenticated;

-- ---------------------------------------------------------------- helpers

-- Signed in and allowed to use the app (admin, or approved and not run out).
create or replace function public.dwf_active() returns boolean
language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null and (
    exists (select 1 from public.admins where user_id = auth.uid())
    or exists (select 1 from public.members where user_id = auth.uid() and not removed and expires_at > now()));
$$;

create or replace function public.dwf_need_active() returns void
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not_signed_in'; end if;
  if not public.dwf_active() then raise exception 'not_approved'; end if;
end $$;

create or replace function public.dwf_is_member(p_project text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.project_members where project_id = p_project and user_id = auth.uid());
$$;

create or replace function public.dwf_need_member(p_project text) returns void
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.dwf_need_active();
  if not public.dwf_is_member(p_project) then raise exception 'not_member'; end if;
end $$;

create or replace function public.dwf_need_owner(p_project text) returns void
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.dwf_need_active();
  if not exists (select 1 from public.shared_projects where id = p_project and owner = auth.uid()) then
    raise exception 'not_owner';
  end if;
end $$;

-- A join code like K7PM4QXA (no 0/O, 1/I/L), shown as K7PM-4QXA.
create or replace function public.dwf_new_code_text() returns text
language plpgsql volatile security definer set search_path = '' as $$
declare
  chars text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  c text;
begin
  loop
    c := '';
    for i in 1..8 loop
      c := c || substr(chars, 1 + floor(random() * length(chars))::int, 1);
    end loop;
    exit when not exists (select 1 from public.shared_projects where code = c);
  end loop;
  return c;
end $$;

-- Your name / phone from your profile, your email from your account.
create or replace function public.dwf_member_upsert(p_project text, p_name text, p_phone text) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  insert into public.project_members (project_id, user_id, name, phone, email)
  values (p_project, auth.uid(), coalesce(p_name, ''), coalesce(p_phone, ''),
          coalesce((select email from auth.users where id = auth.uid()), ''))
  on conflict (project_id, user_id) do update set name = excluded.name, phone = excluded.phone, email = excluded.email;
end $$;

-- ---------------------------------------------------------------- the app calls these

-- Starts sharing one of your projects; you are its owner. Returns its code (again, if already shared).
create or replace function public.dwf_share_project(p_project text, p_title text, p_name text, p_phone text)
returns json language plpgsql volatile security definer set search_path = '' as $$
declare
  sp public.shared_projects;
begin
  perform public.dwf_need_active();
  select * into sp from public.shared_projects where id = p_project;
  if found and sp.owner <> auth.uid() then
    if public.dwf_is_member(p_project) then return json_build_object('id', sp.id, 'owner', false); end if;
    raise exception 'taken';
  end if;
  if not found then
    insert into public.shared_projects (id, owner, name, code)
    values (p_project, auth.uid(), coalesce(p_title, ''), public.dwf_new_code_text()) returning * into sp;
  end if;
  perform public.dwf_member_upsert(p_project, p_name, p_phone);
  return json_build_object('id', sp.id, 'owner', true, 'code', sp.code);
end $$;

-- Joins the project with that code. Returns its id and name.
create or replace function public.dwf_join_project(p_code text, p_name text, p_phone text)
returns json language plpgsql volatile security definer set search_path = '' as $$
declare
  sp public.shared_projects;
begin
  perform public.dwf_need_active();
  select * into sp from public.shared_projects
  where code = upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
  if not found then raise exception 'bad_code'; end if;
  perform public.dwf_member_upsert(sp.id, p_name, p_phone);
  return json_build_object('id', sp.id, 'name', sp.name, 'owner', sp.owner = auth.uid());
end $$;

-- Saves one part if nobody changed it since p_version (0 = new). Otherwise returns the newer one to merge.
create or replace function public.dwf_push(p_project text, p_part text, p_data jsonb, p_version int,
                                           p_deleted boolean default false)
returns json language plpgsql volatile security definer set search_path = '' as $$
declare
  r public.project_parts;
begin
  perform public.dwf_need_member(p_project);
  select * into r from public.project_parts where project_id = p_project and part = p_part for update;
  if not found then
    if coalesce(p_version, 0) <> 0 then
      -- It was there before and is gone (stopped sharing and shared again): start it fresh.
      null;
    end if;
    insert into public.project_parts (project_id, part, data, version, deleted, updated_by)
    values (p_project, p_part, p_data, 1, coalesce(p_deleted, false), auth.uid()) returning * into r;
    return json_build_object('ok', true, 'version', r.version, 'seq', r.seq);
  end if;
  if r.version <> coalesce(p_version, 0) then
    return json_build_object('ok', false, 'version', r.version, 'seq', r.seq, 'data', r.data, 'deleted', r.deleted);
  end if;
  update public.project_parts
  set data = p_data, version = r.version + 1, deleted = coalesce(p_deleted, false),
      seq = nextval('public.dwf_seq'), updated_by = auth.uid(), updated_at = now()
  where project_id = p_project and part = p_part returning * into r;
  if p_part = 'head' and p_data ? 'name' then
    update public.shared_projects set name = p_data ->> 'name' where id = p_project;
  end if;
  return json_build_object('ok', true, 'version', r.version, 'seq', r.seq);
end $$;

-- Everything changed after p_since in your projects, and the list of your shared projects.
-- p_new: projects joined on this device that need every part (not only changes).
create or replace function public.dwf_pull(p_since bigint, p_new text[] default '{}')
returns json language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.dwf_need_active();
  return json_build_object(
    'projects', coalesce((
      select json_agg(json_build_object('id', s.id, 'name', s.name, 'owner', s.owner = auth.uid(),
                                        'code', case when s.owner = auth.uid() then s.code end))
      from public.shared_projects s join public.project_members m on m.project_id = s.id and m.user_id = auth.uid()),
      '[]'::json),
    'parts', coalesce((
      select json_agg(json_build_object('project', p.project_id, 'part', p.part, 'data', p.data,
                                        'version', p.version, 'deleted', p.deleted, 'seq', p.seq) order by p.seq)
      from public.project_parts p join public.project_members m on m.project_id = p.project_id and m.user_id = auth.uid()
      where p.seq > coalesce(p_since, 0) or p.project_id = any (coalesce(p_new, '{}'))),
      '[]'::json),
    'seq', (select coalesce(max(seq), 0) from public.project_parts p
            join public.project_members m on m.project_id = p.project_id and m.user_id = auth.uid()));
end $$;

-- The project's directory: its members with the phone and email from their own profile.
create or replace function public.dwf_project_members(p_project text)
returns json language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.dwf_need_member(p_project);
  return coalesce((
    select json_agg(json_build_object('user_id', m.user_id, 'name', m.name, 'phone', m.phone, 'email', m.email,
                                      'joined_at', m.joined_at, 'owner', s.owner = m.user_id,
                                      'me', m.user_id = auth.uid()) order by s.owner <> m.user_id, m.name)
    from public.project_members m join public.shared_projects s on s.id = m.project_id
    where m.project_id = p_project), '[]'::json);
end $$;

-- Your name and phone changed: update them in every project you are in.
create or replace function public.dwf_update_me(p_name text, p_phone text) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  perform public.dwf_need_active();
  update public.project_members
  set name = coalesce(p_name, name), phone = coalesce(p_phone, phone),
      email = coalesce((select email from auth.users where id = auth.uid()), email)
  where user_id = auth.uid();
end $$;

-- Owner: a new join code (the old one stops working).
create or replace function public.dwf_new_code(p_project text) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  c text;
begin
  perform public.dwf_need_owner(p_project);
  c := public.dwf_new_code_text();
  update public.shared_projects set code = c where id = p_project;
  return json_build_object('code', c);
end $$;

-- Owner: removes someone from the project (not yourself).
create or replace function public.dwf_remove_member(p_project text, p_user uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  perform public.dwf_need_owner(p_project);
  if p_user = auth.uid() then raise exception 'not_yourself'; end if;
  delete from public.project_members where project_id = p_project and user_id = p_user;
end $$;

-- Leaves a project. If the owner leaves, the project stops being shared (everyone keeps their own copy).
create or replace function public.dwf_leave_project(p_project text) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not_signed_in'; end if;
  if exists (select 1 from public.shared_projects where id = p_project and owner = auth.uid()) then
    delete from public.shared_projects where id = p_project;
  else
    delete from public.project_members where project_id = p_project and user_id = auth.uid();
  end if;
end $$;

revoke execute on all functions in schema public from public, anon;
grant execute on function public.dwf_share_project(text, text, text, text), public.dwf_join_project(text, text, text),
  public.dwf_push(text, text, jsonb, int, boolean), public.dwf_pull(bigint, text[]),
  public.dwf_project_members(text), public.dwf_update_me(text, text), public.dwf_new_code(text),
  public.dwf_remove_member(text, uuid), public.dwf_leave_project(text), public.dwf_is_member(text)
  to authenticated;
-- (setup.sql's functions keep their grants; this line only adds the new ones.)
grant execute on function public.dwf_status(), public.dwf_redeem(text, text, text), public.dwf_claim_admin(),
  public.dwf_delete_my_account(), public.dwf_admin_set_password(text), public.dwf_admin_members(),
  public.dwf_admin_settings(), public.dwf_admin_set_default_years(int), public.dwf_admin_set_years(uuid, int),
  public.dwf_admin_set_removed(uuid, boolean) to authenticated;

-- ---------------------------------------------------------------- photos and documents
-- Kept in the private storage bucket "project-files", in a folder per project. Only its members can read or add.
insert into storage.buckets (id, name, public) values ('project-files', 'project-files', false)
on conflict (id) do nothing;

drop policy if exists "dwf members read files" on storage.objects;
create policy "dwf members read files" on storage.objects for select to authenticated
  using (bucket_id = 'project-files' and public.dwf_is_member((storage.foldername(name))[1]));

drop policy if exists "dwf members add files" on storage.objects;
create policy "dwf members add files" on storage.objects for insert to authenticated
  with check (bucket_id = 'project-files' and public.dwf_is_member((storage.foldername(name))[1]));
