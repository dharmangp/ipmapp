-- Daily plan: bookings per project, double-booking check, wrong-site punches, and who sees which entries.
begin;
select plan(7);

select tests.create_user('adm@x.in');
select tests.create_user('se@x.in');
select tests.create_user('lab@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select public.invite_member(current_setting('t.f')::uuid, 'lab@x.in', null, '{labour}');
select set_config('t.p1', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-11-01"}')::text, true);
select set_config('t.p2', public.create_project(current_setting('t.f')::uuid, 'Kapoor Villa', '{"start_date":"2026-11-01"}')::text, true);
select public.set_project_members(p, array[tests.get_user_id('se@x.in'), tests.get_user_id('lab@x.in')])
from unnest(array[current_setting('t.p1')::uuid, current_setting('t.p2')::uuid]) p;
select set_config('t.w', public.upsert_worker(current_setting('t.f')::uuid,
  jsonb_build_object('name', 'Ramesh', 'daily_wage_paise', 70000, 'user_id', tests.get_user_id('lab@x.in')))::text, true);
select set_config('t.tom', ((now() at time zone 'Asia/Kolkata')::date + 1)::text, true);
select set_config('t.today', (now() at time zone 'Asia/Kolkata')::date::text, true);

select tests.authenticate_as(tests.get_user_id('se@x.in'));
select is(public.set_day_plan(current_setting('t.f')::uuid, current_setting('t.tom')::date, current_setting('t.p1')::uuid,
  jsonb_build_array(jsonb_build_object('worker_id', current_setting('t.w')), '{"chowk_trade":"Mason","chowk_count":3}'::jsonb)), 2, 'two bookings at P1');
select public.set_day_plan(current_setting('t.f')::uuid, current_setting('t.tom')::date, current_setting('t.p2')::uuid,
  jsonb_build_array(jsonb_build_object('worker_id', current_setting('t.w'))));
select is((select name || ':' || cardinality(project_names) from public.plan_conflicts(current_setting('t.f')::uuid, current_setting('t.tom')::date)),
  'Ramesh:2', 'Ramesh is double-booked');
select is((select count(*)::int from public.day_plan(current_setting('t.f')::uuid, current_setting('t.tom')::date)), 3, 'planner sees all bookings');
select public.set_day_plan(current_setting('t.f')::uuid, current_setting('t.today')::date, current_setting('t.p1')::uuid,
  jsonb_build_array(jsonb_build_object('worker_id', current_setting('t.w'))));

select tests.clear_authentication();
select set_config('t.pid', gen_random_uuid()::text, true);
insert into storage.objects (bucket_id, name) values ('project-files', current_setting('t.f') || '/attendance/' || current_setting('t.pid') || '/0.jpg');
select tests.authenticate_as(tests.get_user_id('lab@x.in'));
select set_config('t.pu', public.record_punch(jsonb_build_object('id', current_setting('t.pid'), 'firm_id', current_setting('t.f'),
  'project_id', current_setting('t.p2'), 'kind', 'in', 'at', now(),
  'photo_paths', jsonb_build_array(current_setting('t.f') || '/attendance/' || current_setting('t.pid') || '/0.jpg')))::text, true);
select is((select wrong_site from public.punches where id = current_setting('t.pu')::uuid), true, 'punch at an unplanned site is flagged');
select throws_ok(format($$ select public.set_day_plan(%L, %L, %L, '[]') $$, current_setting('t.f'), current_setting('t.tom'), current_setting('t.p1')),
  'P0001', 'not_authorized', 'labour cannot plan');
select is((select count(*)::int from public.day_plan(current_setting('t.f')::uuid, current_setting('t.tom')::date)), 2, 'worker sees only their own bookings');
select throws_ok(format($$ select public.set_day_plan(%L, %L, %L, '[{"chowk_trade":"Mason"}]') $$, current_setting('t.f'), current_setting('t.tom'), current_setting('t.p1')),
  'P0001', 'not_authorized', 'still refused before validation');

select * from finish();
rollback;
