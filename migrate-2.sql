-- Đăng Group · cập nhật 2: kiểu bài (nền màu) + cách Claude đăng cho từng tài khoản
alter table public.posts    add column if not exists bg text not null default '';
alter table public.accounts add column if not exists claude_via text not null default 'extension';
alter table public.accounts add column if not exists browser_name text not null default '';
alter table public.accounts drop constraint if exists accounts_claude_via_check;
alter table public.accounts add constraint accounts_claude_via_check check (claude_via in ('extension','screen'));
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
