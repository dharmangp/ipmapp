-- Spend per project per cost head against budgets: expenses, bills, labour from attendance and chowk,
-- contractor requests, committed PO value. Over-budget flags, budget health and money alerts.
begin;
select plan(14);

select tests.create_user('adm@x.in');
select tests.create_user('ac@x.in');
select tests.create_user('pm@x.in');
select tests.create_user('se@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'ac@x.in', null, '{accountant}');
select public.invite_member(current_setting('t.f')::uuid, 'pm@x.in', null, '{project_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence',
  jsonb_build_object('start_date', (now() at time zone 'Asia/Kolkata')::date))::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('se@x.in'), tests.get_user_id('pm@x.in')]);
select tests.clear_authentication();
select set_config('t.mat', (select id::text from public.cost_heads where firm_id = current_setting('t.f')::uuid and system_key = 'material'), true);
select set_config('t.lab', (select id::text from public.cost_heads where firm_id = current_setting('t.f')::uuid and system_key = 'labour'), true);
select set_config('t.con', (select id::text from public.cost_heads where firm_id = current_setting('t.f')::uuid and system_key = 'contractor'), true);
select set_config('t.site', (select id::text from public.cost_heads where firm_id = current_setting('t.f')::uuid and name = 'Site expenses'), true);
select set_config('t.today', public.ist_date(now())::text, true);

select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select public.set_project_budgets(current_setting('t.p')::uuid,
  jsonb_build_object(current_setting('t.site'), 500000, current_setting('t.mat'), 1000000));

-- Labour: 2 present days for a ₹700/day worker, chowk ₹1,800; contractor request ₹2,500 pending.
select tests.clear_authentication();
insert into public.workers (id, firm_id, name, pay_type, daily_wage_paise) values
  ('00000000-0000-0000-0000-0000000000a1', current_setting('t.f')::uuid, 'Ramesh', 'daily', 70000);
