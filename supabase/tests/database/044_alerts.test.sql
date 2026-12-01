-- Exception alerts: off-site punches, missed punch-outs and low stock as they happen; budget crossed and overdue
-- snags from the hourly sweep. Each raised once per recipient; nobody off the project or in another firm.
begin;
select plan(9);

select tests.create_user('adm@x.in');
select tests.create_user('se@x.in');
select tests.create_user('se2@x.in');
select tests.create_user('b@g.in');
select tests.authenticate_as(tests.get_user_id('b@g.in'));
select public.create_firm('Firm G', null);
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, e, null, '{site_engineer}') from unnest(array['se@x.in','se2@x.in']) e;
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-11-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('se@x.in')]);
select tests.clear_authentication();
insert into public.workers (id, firm_id, name, pay_type, daily_wage_paise) values
  ('00000000-0000-0000-0000-0000000000a1', current_setting('t.f')::uuid, 'Ramesh', 'daily', 70000);

-- Off-site punch
insert into public.punches (id, firm_id, worker_id, project_id, kind, at, photo_paths, off_site, distance_m) values
  ('00000000-0000-0000-0000-0000000000b1', current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000a1', current_setting('t.p')::uuid,
   'in', now(), '{x}', true, 500);
select is((select count(*)::int from public.notifications where kind = 'off_site_punch'
           and user_id in (tests.get_user_id('adm@x.in'), tests.get_user_id('se@x.in'))), 2, 'off-site punch: admin and the project''s SE');
select is((select count(*)::int from public.notifications where kind = 'off_site_punch'
           and user_id in (tests.get_user_id('se2@x.in'), tests.get_user_id('b@g.in'))), 0, 'nobody off the project or in another firm');

-- Missed punch-out
insert into public.attendance_days (firm_id, worker_id, project_id, date, day_type) values
  (current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000a1', current_setting('t.p')::uuid, current_date - 1, 'missed_punch_out');
select is((select count(*)::int from public.notifications where kind = 'missed_punch_out' and user_id = tests.get_user_id('se@x.in')), 1,
  'missed punch-out reaches the SE (attendance.correct)');

-- Low stock: threshold 25, stock 30; using 10 crosses once; using 1 more does not.
insert into public.catalog_items (id, firm_id, name, unit) values ('00000000-0000-0000-0000-00000000c001', current_setting('t.f')::uuid, 'Cement', 'bag');
insert into public.stock_thresholds (firm_id, item_id, project_id, min_qty) values
  (current_setting('t.f')::uuid, '00000000-0000-0000-0000-00000000c001', current_setting('t.p')::uuid, 25);
insert into public.stock_movements (firm_id, item_id, project_id, qty, kind) values
  (current_setting('t.f')::uuid, '00000000-0000-0000-0000-00000000c001', current_setting('t.p')::uuid, 30, 'delivery');
insert into public.stock_movements (firm_id, item_id, project_id, qty, kind) values
  (current_setting('t.f')::uuid, '00000000-0000-0000-0000-00000000c001', current_setting('t.p')::uuid, -10, 'consumption');
insert into public.stock_movements (firm_id, item_id, project_id, qty, kind) values
  (current_setting('t.f')::uuid, '00000000-0000-0000-0000-00000000c001', current_setting('t.p')::uuid, -1, 'consumption');
select is((select count(*)::int from public.notifications where kind = 'low_stock' and user_id = tests.get_user_id('adm@x.in')), 1,
  'low stock raised once, on the crossing');

-- Budget crossed (sweep twice), then re-armed by a higher budget
select set_config('t.h', (select id::text from public.cost_heads where firm_id = current_setting('t.f')::uuid and name = 'Site expenses'), true);
insert into public.project_budgets (project_id, cost_head_id, firm_id, amount_paise) values
  (current_setting('t.p')::uuid, current_setting('t.h')::uuid, current_setting('t.f')::uuid, 100000);
insert into public.expenses (id, firm_id, project_id, cost_head_id, amount_paise, spent_on, description, status) values
  (gen_random_uuid(), current_setting('t.f')::uuid, current_setting('t.p')::uuid, current_setting('t.h')::uuid, 150000, current_date, 'Hire', 'approved');
select public.raise_alerts();
select public.raise_alerts();
select is((select count(*)::int from public.notifications where kind = 'budget_crossed' and user_id = tests.get_user_id('adm@x.in')), 1,
  'budget crossed raised once across two sweeps');
select is((select count(*)::int from public.notifications where kind = 'budget_crossed' and user_id = tests.get_user_id('se@x.in')), 0,
  'site engineer has no budget permission');
update public.project_budgets set amount_paise = 120000 where project_id = current_setting('t.p')::uuid;
select public.raise_alerts();
select is((select count(*)::int from public.notifications where kind = 'budget_crossed' and user_id = tests.get_user_id('adm@x.in')), 2,
  'a raised budget that is crossed again alerts again');

-- Overdue snag: its owner once, across sweeps
insert into public.snags (firm_id, project_id, activity_id, title, owner_id, due_date) values
  (current_setting('t.f')::uuid, current_setting('t.p')::uuid,
   (select id from public.activities where project_id = current_setting('t.p')::uuid limit 1), 'Door scratch',
   tests.get_user_id('se@x.in'), current_date - 2);
select public.raise_alerts();
select public.raise_alerts();
select is((select count(*)::int from public.notifications where kind = 'overdue_snag' and user_id = tests.get_user_id('se@x.in')), 1,
  'overdue snag reaches its owner once');
select is((select count(*)::int from public.notifications where kind = 'overdue_snag' and user_id = tests.get_user_id('adm@x.in')), 1,
  'and the approvers once');

select * from finish();
rollback;
