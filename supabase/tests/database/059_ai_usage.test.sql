-- Stage 8: AI usage limits per plan per IST month, logged per firm; the owner sets the limit.
begin;
select plan(16);

select tests.create_user('adm@x.in');
select tests.create_user('se@x.in');
select tests.create_user('out@x.in');
select tests.create_user('owner@x.in');
insert into public.platform_admins (user_id) values (tests.get_user_id('owner@x.in'));
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');

-- reserve a slot
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select set_config('t.u1', public.ai_begin(current_setting('t.f')::uuid, 'dpr')::text, true);
select isnt(current_setting('t.u1'), '', 'a member reserves a slot');
select tests.clear_authentication();
select is((select ok from public.ai_usage where id = current_setting('t.u1')::uuid), false, 'the slot starts as not ok');

select tests.authenticate_as(tests.get_user_id('se@x.in'));
select throws_ok(format($$ select public.ai_begin(%L, 'project_setup') $$, current_setting('t.f')), 'P0001', 'not_authorized',
  'project setup needs projects.create');
select tests.authenticate_as(tests.get_user_id('out@x.in'));
select throws_ok(format($$ select public.ai_begin(%L, 'ask') $$, current_setting('t.f')), 'P0001', 'not_authorized',
  'a non-member cannot use AI');

-- the limit counts this IST month only
select tests.clear_authentication();
update public.plans set ai_monthly_limit = 3 where id = 'starter';
insert into public.ai_usage (firm_id, user_id, feature, created_at) values
  (current_setting('t.f')::uuid, tests.get_user_id('se@x.in'), 'ask',
   (date_trunc('month', now() at time zone 'Asia/Kolkata') - interval '1 minute') at time zone 'Asia/Kolkata'),
  (current_setting('t.f')::uuid, tests.get_user_id('se@x.in'), 'ask', now());
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select lives_ok(format($$ select public.ai_begin(%L, 'ask') $$, current_setting('t.f')), 'last month''s use does not count');
select throws_ok(format($$ select public.ai_begin(%L, 'ask') $$, current_setting('t.f')), 'P0001', 'ai_limit_reached',
  'the fourth request this month is refused');

select tests.clear_authentication();
update public.plans set ai_monthly_limit = 100 where id = 'starter';
update public.firms set status = 'suspended' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select throws_ok(format($$ select public.ai_begin(%L, 'ask') $$, current_setting('t.f')), 'P0001', 'firm_read_only',
  'a read-only firm cannot use AI');
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
update public.plans set ai_monthly_limit = 3 where id = 'starter';

-- finishing is for the service role only
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select throws_ok(format($$ select public.ai_finish(%L, 'm', 1, 2, true) $$, current_setting('t.u1')), '42501', null,
  'a user cannot record tokens');
select tests.clear_authentication();
set local role service_role;
select public.ai_finish(current_setting('t.u1')::uuid, 'claude-opus-5-5', 1200, 300, true);
reset role;
select is((select input_tokens || '/' || output_tokens || '/' || ok || '/' || model from public.ai_usage where id = current_setting('t.u1')::uuid),
  '1200/300/true/claude-opus-5-5', 'the service role records tokens');

select tests.authenticate_as(tests.get_user_id('se@x.in'));
select is(public.ai_usage_month(current_setting('t.f')::uuid), '{"used": 3, "limit": 3}'::jsonb, 'members see this month''s use');
select is((select count(*)::int from public.ai_usage), 0, 'a non-admin member sees no usage rows');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select is((select count(*)::int from public.ai_usage), 4, 'the firm admin sees the usage log');

-- the owner sets the limit
select throws_ok($$ select public.admin_set_plan_ai_limit('starter', 50) $$, 'P0001', 'not_authorized', 'only the owner sets limits');
select tests.authenticate_as(tests.get_user_id('owner@x.in'));
select public.admin_set_plan_ai_limit('starter', 50);
select is((select ai_monthly_limit from public.plans where id = 'starter'), 50, 'the owner sets the plan limit');
select is((select ai_used_month from public.admin_list_firms() where id = current_setting('t.f')::uuid), 3, 'the owner sees each firm''s use');

select ok(pg_get_functiondef('public.ai_begin(uuid, public.ai_feature)'::regprocedure) ~* 'from public\.firms.*for update',
  'ai_begin serialises on the firm row');

select * from finish();
rollback;
