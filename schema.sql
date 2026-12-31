-- =====================================================================
--  ANZ Đăng Group — cơ sở dữ liệu (Supabase)
--  Dán toàn bộ file này vào Supabase → SQL Editor → Run (chạy 1 lần).
--  Chạy lại nhiều lần vẫn an toàn.
-- =====================================================================
create extension if not exists pgcrypto;
create schema if not exists private;

-- ---------- bảng ----------
create table if not exists public.members (
  email text primary key check (email = lower(email)),
  name text not null default '',
  role text not null default 'staff' check (role in ('admin','staff')),
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.accounts (          -- 1 tài khoản Facebook = 1 profile Chrome
  id uuid primary key default gen_random_uuid(),
  name text not null,
  chrome_profile text not null default '',
  mode text not null default 'manual' check (mode in ('manual','claude')),
  max_per_day int,                                    -- để trống = theo rule chung
  note text not null default '',
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.groups (
  id uuid primary key default gen_random_uuid(),
  account_id uuid not null references public.accounts(id) on delete cascade,
  name text not null default '',
  url text not null,
  kind text not null default 'others' check (kind in ('others','own')),
  tags text not null default '',
  note text not null default '',
  active boolean not null default true,
  last_posted_at timestamptz,
  created_at timestamptz not null default now(),
  unique (account_id, url)
);
create index if not exists groups_account_idx on public.groups(account_id);

create table if not exists public.posts (
  id uuid primary key default gen_random_uuid(),
  title text not null default '',
  body text not null default '',
  openers jsonb not null default '[]'::jsonb,         -- các câu mở đầu khác nhau, xoay vòng theo group
  images jsonb not null default '[]'::jsonb,          -- link ảnh
  archived boolean not null default false,
  created_by text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.slots (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.posts(id) on delete cascade,
  group_id uuid not null references public.groups(id) on delete cascade,
  account_id uuid not null references public.accounts(id) on delete cascade,
  at timestamptz not null,
  opener int not null default 0,
  status text not null default 'planned'
    check (status in ('planned','approved','posted','pending_review','failed','skipped')),
  posted_at timestamptz,
  post_url text not null default '',
  note text not null default '',
  updated_at timestamptz not null default now()
);
create index if not exists slots_at_idx on public.slots(at);
create index if not exists slots_post_idx on public.slots(post_id);
create index if not exists slots_group_idx on public.slots(group_id);
create index if not exists slots_account_idx on public.slots(account_id);

create table if not exists public.settings (
  id int primary key default 1 check (id = 1),
  rule jsonb not null default '{"maxPerDay":8,"gapMin":25,"gapMax":45,"startHour":8,"endHour":21,"sameGroupDays":3,"tz":"Asia/Ho_Chi_Minh"}'::jsonb,
  runner_hint text not null default '',
  updated_at timestamptz not null default now()
);
insert into public.settings(id) values (1) on conflict do nothing;

-- mã cho Claude (bản đăng hộ) — chỉ đọc được qua hàm bên dưới, không lộ ra trình duyệt
create table if not exists private.runner (id int primary key default 1 check (id = 1), secret text not null);
insert into private.runner(id, secret) values (1, encode(gen_random_bytes(24), 'hex')) on conflict do nothing;

-- cập nhật 2: kiểu bài + cách Claude đăng
alter table public.posts    add column if not exists bg text not null default '';
alter table public.accounts add column if not exists claude_via text not null default 'extension';
alter table public.accounts add column if not exists browser_name text not null default '';
alter table public.accounts drop constraint if exists accounts_claude_via_check;
alter table public.accounts add constraint accounts_claude_via_check check (claude_via in ('extension','screen'));

-- ---------- quyền ----------
create or replace function private.me_email() returns text language sql stable security definer set search_path = '' as
$$ select lower(coalesce(auth.jwt()->>'email','')) $$;
create or replace function private.is_member() returns boolean language sql stable security definer set search_path = '' as
$$ select exists(select 1 from public.members m where m.email = private.me_email() and m.active) $$;
create or replace function private.is_admin() returns boolean language sql stable security definer set search_path = '' as
$$ select exists(select 1 from public.members m where m.email = private.me_email() and m.active and m.role = 'admin') $$;
grant usage on schema private to authenticated;
grant execute on function private.me_email(), private.is_member(), private.is_admin() to authenticated;

alter table public.members  enable row level security;
alter table public.accounts enable row level security;
alter table public.groups   enable row level security;
alter table public.posts    enable row level security;
alter table public.slots    enable row level security;
alter table public.settings enable row level security;
revoke all on public.members, public.accounts, public.groups, public.posts, public.slots, public.settings from anon;
grant select, insert, update, delete on public.members, public.accounts, public.groups, public.posts, public.slots, public.settings to authenticated;

drop policy if exists m_read on public.members;   create policy m_read  on public.members for select to authenticated using (private.is_member());
drop policy if exists m_write on public.members;  create policy m_write on public.members for all    to authenticated using (private.is_admin()) with check (private.is_admin());
drop policy if exists s_read on public.settings;  create policy s_read  on public.settings for select to authenticated using (private.is_member());
drop policy if exists s_write on public.settings; create policy s_write on public.settings for update to authenticated using (private.is_admin()) with check (private.is_admin());
do $$ declare t text; begin
  foreach t in array array['accounts','groups','posts','slots'] loop
    execute format('drop policy if exists %1$s_all on public.%1$s', t);
    execute format('create policy %1$s_all on public.%1$s for all to authenticated using (private.is_member()) with check (private.is_member())', t);
  end loop;
end $$;

create or replace function public.whoami() returns json language sql stable security definer set search_path = '' as
$$ select json_build_object('email', private.me_email(),
   'member', private.is_member(), 'admin', private.is_admin(),
   'name', (select m.name from public.members m where m.email = private.me_email())) $$;
revoke execute on function public.whoami() from public, anon;
grant execute on function public.whoami() to authenticated;

-- ---------- tự động ----------
create or replace function private.touch() returns trigger language plpgsql set search_path = '' as
$$ begin new.updated_at = now(); return new; end $$;
drop trigger if exists posts_touch on public.posts; create trigger posts_touch before update on public.posts for each row execute function private.touch();
drop trigger if exists slots_touch on public.slots; create trigger slots_touch before update on public.slots for each row execute function private.touch();

create or replace function private.slot_posted() returns trigger language plpgsql security definer set search_path = '' as
$$ begin
  if new.status in ('posted','pending_review') and (old.status is distinct from new.status) then
    new.posted_at = coalesce(new.posted_at, now());
    update public.groups set last_posted_at = new.posted_at where id = new.group_id;
  end if;
  return new;
end $$;
drop trigger if exists slots_posted on public.slots;
create trigger slots_posted before update on public.slots for each row execute function private.slot_posted();

-- ---------- hàm cho Claude đăng hộ (dùng mã runner, không cần đăng nhập) ----------
create or replace function public.runner_queue(p_secret text, p_date date default null) returns json
language plpgsql stable security definer set search_path = '' as $$
declare d date; tz text;
begin
  if p_secret is null or p_secret <> (select secret from private.runner where id = 1) then raise exception 'sai mã runner'; end if;
  tz := coalesce((select rule->>'tz' from public.settings where id = 1), 'Asia/Ho_Chi_Minh');
  d := coalesce(p_date, (now() at time zone tz)::date);
  return coalesce((select json_agg(json_build_object(
      'id', s.id, 'at', s.at, 'at_local', to_char(s.at at time zone tz, 'HH24:MI'), 'status', s.status,
      'account', a.name, 'chrome_profile', a.chrome_profile, 'mode', a.mode,
      'claude_via', a.claude_via, 'browser_name', coalesce(nullif(a.browser_name,''), a.name),
      'group', g.name, 'group_url', g.url, 'group_kind', g.kind,
      'post_title', p.title, 'bg', p.bg,
      'text', trim(both from coalesce(p.openers->>(s.opener), '') || case when coalesce(p.openers->>(s.opener),'') <> '' then E'\n\n' else '' end || p.body),
      'images', p.images, 'note', s.note) order by s.at)
    from public.slots s join public.accounts a on a.id = s.account_id join public.groups g on g.id = s.group_id join public.posts p on p.id = s.post_id
    where (s.at at time zone tz)::date = d and a.mode = 'claude' and a.active), '[]'::json);
end $$;

create or replace function public.runner_mark(p_secret text, p_id uuid, p_status text, p_note text default '', p_post_url text default '') returns json
language plpgsql security definer set search_path = '' as $$
begin
  if p_secret is null or p_secret <> (select secret from private.runner where id = 1) then raise exception 'sai mã runner'; end if;
  if p_status not in ('approved','posted','pending_review','failed','skipped') then raise exception 'trạng thái không hợp lệ'; end if;
  update public.slots set status = p_status, note = coalesce(nullif(p_note,''), note), post_url = coalesce(nullif(p_post_url,''), post_url) where id = p_id;
  return json_build_object('ok', found);
end $$;

-- dời các slot lỗi / bỏ qua sang ngày khác do giao diện làm; hàm này chỉ cho admin xem mã runner
create or replace function public.runner_secret() returns text language sql stable security definer set search_path = '' as
$$ select case when private.is_admin() then (select secret from private.runner where id = 1) end $$;
revoke execute on function public.runner_queue(text, date), public.runner_mark(text, uuid, text, text, text) from public;
grant execute on function public.runner_queue(text, date), public.runner_mark(text, uuid, text, text, text) to anon, authenticated;
revoke execute on function public.runner_secret() from public, anon;
grant execute on function public.runner_secret() to authenticated;

-- ---------- admin đầu tiên ----------
insert into public.members(email, name, role) values
  ('quyenanhkt.207@gmail.com', 'Quyền Anh', 'admin'),
  ('phankimquyenanh@gmail.com', 'Quyền Anh (acc 2)', 'admin')
on conflict (email) do nothing;
