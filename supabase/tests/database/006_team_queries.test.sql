-- Team screen support: listing members with profile details, cancelling a pending invitation.
begin;
select plan(8);

select tests.create_user('adm@x.in', null, '{"full_name":"Asha Admin"}');
select tests.create_user('s1@x.in', null, '{"full_name":"Sunil Site"}');
select tests.create_user('out@x.in');

select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select public.invite_member(current_setting('t.f')::uuid, 's1@x.in', null, '{designer}');
select set_config('t.inv', public.invite_member(current_setting('t.f')::uuid, 'pending@x.in', null, '{site_engineer}')::text, true);

-- A member (not admin) can list the team, with names from profiles.
select tests.authenticate_as(tests.get_user_id('s1@x.in'));
select is((select count(*)::int from public.list_firm_members(current_setting('t.f')::uuid)), 2, 'two active members');
select is((select full_name from public.list_firm_members(current_setting('t.f')::uuid) where email = 'adm@x.in'),
  'Asha Admin', 'names come from profiles');
select is((select roles::text from public.list_firm_members(current_setting('t.f')::uuid) where email = 's1@x.in'),
  '{designer}', 'roles included');

-- An outsider cannot.
select tests.authenticate_as(tests.get_user_id('out@x.in'));
select throws_ok(format($$ select * from public.list_firm_members(%L) $$, current_setting('t.f')),
  'P0001', 'not_authorized', 'outsider cannot list members');

-- Only a member manager can cancel; cancelling frees the seat.
select tests.authenticate_as(tests.get_user_id('s1@x.in'));
select throws_ok(format($$ select public.cancel_invitation(%L) $$, current_setting('t.inv')),
  'P0001', 'not_authorized', 'non-admin cannot cancel');

-- core_seats_in_use is internal (not callable by clients), so read it as the database owner.
select tests.clear_authentication();
select is(public.core_seats_in_use(current_setting('t.f')::uuid), 3, 'pending invite holds a seat');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select lives_ok(format($$ select public.cancel_invitation(%L) $$, current_setting('t.inv')), 'admin cancels pending invite');
select tests.clear_authentication();
select is(public.core_seats_in_use(current_setting('t.f')::uuid), 2, 'seat freed');

select * from finish();
rollback;
