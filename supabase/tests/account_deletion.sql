begin;
select set_config('storage.allow_delete_query', 'true', true);
insert into auth.users(id,email) values
 ('00000000-0000-4000-8000-000000000001','delete@example.invalid'),
 ('00000000-0000-4000-8000-000000000002','keep@example.invalid');
insert into public.cloud_records(user_id,collection,record_key,data,revision) values
 ('00000000-0000-4000-8000-000000000001','workouts','delete','{"name":"Delete"}',1),
 ('00000000-0000-4000-8000-000000000002','workouts','keep','{"name":"Keep"}',1);
insert into storage.objects(bucket_id,name) values
 ('avatars','00000000-0000-4000-8000-000000000001/00000000-0000-4000-8000-000000000001.jpg');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
do $$ begin
  if has_function_privilege('anon','public.complete_account_deletion()','execute') then
    raise exception 'Anonymous role must not be able to delete accounts';
  end if;
  begin
    perform public.complete_account_deletion();
    raise exception 'Deletion completed without confirmation';
  exception when sqlstate '55000' then null; end;
end $$;
select public.begin_account_deletion();
select public.begin_account_deletion();
do $$ begin
  if public.account_allows_writes() then raise exception 'Pending account can write'; end if;
  begin
    perform public.complete_account_deletion();
    raise exception 'Deletion completed before picture cleanup';
  exception when sqlstate '55000' then null; end;
  begin
    insert into storage.objects(bucket_id,name) values
      ('avatars','00000000-0000-4000-8000-000000000001/00000000-0000-4000-8000-000000000003.jpg');
    raise exception 'Pending account can upload pictures';
  exception when insufficient_privilege then null; end;
  begin
    perform public.apply_cloud_changes('00000000-0000-4000-8000-000000000001',
      '[{"mutation_id":"00000000-0000-4000-8000-000000000009","collection":"workouts","record_key":"late","expected_revision":0,"data":{"name":"Late"}}]');
    raise exception 'Pending account can upload a workout';
  exception when sqlstate '55000' then null; end;
end $$;
-- Stand-in for a successful Storage API deletion; no real objects are involved.
delete from storage.objects where bucket_id='avatars';
select public.complete_account_deletion();
select public.complete_account_deletion();
do $$ begin
  if public.account_allows_writes() then raise exception 'Deleted JWT can write'; end if;
end $$;
reset role;
do $$ begin
  if exists(select 1 from auth.users where id='00000000-0000-4000-8000-000000000001')
    or exists(select 1 from public.cloud_records where user_id='00000000-0000-4000-8000-000000000001') then
    raise exception 'Deleted owner data remains';
  end if;
  if not exists(select 1 from auth.users where id='00000000-0000-4000-8000-000000000002')
    or not exists(select 1 from public.cloud_records where user_id='00000000-0000-4000-8000-000000000002') then
    raise exception 'Another owner was affected';
  end if;
end $$;
rollback;
