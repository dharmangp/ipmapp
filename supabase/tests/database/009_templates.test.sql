-- Default interior template: seeded for every firm, exact rows, template RPC rules.
begin;
select plan(13);

select tests.create_user('adm@x.in');
select tests.create_user('se@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select set_config('t.t', (select id::text from public.project_templates where firm_id = current_setting('t.f')::uuid), true);

select is((select count(*)::int from public.project_templates where firm_id = current_setting('t.f')::uuid and is_default), 1,
  'new firm has one default template');
select is((select name from public.project_templates where id = current_setting('t.t')::uuid), 'Interior – full scope', 'template name');
select is((select count(*)::int from public.template_activities where template_id = current_setting('t.t')::uuid), 29, '29 activities');
select is((select count(distinct phase_no)::int from public.template_activities where template_id = current_setting('t.t')::uuid), 5, '5 phases');
select is((select array_agg(code::int order by code::int) from public.template_activities where template_id = current_setting('t.t')::uuid),
  (select array_agg(g) from generate_series(1, 29) g), 'codes 1..29');
select is((select kind::text from public.template_activities where template_id = current_setting('t.t')::uuid and code = '28'),
  'snag_rectification', '28 is snag rectification');
select is((select array_agg(code order by code) from public.template_activities where template_id = current_setting('t.t')::uuid and optional),
  '{11,20}', '11 and 20 optional');
select is((select depends_on_codes from public.template_activities where template_id = current_setting('t.t')::uuid and code = '26'),
  '{19,23,24,25}', '26 waits on 19, 23, 24, 25');
select ok((select position from public.template_activities where template_id = current_setting('t.t')::uuid and code = '19')
        > (select position from public.template_activities where template_id = current_setting('t.t')::uuid and code = '22'),
  '19 comes after 22');
select ok(not exists (
    select 1 from public.template_activities r
    cross join lateral unnest(r.depends_on_codes) d(code)
    join public.template_activities dep on dep.template_id = r.template_id and dep.code = d.code
    where r.template_id = current_setting('t.t')::uuid and dep.position >= r.position),
  'every dependency points to an earlier row');

-- Rules
select throws_ok(format($$ select public.delete_template(%L) $$, current_setting('t.t')),
  'P0001', 'invalid_input', 'cannot delete the last template');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select throws_ok(format($$ select public.set_default_template(%L) $$, current_setting('t.t')),
  'P0001', 'not_authorized', 'non-admin cannot set the default');

-- A firm inserted directly also gets the template (trigger).
select tests.clear_authentication();
insert into public.firms (id, name) values ('00000000-0000-0000-0000-0000000000dd', 'Direct Firm');
select is((select count(*)::int from public.project_templates where firm_id = '00000000-0000-0000-0000-0000000000dd'), 1,
  'trigger seeds templates for any new firm');

select * from finish();
rollback;
