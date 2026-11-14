import assert from 'node:assert/strict';
import { readFile, readdir } from 'node:fs/promises';
import { createRequire } from 'node:module';
const { PGlite } = createRequire(import.meta.url)('@electric-sql/pglite');

const root = new URL('../../', import.meta.url);
const db = new PGlite();
try {
  // Minimal Supabase platform schema; application migrations run unchanged.
  await db.exec(`
    create role anon nologin;
    create role authenticated nologin;
    create role service_role nologin bypassrls;
    create schema auth;
    create table auth.users(id uuid primary key, email text, raw_user_meta_data jsonb,
      aud text, role text, is_anonymous boolean default false);
    create function auth.uid() returns uuid language sql stable as $$
      select coalesce(nullif(current_setting('request.jwt.claim.sub',true),''),
        nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub')::uuid $$;
    grant usage on schema public,auth to anon,authenticated,service_role;
    alter default privileges in schema public grant all on tables to anon,authenticated,service_role;
    create function public.rls_auto_enable() returns event_trigger
      language plpgsql security definer set search_path = pg_catalog as $$ begin end $$;
    create schema storage;
    create table storage.buckets(id text primary key,name text,public boolean,
      file_size_limit bigint,allowed_mime_types text[]);
    create table storage.objects(id uuid primary key default gen_random_uuid(),
      bucket_id text references storage.buckets(id),name text,owner uuid,owner_id text,metadata jsonb);
    alter table storage.objects enable row level security;
    create function storage.foldername(text) returns text[] language sql immutable as $$
      select (string_to_array($1,'/'))[1:array_length(string_to_array($1,'/'),1)-1] $$;
    create function storage.filename(text) returns text language sql immutable as $$
      select (string_to_array($1,'/'))[array_length(string_to_array($1,'/'),1)] $$;
    grant usage on schema storage to authenticated;
    grant all on storage.objects to authenticated;
    grant usage on schema storage to anon;
    grant select on storage.objects to anon;
  `);
  const migrations = (await readdir(new URL('supabase/migrations/',root))).filter(x => x.endsWith('.sql')).sort();
  for (const name of migrations) {
    await db.exec(await readFile(new URL(`supabase/migrations/${name}`,root),'utf8'));
  }
  for (const name of ['cloud_ownership.sql','cloud_records.sql','avatar_ownership.sql','account_deletion.sql']) {
    await db.exec(await readFile(new URL(`supabase/tests/${name}`,root),'utf8'));
  }
  const result = await db.query('select count(*)::int as users from auth.users');
  assert.equal(result.rows[0].users,0,'Test users must be rolled back');
  console.log(`PASS: ${migrations.length} migrations; ownership, cloud, avatar and deletion checks. No retained test users.`);
} catch (error) {
  console.error(`Database check failed: ${error.message}`);
  process.exitCode = 1;
} finally { await db.close(); }
