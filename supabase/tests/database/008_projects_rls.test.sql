-- Project-level visibility: firm-wide roles see every project; others only projects they belong to.
begin;
select plan(17);

-- Users
select tests.create_user('a@f.in');   -- admin F
select tests.create_user('ac@f.in');  -- accountant F
select tests.create_user('se1@f.in'); -- site engineer on P1
select tests.create_user('se2@f.in'); -- site engineer, no project
select tests.create_user('c@f.in');   -- contractor on P1
select tests.create_user('cl@f.in');  -- client, no project
select tests.create_user('b@g.in');   -- admin G

insert into public.firms (id, name) values
  ('00000000-0000-0000-0000-00000000000f', 'Firm F'),
  ('00000000-0000-0000-0000-00000000000a', 'Firm G');
insert into public.firm_memberships (firm_id, user_id, roles) values
  ('00000000-0000-0000-0000-00000000000f', tests.get_user_id('a@f.in'), '{admin}'),
  ('00000000-0000-0000-0000-00000000000f', tests.get_user_id('ac@f.in'), '{accountant}'),
  ('00000000-0000-0000-0000-00000000000f', tests.get_user_id('se1@f.in'), '{site_engineer}'),
  ('00000000-0000-0000-0000-00000000000f', tests.get_user_id('se2@f.in'), '{site_engineer}'),
  ('00000000-0000-0000-0000-00000000000f', tests.get_user_id('c@f.in'), '{contractor}'),
  ('00000000-0000-0000-0000-00000000000f', tests.get_user_id('cl@f.in'), '{client}'),
  ('00000000-0000-0000-0000-00000000000a', tests.get_user_id('b@g.in'), '{admin}');

-- Projects P1, P2 (firm F) and PG (firm G)
insert into public.projects (id, firm_id, name, start_date) values
  ('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-00000000000f', 'P1', '2026-12-01'),
  ('00000000-0000-0000-0000-0000000000a2', '00000000-0000-0000-0000-00000000000f', 'P2', '2026-12-01'),
  ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-00000000000a', 'PG', '2026-12-01');
insert into public.project_members (firm_id, project_id, user_id) values
  ('00000000-0000-0000-0000-00000000000f', '00000000-0000-0000-0000-0000000000a1', tests.get_user_id('se1@f.in')),
  ('00000000-0000-0000-0000-00000000000f', '00000000-0000-0000-0000-0000000000a1', tests.get_user_id('c@f.in')),
  ('00000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000b1', tests.get_user_id('b@g.in'));

-- One row in every project-scoped table for P1 and for PG.
do $$
declare
  r record;
  v_phase uuid; v_a1 uuid; v_a2 uuid; v_upd uuid; v_snag uuid; v_issue uuid;
begin
  for r in select * from (values
      ('00000000-0000-0000-0000-00000000000f'::uuid, '00000000-0000-0000-0000-0000000000a1'::uuid),
      ('00000000-0000-0000-0000-00000000000a'::uuid, '00000000-0000-0000-0000-0000000000b1'::uuid)) as t(firm, proj)
  loop
    insert into public.project_phases (firm_id, project_id, position, name) values (r.firm, r.proj, 1, 'Phase 1') returning id into v_phase;
    insert into public.activities (firm_id, project_id, phase_id, code, name, position, planned_start, planned_end)
      values (r.firm, r.proj, v_phase, '1', 'One', 1, '2026-12-01', '2026-12-01') returning id into v_a1;
    insert into public.activities (firm_id, project_id, phase_id, code, name, position, planned_start, planned_end)
      values (r.firm, r.proj, v_phase, '2', 'Two', 2, '2026-12-02', '2026-12-02') returning id into v_a2;
    insert into public.activity_dependencies (firm_id, project_id, activity_id, depends_on_id) values (r.firm, r.proj, v_a2, v_a1);
    insert into public.activity_updates (firm_id, project_id, activity_id, status, progress_pct, note)
      values (r.firm, r.proj, v_a1, 'in_progress', 10, 'x') returning id into v_upd;
    insert into public.snags (firm_id, project_id, activity_id, title) values (r.firm, r.proj, v_a1, 'Snag') returning id into v_snag;
    insert into public.issues (firm_id, project_id, title) values (r.firm, r.proj, 'Issue') returning id into v_issue;
    insert into public.variations (firm_id, project_id, title, amount_paise) values (r.firm, r.proj, 'Var', 100);
    insert into public.project_files (firm_id, project_id, kind, path, name, mime, size_bytes)
      values (r.firm, r.proj, 'photo', r.firm || '/projects/' || r.proj || '/f.jpg', 'f.jpg', 'image/jpeg', 10);
    insert into public.project_comments (firm_id, project_id, body) values (r.firm, r.proj, 'Hello');
  end loop;
