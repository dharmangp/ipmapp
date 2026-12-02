-- The DPR's work-done text (added in Stage 8, kept when AI was removed).
begin;
select plan(2);

select tests.create_user('adm@x.in');
select tests.create_user('pm@x.in');
select tests.create_user('se@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'pm@x.in', null, '{project_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Plain', '{"start_date":"2026-11-02"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('se@x.in')]);

-- DPR work done
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select public.save_dpr(current_setting('t.p')::uuid, current_date, '{"work_done":"Tiling done in kitchen"}');
select is(public.get_dpr(current_setting('t.p')::uuid, current_date) ->> 'work_done', 'Tiling done in kitchen', 'the DPR keeps the work-done text');
select public.save_dpr(current_setting('t.p')::uuid, current_date, '{"safety":"ok"}');
select is(public.get_dpr(current_setting('t.p')::uuid, current_date) ->> 'work_done', 'Tiling done in kitchen', 'saving without the key keeps it');

select * from finish();
rollback;
