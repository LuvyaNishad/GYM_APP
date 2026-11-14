-- Deletion is self-service: neither RPC accepts a target user ID.
create table public.account_deletions (
  user_id uuid primary key references auth.users(id) on delete cascade,
  requested_at timestamptz not null default now()
);
alter table public.account_deletions enable row level security;
revoke all on public.account_deletions from public, anon, authenticated;

create function public.account_allows_writes() returns boolean
language plpgsql security definer set search_path = '' as $$
declare deleting_user uuid := auth.uid();
begin
  if deleting_user is null then return false; end if;
  -- Share the cloud-batch lock, including storage writes on other devices.
  perform pg_advisory_xact_lock(hashtextextended('cloud-owner/' || deleting_user::text, 0));
  return exists(select 1 from auth.users where id = deleting_user)
    and not exists(select 1 from public.account_deletions where user_id = deleting_user);
end; $$;
revoke all on function public.account_allows_writes() from public, anon;
grant execute on function public.account_allows_writes() to authenticated;

create function public.guard_account_deletion() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform pg_advisory_xact_lock(hashtextextended('cloud-owner/' || new.user_id::text, 0));
  if exists(select 1 from public.account_deletions where user_id = new.user_id) then
    raise exception 'Account deletion is pending' using errcode = '55000';
  end if;
  return new;
end; $$;
revoke all on function public.guard_account_deletion() from public, anon, authenticated;
create trigger guard_cloud_record_deletion before insert or update on public.cloud_records
  for each row execute function public.guard_account_deletion();
create trigger guard_cloud_mutation_deletion before insert or update on public.cloud_mutations
  for each row execute function public.guard_account_deletion();

create policy avatars_live_account_insert on storage.objects as restrictive
  for insert to authenticated with check
  (bucket_id <> 'avatars' or public.account_allows_writes());
create policy avatars_live_account_update on storage.objects as restrictive
  for update to authenticated using
  (bucket_id <> 'avatars' or public.account_allows_writes()) with check
  (bucket_id <> 'avatars' or public.account_allows_writes());

create function public.begin_account_deletion() returns void
language plpgsql security definer set search_path = '' as $$
declare deleting_user uuid := auth.uid();
begin
  if deleting_user is null then raise exception 'Sign in required' using errcode = '28000'; end if;
  perform pg_advisory_xact_lock(hashtextextended('cloud-owner/' || deleting_user::text, 0));
  -- An already-deleted owner makes a lost-response retry harmless.
  if not exists(select 1 from auth.users where id = deleting_user) then return; end if;
  insert into public.account_deletions(user_id) values(deleting_user) on conflict do nothing;
end; $$;

create function public.complete_account_deletion() returns boolean
language plpgsql security definer set search_path = '' as $$
declare deleting_user uuid := auth.uid();
begin
  if deleting_user is null then raise exception 'Sign in required' using errcode = '28000'; end if;
  perform pg_advisory_xact_lock(hashtextextended('cloud-owner/' || deleting_user::text, 0));
  if not exists(select 1 from auth.users where id = deleting_user) then return true; end if;
  if not exists(select 1 from public.account_deletions where user_id = deleting_user) then
    raise exception 'Begin deletion first' using errcode = '55000';
  end if;
  -- Blob removal must use the Storage API, never DELETE storage.objects.
  if exists(select 1 from storage.objects where bucket_id = 'avatars'
      and (storage.foldername(name))[1] = deleting_user::text) then
    raise exception 'Picture cleanup is pending' using errcode = '55000';
  end if;
  delete from auth.users where id = deleting_user;
  return true;
end; $$;
revoke all on function public.begin_account_deletion() from public, anon;
revoke all on function public.complete_account_deletion() from public, anon;
grant execute on function public.begin_account_deletion() to authenticated;
grant execute on function public.complete_account_deletion() to authenticated;
