-- Firm creation, sign-up bootstrap, write mode, firm profile updates, status summary.
begin;
select plan(28);

-- GSTIN validation (regex + mod-36 checksum).
select ok(public.is_valid_gstin('27AAPFU0939F1ZV'), 'valid GSTIN 27AAPFU0939F1ZV');
select ok(public.is_valid_gstin('29AAGCB7383J1Z4'), 'valid GSTIN 29AAGCB7383J1Z4');
select ok(not public.is_valid_gstin('07AAACH7409R1ZZ'), 'bad checksum rejected');
select ok(not public.is_valid_gstin('27aapfu0939f1zv'), 'lower case rejected before normalising');

-- create_firm by a new user.
select tests.create_user('u@x.in');
select tests.authenticate_as(tests.get_user_id('u@x.in'));
select set_config('t.firm', public.create_firm('Studio O21', '27aapfu0939f1zv')::text, true);
select isnt(nullif(current_setting('t.firm'), ''), null, 'create_firm returns an id');
select is((select gstin from public.firms where id = current_setting('t.firm')::uuid), '27AAPFU0939F1ZV', 'GSTIN stored upper-case');
select is((select state_code from public.firms where id = current_setting('t.firm')::uuid), '27', 'state_code from GSTIN');
select is((select status::text from public.firms where id = current_setting('t.firm')::uuid), 'free_forever', 'new firm is free (Stage 9)');
-- New firms are free since Stage 9; this test checks trial behaviour, so it puts the firm on a trial.
select tests.clear_authentication();
update public.firms set status = 'trial' where id = current_setting('t.firm')::uuid;
select tests.authenticate_as(tests.get_user_id('u@x.in'));
select ok((select trial_ends_at between now() + interval '14 days' - interval '1 minute'
                                   and now() + interval '14 days' + interval '1 minute'
           from public.firms where id = current_setting('t.firm')::uuid), 'trial ends in 14 days');
select is((select roles::text from public.firm_memberships
           where firm_id = current_setting('t.firm')::uuid and user_id = auth.uid()), '{admin}', 'creator is admin');
select throws_ok($$ select public.create_firm('Bad', '07AAACH7409R1ZZ') $$, 'P0001', 'invalid_gstin', 'bad GSTIN rejected');
select throws_ok($$ select public.create_firm('X', null) $$, 'P0001', 'invalid_input', 'one-letter name rejected');

-- firm_status_summary for the new trial firm.
select is((select write_mode from public.firm_status_summary(current_setting('t.firm')::uuid)), 'full', 'trial firm writes fully');
select is((select core_users from public.firm_status_summary(current_setting('t.firm')::uuid)), 1, 'one core user');
select is((select core_user_limit from public.firm_status_summary(current_setting('t.firm')::uuid)), 3, 'trial gets starter limit 3');

-- Review Focus #4: bootstrap_firm_from_signup is idempotent.
select tests.clear_authentication();
select tests.create_user('v@x.in', null, '{"firm_name":"Sharma Interiors"}');
select tests.authenticate_as(tests.get_user_id('v@x.in'));
select set_config('t.boot', public.bootstrap_firm_from_signup()::text, true);
select isnt(nullif(current_setting('t.boot'), ''), null, 'bootstrap creates a firm');
select is(public.bootstrap_firm_from_signup()::text, current_setting('t.boot'), 'second bootstrap returns the same firm');
select tests.clear_authentication();
select is((select count(*)::int from public.firms where name = 'Sharma Interiors'), 1, 'exactly one firm created');

select tests.create_user('nometa@x.in');
select tests.authenticate_as(tests.get_user_id('nometa@x.in'));
select is(public.bootstrap_firm_from_signup(), null, 'no firm_name metadata → null');
select tests.clear_authentication();

-- Write mode by status and time (trial ends at T = now()).
insert into public.firms (id, name, status, trial_ends_at) values ('00000000-0000-0000-0000-0000000000f1', 'Mode Test', 'trial', now());
select is(public.firm_write_mode('00000000-0000-0000-0000-0000000000f1', now() - interval '1 day'), 'full', 'trial before end → full');
select is(public.firm_write_mode('00000000-0000-0000-0000-0000000000f1', now() + interval '1 day'), 'free_roles_only', 'trial just ended → free_roles_only');
select is(public.firm_write_mode('00000000-0000-0000-0000-0000000000f1', now() + interval '31 days'), 'none', 'trial ended >30 days → none');

-- assert_firm_writable while in free_roles_only (trial ended yesterday).
update public.firms set trial_ends_at = now() - interval '1 day' where id = '00000000-0000-0000-0000-0000000000f1';
select throws_ok($$ select public.assert_firm_writable('00000000-0000-0000-0000-0000000000f1', false) $$,
  'P0001', 'firm_read_only', 'core write blocked in free_roles_only');
select lives_ok($$ select public.assert_firm_writable('00000000-0000-0000-0000-0000000000f1', true) $$,
  'free-role write allowed in free_roles_only');

update public.firms set status = 'free_forever', trial_ends_at = now() - interval '100 days' where id = '00000000-0000-0000-0000-0000000000f1';
select is(public.firm_write_mode('00000000-0000-0000-0000-0000000000f1'), 'full', 'free_forever → full');
update public.firms set status = 'suspended' where id = '00000000-0000-0000-0000-0000000000f1';
select is(public.firm_write_mode('00000000-0000-0000-0000-0000000000f1'), 'none', 'suspended → none');
update public.firms set status = 'past_due', past_due_since = now() - interval '10 days' where id = '00000000-0000-0000-0000-0000000000f1';
select is(public.firm_write_mode('00000000-0000-0000-0000-0000000000f1'), 'free_roles_only', 'past_due 10 days → free_roles_only');

-- update_firm_profile by a non-admin member.
select tests.create_user('w@x.in');
insert into public.firm_memberships (firm_id, user_id, roles)
  values (current_setting('t.firm')::uuid, tests.get_user_id('w@x.in'), '{site_engineer}');
select tests.authenticate_as(tests.get_user_id('w@x.in'));
select throws_ok(format($$ select public.update_firm_profile(%L, 'New Name', null) $$, current_setting('t.firm')),
  'P0001', 'not_authorized', 'non-admin cannot update firm profile');

select * from finish();
rollback;