insert into public.contractors (id, firm_id, name) values ('00000000-0000-0000-0000-0000000000c1', current_setting('t.f')::uuid, 'Ganesh');
insert into public.attendance_days (firm_id, worker_id, project_id, date, day_type) values
  (current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000a1', current_setting('t.p')::uuid, current_setting('t.today')::date - 1, 'present'),
  (current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000a1', current_setting('t.p')::uuid, current_setting('t.today')::date - 2, 'present');
insert into public.chowk_entries (firm_id, project_id, date, trade, headcount, rate_paise, days) values
  (current_setting('t.f')::uuid, current_setting('t.p')::uuid, current_setting('t.today')::date, 'Helper', 2, 90000, 1);
insert into public.payments (firm_id, party, contractor_id, project_id, kind, status, amount_paise) values
  (current_setting('t.f')::uuid, 'contractor', '00000000-0000-0000-0000-0000000000c1', current_setting('t.p')::uuid, 'contractor_request', 'pending', 250000);

-- Material: a ₹15,222 bill; an unbilled PO line 200 × ₹68.
insert into public.catalog_items (id, firm_id, name, unit) values ('00000000-0000-0000-0000-00000000c001', current_setting('t.f')::uuid, 'TMT', 'kg');
insert into public.vendors (id, firm_id, name) values ('00000000-0000-0000-0000-0000000000f1', current_setting('t.f')::uuid, 'Steel House');
insert into public.material_requests (id, firm_id, number, project_id, status) values
  ('00000000-0000-0000-0000-0000000000d1', current_setting('t.f')::uuid, 1, current_setting('t.p')::uuid, 'waiting_delivery');
insert into public.material_request_lines (id, firm_id, request_id, position, item_id, qty, rate_paise) values
  ('00000000-0000-0000-0000-0000000000d2', current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000d1', 1,
   '00000000-0000-0000-0000-00000000c001', 200, 6800);
insert into public.purchase_orders (id, firm_id, number, request_id, vendor_id, project_id) values
  ('00000000-0000-0000-0000-0000000000d3', current_setting('t.f')::uuid, 1, '00000000-0000-0000-0000-0000000000d1',
   '00000000-0000-0000-0000-0000000000f1', current_setting('t.p')::uuid);
insert into public.purchase_order_lines (firm_id, po_id, request_line_id, item_id, qty, rate_paise) values
  (current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000d3', '00000000-0000-0000-0000-0000000000d2',
   '00000000-0000-0000-0000-00000000c001', 200, 6800);
insert into public.purchase_bills (id, firm_id, vendor_id, project_id, cost_head_id, bill_no, bill_date, due_date, bill_type, total_paise) values
  ('00000000-0000-0000-0000-0000000000b1', current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000f1', current_setting('t.p')::uuid,
   current_setting('t.mat')::uuid, 'A-17', current_setting('t.today')::date, current_setting('t.today')::date + 3, 'gst', 1522200);

-- Expenses: an approved ₹6,000 (over the ₹5,000 head budget) and one still to approve.
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select public.record_expense(jsonb_build_object('id', '00000000-0000-0000-0000-0000000000e1', 'project_id', current_setting('t.p'),
  'cost_head_id', current_setting('t.site'), 'amount_paise', 600000, 'spent_on', current_setting('t.today'), 'description', 'Scaffolding hire'));
select ok((select over_budget from public.expenses where id = '00000000-0000-0000-0000-0000000000e1'), 'flagged over budget when recorded');
select public.record_expense(jsonb_build_object('id', '00000000-0000-0000-0000-0000000000e2', 'project_id', current_setting('t.p'),
  'cost_head_id', current_setting('t.site'), 'amount_paise', 10000, 'spent_on', current_setting('t.today'), 'description', 'Nails'));
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select public.decide_expense('00000000-0000-0000-0000-0000000000e1', true, null);
select ok((select over_budget from public.expenses where id = '00000000-0000-0000-0000-0000000000e1'), 'still over budget once approved');

select is((select spent_paise || '/' || over from public.project_spend(current_setting('t.p')::uuid) where cost_head_id = current_setting('t.site')::uuid),
  '600000/true', 'site expenses: approved expense only, over');
select is((select spent_paise || '/' || over || '/' || committed_paise from public.project_spend(current_setting('t.p')::uuid)
           where cost_head_id = current_setting('t.mat')::uuid), '1522200/true/1360000', 'material: bill, over, committed PO');
select is((select spent_paise from public.project_spend(current_setting('t.p')::uuid) where cost_head_id = current_setting('t.lab')::uuid),
  320000::bigint, 'labour = 2 days × ₹700 + chowk ₹1,800');
select is((select spent_paise from public.project_spend(current_setting('t.p')::uuid) where cost_head_id = current_setting('t.con')::uuid),
  250000::bigint, 'contractor = the pending request');
select is((select budget_paise from public.project_spend(current_setting('t.p')::uuid) where cost_head_id = current_setting('t.lab')::uuid),
  null, 'no budget on labour');
select is((select count(*)::int from public.project_spend(current_setting('t.p')::uuid)), 8, 'every active head is listed');

-- Health: green without a project budget; red when spend passes it; amber above 90 %.
select tests.clear_authentication();
select is(public.project_health(current_setting('t.p')::uuid), 'green', 'no project budget: schedule only');
update public.projects set budget_paise = 2000000 where id = current_setting('t.p')::uuid;
select is(public.project_health(current_setting('t.p')::uuid), 'red', 'spend over the project budget is red');
update public.projects set budget_paise = 2900000 where id = current_setting('t.p')::uuid;
select is(public.project_health(current_setting('t.p')::uuid), 'amber', 'spend above 90 % of the budget is amber');

select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select is(public.money_alerts(current_setting('t.f')::uuid) ->> 'over_budget', '2', 'admin: two heads over budget');
select is(public.money_alerts(current_setting('t.f')::uuid) ->> 'expenses_to_approve', '1', 'admin: one expense to approve');
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select is(public.money_alerts(current_setting('t.f')::uuid) ->> 'over_budget', '0', 'site engineer sees no spend alerts');

select * from finish();
rollback;
