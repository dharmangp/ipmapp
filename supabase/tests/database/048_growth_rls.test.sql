-- Stage 7A visibility: a client-only member reads nothing from firm tables; staff and designer-clients still do;
-- portal clients read only plain project photos and sent approval files; leads need leads.manage.
begin;
select plan(13);

select tests.create_user('adm@x.in');
select tests.create_user('pm@x.in');
select tests.create_user('se@x.in');
select tests.create_user('cleo@x.in');
select tests.create_user('dev@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'pm@x.in', null, '{project_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select public.invite_member(current_setting('t.f')::uuid, 'cleo@x.in', null, '{client}');
select public.invite_member(current_setting('t.f')::uuid, 'dev@x.in', null, '{designer,client}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-11-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid,
  array[tests.get_user_id('se@x.in'), tests.get_user_id('pm@x.in'), tests.get_user_id('cleo@x.in'), tests.get_user_id('dev@x.in')]);
select tests.clear_authentication();

-- Seed one row in several project-scoped firm tables.
select set_config('t.a', (select id::text from public.activities where project_id = current_setting('t.p')::uuid order by position limit 1), true);
insert into public.issues (id, firm_id, project_id, title) values ('00000000-0000-0000-0000-0000000000a1', current_setting('t.f')::uuid, current_setting('t.p')::uuid, 'Leak');
insert into public.variations (firm_id, project_id, title, amount_paise) values (current_setting('t.f')::uuid, current_setting('t.p')::uuid, 'Extra shelf', 500000);
insert into public.project_files (firm_id, project_id, kind, path, name, size_bytes) values
  (current_setting('t.f')::uuid, current_setting('t.p')::uuid, 'photo', current_setting('t.f') || '/projects/' || current_setting('t.p') || '/plain.jpg', 'plain.jpg', 10);
insert into public.project_files (firm_id, project_id, kind, path, name, size_bytes, issue_id) values
  (current_setting('t.f')::uuid, current_setting('t.p')::uuid, 'photo', current_setting('t.f') || '/projects/' || current_setting('t.p') || '/issue.jpg', 'issue.jpg', 10,
   '00000000-0000-0000-0000-0000000000a1');
insert into public.dprs (firm_id, project_id, date) values (current_setting('t.f')::uuid, current_setting('t.p')::uuid, current_date - 1);
insert into public.transport_requests (firm_id, number, project_id, kind, status, title, needed_on)
values (current_setting('t.f')::uuid, 1, current_setting('t.p')::uuid, 'machine', 'draft', 'Mixer', current_date + 1);
insert into public.expenses (id, firm_id, project_id, cost_head_id, amount_paise, spent_on, description, status) values
  (gen_random_uuid(), current_setting('t.f')::uuid, current_setting('t.p')::uuid,
   (select id from public.cost_heads where firm_id = current_setting('t.f')::uuid limit 1), 150000, current_date, 'Hire', 'approved');
insert into public.leads (id, firm_id, name, phone) values ('00000000-0000-0000-0000-0000000000b1', current_setting('t.f')::uuid, 'Mrs Kapoor', '+919820012345');
insert into public.approval_items (id, firm_id, project_id, title, category, status) values
  ('00000000-0000-0000-0000-0000000000c1', current_setting('t.f')::uuid, current_setting('t.p')::uuid, 'Laminate', 'laminate', 'draft'),
  ('00000000-0000-0000-0000-0000000000c2', current_setting('t.f')::uuid, current_setting('t.p')::uuid, 'Tile', 'tile', 'pending');
insert into public.approval_options (id, firm_id, item_id, revision, label, position) values
  ('00000000-0000-0000-0000-0000000000d1', current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000c1', 1, 'A', 1),
  ('00000000-0000-0000-0000-0000000000d2', current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000c2', 1, 'B', 1);
insert into public.approval_option_files (firm_id, option_id, path, name) values
  (current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000d1',
   current_setting('t.f') || '/projects/' || current_setting('t.p') || '/approvals/c1/a.jpg', 'a.jpg'),
  (current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000d2',
   current_setting('t.f') || '/projects/' || current_setting('t.p') || '/approvals/c2/b.jpg', 'b.jpg');

-- Rows the caller can read in projects plus every public table with a project_id column.
create function pg_temp.project_rows() returns int language plpgsql as $$
declare
  t record;
  n int;
  total int := (select count(*) from public.projects);
begin
  for t in select c.table_name from information_schema.columns c join information_schema.tables x
             on x.table_schema = c.table_schema and x.table_name = c.table_name and x.table_type = 'BASE TABLE'
           where c.table_schema = 'public' and c.column_name = 'project_id' loop
    continue when not has_any_column_privilege('authenticated', format('public.%I', t.table_name), 'select');
    execute format('select count(*) from public.%I', t.table_name) into n;
    total := total + n;
  end loop;
  return total;
end $$;
grant execute on function pg_temp.project_rows() to authenticated;

select tests.authenticate_as(tests.get_user_id('cleo@x.in'));
select is(pg_temp.project_rows(), 0, 'client-only member reads nothing from firm tables');
select is(public.is_portal_client(current_setting('t.p')::uuid), true, 'Cleo is a portal client of Sharma');
select is(public.can_access_project_file(current_setting('t.f') || '/projects/' || current_setting('t.p') || '/plain.jpg', 'read'), true,
  'portal client reads a plain project photo');
select is(public.can_access_project_file(current_setting('t.f') || '/projects/' || current_setting('t.p') || '/issue.jpg', 'read'), false,
  'but not an issue photo');
select is(public.can_access_project_file(current_setting('t.f') || '/projects/' || current_setting('t.p') || '/approvals/c1/a.jpg', 'read'), false,
  'nor a draft approval''s file');
select is(public.can_access_project_file(current_setting('t.f') || '/projects/' || current_setting('t.p') || '/approvals/c2/b.jpg', 'read'), true,
  'a sent approval''s file is readable');
select is(public.can_access_project_file(current_setting('t.f') || '/projects/' || current_setting('t.p') || '/plain.jpg', 'write'), false,
  'portal clients do not upload project files');

select tests.authenticate_as(tests.get_user_id('se@x.in'));
select ok((select count(*) from public.projects) = 1 and (select count(*) from public.activities) > 0, 'site engineer still sees Sharma');
select is(public.is_portal_client(current_setting('t.p')::uuid), false, 'Sunil is not a portal client');
select is((select count(*)::int from public.leads), 0, 'leads need leads.manage');

select tests.authenticate_as(tests.get_user_id('dev@x.in'));
select is((select count(*)::int from public.projects), 1, 'designer who is also a client keeps the firm view');

select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select is((select count(*)::int from public.leads), 1, 'the PM reads leads');
select is((select count(*)::int from public.approval_items), 2, 'the PM reads approval items');

select * from finish();
rollback;
