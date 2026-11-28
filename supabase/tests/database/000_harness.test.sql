-- Proves the local test helpers in seed.sql work: user creation and impersonation.
begin;
select plan(2);

select isnt(tests.create_user('a@x.in'), null, 'creates a user');

select tests.authenticate_as(tests.get_user_id('a@x.in'));
select is(auth.uid(), tests.get_user_id('a@x.in'), 'auth.uid() is the impersonated user');

select * from finish();
rollback;