end $$;

-- Firm-wide roles
select tests.authenticate_as(tests.get_user_id('a@f.in'));
select is((select count(*)::int from public.projects), 2, 'admin sees both F projects');
select is((select count(*)::int from public.activities where project_id = '00000000-0000-0000-0000-0000000000b1'), 0,
  'admin F sees no activity of firm G');
select throws_ok($$ insert into public.projects (firm_id, name, start_date) values ('00000000-0000-0000-0000-00000000000f', 'X', '2026-12-01') $$,
  '42501', null, 'no direct inserts');
select tests.authenticate_as(tests.get_user_id('ac@f.in'));
select is((select count(*)::int from public.projects), 2, 'accountant sees both F projects');

-- Assigned site engineer
select tests.authenticate_as(tests.get_user_id('se1@f.in'));
select results_eq('select id from public.projects', $$ values ('00000000-0000-0000-0000-0000000000a1'::uuid) $$, 'SE1 sees only P1');
select ok(
  exists (select 1 from public.project_phases) and exists (select 1 from public.activities)
  and exists (select 1 from public.activity_dependencies) and exists (select 1 from public.activity_updates)
  and exists (select 1 from public.snags) and exists (select 1 from public.issues)
  and exists (select 1 from public.variations) and exists (select 1 from public.project_files)
  and exists (select 1 from public.project_comments) and exists (select 1 from public.project_members),
  'SE1 sees P1 rows in every project table');

-- Review Focus #1: not on the project → nothing.
select tests.authenticate_as(tests.get_user_id('se2@f.in'));
select is((select count(*)::int from public.projects), 0, 'SE2 sees no project');
select is((
  (select count(*) from public.project_phases) + (select count(*) from public.activities)
  + (select count(*) from public.activity_dependencies) + (select count(*) from public.activity_updates)
  + (select count(*) from public.snags) + (select count(*) from public.issues)
  + (select count(*) from public.variations) + (select count(*) from public.project_files)
  + (select count(*) from public.project_comments) + (select count(*) from public.project_members))::int,
  0, 'SE2 sees no row in any project table');
select tests.authenticate_as(tests.get_user_id('cl@f.in'));
select is((select count(*)::int from public.projects), 0, 'client not on a project sees nothing');

-- Contractor on P1
select tests.authenticate_as(tests.get_user_id('c@f.in'));
select is((select count(*)::int from public.projects), 1, 'contractor sees P1');

-- Other firm
select tests.authenticate_as(tests.get_user_id('b@g.in'));
select results_eq('select id from public.projects', $$ values ('00000000-0000-0000-0000-0000000000b1'::uuid) $$, 'B sees only PG');
select is((select count(*)::int from public.snags where project_id = '00000000-0000-0000-0000-0000000000a1'), 0, 'B sees no P1 snags');

-- Templates are firm-wide reads
select tests.authenticate_as(tests.get_user_id('se2@f.in'));
select is((select count(*)::int from public.project_templates where firm_id = '00000000-0000-0000-0000-00000000000a'), 0,
  'no templates of another firm');

-- Function grants
select tests.clear_authentication();
select ok(not has_function_privilege('authenticated', 'public.project_firm(uuid)', 'execute'), 'project_firm internal');
select ok(not has_function_privilege('authenticated', 'public.caller_is_free_role(uuid)', 'execute'), 'caller_is_free_role internal');
select ok(has_function_privilege('authenticated', 'public.can_view_project(uuid)', 'execute'), 'can_view_project granted');

-- Audit
update public.projects set status = 'on_hold' where id = '00000000-0000-0000-0000-0000000000a1';
select ok(exists (select 1 from public.audit_log where table_name = 'projects' and row_id = '00000000-0000-0000-0000-0000000000a1' and action = 'UPDATE'),
  'project status change audited');

select * from finish();
rollback;
