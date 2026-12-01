-- Daily progress report: sections reused from plans, attendance, updates, deliveries and issues; material used
-- posts stock consumption; submit freezes a snapshot; reopen and share by an approver.
begin;
select plan(19);

select tests.create_user('adm@x.in');
select tests.create_user('pm@x.in');
select tests.create_user('se@x.in');
select tests.create_user('lab@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'pm@x.in', null, '{project_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select public.invite_member(current_setting('t.f')::uuid, 'lab@x.in', null, '{labour}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-11-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid,
  array[tests.get_user_id('se@x.in'), tests.get_user_id('pm@x.in'), tests.get_user_id('lab@x.in')]);

select tests.clear_authentication();
select set_config('t.d', public.ist_date(now())::text, true);
select set_config('t.act', (select id::text from public.activities where project_id = current_setting('t.p')::uuid and code = '3'), true);
insert into public.workers (id, firm_id, name, pay_type, daily_wage_paise) values
  ('00000000-0000-0000-0000-0000000000a1', current_setting('t.f')::uuid, 'Ramesh', 'daily', 70000),
  ('00000000-0000-0000-0000-0000000000a2', current_setting('t.f')::uuid, 'Mohan Mason', 'daily', 60000);
insert into public.work_plans (firm_id, date, project_id, worker_id) values
  (current_setting('t.f')::uuid, current_setting('t.d')::date, current_setting('t.p')::uuid, '00000000-0000-0000-0000-0000000000a1'),
  (current_setting('t.f')::uuid, current_setting('t.d')::date, current_setting('t.p')::uuid, '00000000-0000-0000-0000-0000000000a2'),
  (current_setting('t.f')::uuid, current_setting('t.d')::date + 1, current_setting('t.p')::uuid, '00000000-0000-0000-0000-0000000000a1');
insert into public.work_plans (firm_id, date, project_id, chowk_trade, chowk_count) values
  (current_setting('t.f')::uuid, current_setting('t.d')::date, current_setting('t.p')::uuid, 'Helper', 2);
insert into public.attendance_days (firm_id, worker_id, project_id, date, day_type) values
  (current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000a1', current_setting('t.p')::uuid, current_setting('t.d')::date, 'present'),
  (current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000a2', current_setting('t.p')::uuid, current_setting('t.d')::date, 'absent');
insert into public.chowk_entries (firm_id, project_id, date, trade, headcount, rate_paise, days) values
  (current_setting('t.f')::uuid, current_setting('t.p')::uuid, current_setting('t.d')::date, 'Helper', 2, 60000, 1);
insert into public.catalog_items (id, firm_id, name, unit) values ('00000000-0000-0000-0000-00000000c001', current_setting('t.f')::uuid, 'Cement OPC 53', 'bag');
insert into public.stock_movements (firm_id, item_id, project_id, qty, kind) values
  (current_setting('t.f')::uuid, '00000000-0000-0000-0000-00000000c001', current_setting('t.p')::uuid, 30, 'delivery');
insert into public.activity_updates (id, firm_id, project_id, activity_id, author_id, status, progress_pct, note) values
  ('00000000-0000-0000-0000-0000000000b1', current_setting('t.f')::uuid, current_setting('t.p')::uuid, current_setting('t.act')::uuid,
   tests.get_user_id('se@x.in'), 'in_progress', 40, 'Conduits on wall A');
insert into public.project_files (firm_id, project_id, kind, path, name, size_bytes, update_id) values
  (current_setting('t.f')::uuid, current_setting('t.p')::uuid, 'photo', current_setting('t.f') || '/projects/' || current_setting('t.p') || '/u1.jpg',
   'u1.jpg', 10, '00000000-0000-0000-0000-0000000000b1');
insert into public.issues (firm_id, project_id, title) values (current_setting('t.f')::uuid, current_setting('t.p')::uuid, 'Water leak');

select tests.authenticate_as(tests.get_user_id('se@x.in'));
select is((public.get_dpr(current_setting('t.p')::uuid, current_setting('t.d')::date) -> 'sections' -> 'manpower' ->> 'planned')::int, 4, 'planned = 2 people + 2 chowk');
select is((public.get_dpr(current_setting('t.p')::uuid, current_setting('t.d')::date) -> 'sections' -> 'manpower' ->> 'present')::int, 3, 'present = Ramesh + 2 chowk');
select is((public.get_dpr(current_setting('t.p')::uuid, current_setting('t.d')::date) -> 'sections' -> 'work' -> 0 ->> 'progress_pct')::int, 40, 'work done from the progress update');
select is((public.get_dpr(current_setting('t.p')::uuid, current_setting('t.d')::date) -> 'sections' -> 'work' -> 0 ->> 'photo_count')::int, 1, 'with its photo');
select is((public.get_dpr(current_setting('t.p')::uuid, current_setting('t.d')::date) -> 'sections' -> 'received' -> 0 ->> 'qty')::numeric, 30::numeric, 'cement received');
select is(public.get_dpr(current_setting('t.p')::uuid, current_setting('t.d')::date) -> 'sections' -> 'issues' -> 0 ->> 'title', 'Water leak', 'issues listed');
select is(jsonb_array_length(public.get_dpr(current_setting('t.p')::uuid, current_setting('t.d')::date) -> 'sections' -> 'tomorrow'), 1, 'tomorrow''s plan');

-- Review Focus 1: material used
select throws_ok(format($$ select public.record_material_use(%L, %L, '00000000-0000-0000-0000-00000000c001', 40, null) $$,
  current_setting('t.p'), current_setting('t.d')), 'P0001', 'insufficient_stock', 'cannot use more than the site holds');
select public.record_material_use(current_setting('t.p')::uuid, current_setting('t.d')::date, '00000000-0000-0000-0000-00000000c001', 10, 'Plaster');
select tests.clear_authentication();
select is(public.stock_qty('00000000-0000-0000-0000-00000000c001', current_setting('t.p')::uuid, null), 20::numeric, 'stock falls by what was used');
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select is(jsonb_array_length(public.get_dpr(current_setting('t.p')::uuid, current_setting('t.d')::date) -> 'sections' -> 'used'), 1, 'use listed');

select public.save_dpr(current_setting('t.p')::uuid, current_setting('t.d')::date, '{"safety":"Helmets worn","hindrances":"Power cut 2 h"}');
select public.submit_dpr(current_setting('t.p')::uuid, current_setting('t.d')::date);
select is(public.get_dpr(current_setting('t.p')::uuid, current_setting('t.d')::date) ->> 'status', 'submitted', 'submitted');
select tests.clear_authentication();
insert into public.activity_updates (firm_id, project_id, activity_id, status, progress_pct) values
  (current_setting('t.f')::uuid, current_setting('t.p')::uuid, current_setting('t.act')::uuid, 'in_progress', 60);
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select is(jsonb_array_length(public.get_dpr(current_setting('t.p')::uuid, current_setting('t.d')::date) -> 'sections' -> 'work'), 1,
  'a submitted DPR keeps its snapshot');
select throws_ok(format($$ select public.record_material_use(%L, %L, '00000000-0000-0000-0000-00000000c001', 1, null) $$,
  current_setting('t.p'), current_setting('t.d')), 'P0001', 'already_submitted', 'no material use on a submitted day');
select throws_ok(format($$ select public.save_dpr(%L, %L, '{"safety":"x"}') $$, current_setting('t.p'), current_setting('t.d')),
  'P0001', 'already_submitted', 'no edits after submit');
select throws_ok(format($$ select public.reopen_dpr(%L) $$, (select id from public.dprs limit 1)),
  'P0001', 'not_authorized', 'site engineer cannot reopen');

select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select public.reopen_dpr((select id from public.dprs limit 1));
select is(jsonb_array_length(public.get_dpr(current_setting('t.p')::uuid, current_setting('t.d')::date) -> 'sections' -> 'work'), 2,
  'reopened: live sections again');
select throws_ok(format($$ select public.share_dpr(%L, true) $$, (select id from public.dprs limit 1)),
  'P0001', 'invalid_state', 'only a submitted DPR can be shared');
select is(public.get_dpr(current_setting('t.p')::uuid, current_setting('t.d')::date) ->> 'safety', 'Helmets worn', 'text kept');

select tests.authenticate_as(tests.get_user_id('lab@x.in'));
select throws_ok(format($$ select public.save_dpr(%L, %L, '{"safety":"x"}') $$, current_setting('t.p'), current_setting('t.d')),
  'P0001', 'not_authorized', 'labour cannot write a DPR');

select * from finish();
rollback;
