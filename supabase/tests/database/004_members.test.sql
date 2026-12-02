-- Phone normalisation, invitations, seat limits, last-admin guard, removal, permission overrides.
begin;
select plan(21);

-- Review Focus #3: one person, many phone spellings.
select is(public.normalize_in_phone('+91 98765 43210'), '+919876543210', 'spaced +91');
select is(public.normalize_in_phone('09876543210'), '+919876543210', 'leading 0');
select is(public.normalize_in_phone('9876543210'), '+919876543210', 'bare 10 digits');
select is(public.normalize_in_phone('919876543210'), '+919876543210', 'Supabase auth format');
select throws_ok($$ select public.normalize_in_phone('12345') $$, 'P0001', 'invalid_phone', 'short number rejected');
select throws_ok($$ select public.normalize_in_phone('5876543210') $$, 'P0001', 'invalid_phone', 'must start 6-9');

-- Admin creates firm F.
select tests.create_user('adm@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
-- New firms are free since Stage 9; this test checks trial behaviour, so it puts the firm on a trial.
select tests.clear_authentication();
update public.firms set status = 'trial' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));

-- Invite by phone, accept after OTP sign-in (auth stores phone without '+').
select lives_ok(format($$ select public.invite_member(%L, null, '98765 43210', '{contractor}') $$, current_setting('t.f')),
  'admin invites contractor by phone');
select tests.clear_authentication();
select tests.create_user('w@x.in', '919876543210');
select tests.authenticate_as(tests.get_user_id('w@x.in'));
select is(public.accept_pending_invitations(), 1, 'invitation accepted by phone match');
select is((select roles::text from public.firm_memberships where firm_id = current_setting('t.f')::uuid and user_id = auth.uid()),
  '{contractor}', 'W is contractor in F');

-- Seat limit: trial → starter limit 3. Admin + 2 existing users invited as core = 3.
select tests.clear_authentication();
select tests.create_user('s1@x.in');
select tests.create_user('s2@x.in');
select tests.create_user('s3@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select lives_ok(format($$ select public.invite_member(%L, 's1@x.in', null, '{site_engineer}') $$, current_setting('t.f')), 'core seat 2');
select lives_ok(format($$ select public.invite_member(%L, 's2@x.in', null, '{designer}') $$, current_setting('t.f')), 'core seat 3');
select throws_ok(format($$ select public.invite_member(%L, 's3@x.in', null, '{site_engineer}') $$, current_setting('t.f')),
  'P0001', 'core_seat_limit_reached', '4th core seat blocked');
select lives_ok(format($$ select public.invite_member(%L, null, '9876500001', '{labour}') $$, current_setting('t.f')),
  'free role invite still allowed at the limit');

-- Free-forever firm has no limit.
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select lives_ok(format($$ select public.invite_member(%L, 's3@x.in', null, '{site_engineer}') $$, current_setting('t.f')),
  'free_forever firm: 4th core seat allowed');

-- Review Focus #2: never leave a firm without an admin.
select throws_ok(format($$ select public.update_member_roles(%L, %L, '{project_manager}') $$, current_setting('t.f'), tests.get_user_id('adm@x.in')),
  'P0001', 'last_admin', 'cannot demote the last admin');
select throws_ok(format($$ select public.remove_member(%L, %L) $$, current_setting('t.f'), tests.get_user_id('adm@x.in')),
  'P0001', 'last_admin', 'cannot remove the last admin');

-- Review Focus #5: a removed member sees nothing of the firm.
select lives_ok(format($$ select public.remove_member(%L, %L) $$, current_setting('t.f'), tests.get_user_id('w@x.in')), 'admin removes W');
select tests.authenticate_as(tests.get_user_id('w@x.in'));
select is((select count(*)::int from public.firms where id = current_setting('t.f')::uuid), 0, 'removed member cannot see the firm');

-- Admin always holds every permission.
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select throws_ok(format($$ select public.set_role_permission(%L, 'admin', 'money.view', false) $$, current_setting('t.f')),
  'P0001', 'invalid_input', 'admin permissions cannot be overridden');

-- Non-admin cannot invite.
select tests.authenticate_as(tests.get_user_id('s1@x.in'));
select throws_ok(format($$ select public.invite_member(%L, 'z@x.in', null, '{labour}') $$, current_setting('t.f')),
  'P0001', 'not_authorized', 'site engineer cannot invite');

-- Read-only firm blocks invites.
select tests.clear_authentication();
update public.firms set status = 'trial', trial_ends_at = now() - interval '1 day' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select throws_ok(format($$ select public.invite_member(%L, 'z@x.in', null, '{labour}') $$, current_setting('t.f')),
  'P0001', 'firm_read_only', 'read-only firm cannot invite');

select * from finish();
rollback;
