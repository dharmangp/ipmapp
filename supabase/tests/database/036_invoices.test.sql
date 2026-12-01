-- GST sales invoices: CGST+SGST vs IGST, per-line rounding and round-off, numbering per kind per FY with no
-- gaps, locking after issue, firm profile check, credit notes, variations, the public link and visibility.
begin;
select plan(24);

select tests.create_user('adm@x.in');
select tests.create_user('ac@x.in');
select tests.create_user('se@x.in');
select tests.create_user('b@g.in');
select tests.authenticate_as(tests.get_user_id('b@g.in'));
select public.create_firm('Firm G', null);
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever', gstin = '27AAPFU0939F1ZV', state_code = '27', address = 'Andheri, Mumbai',
  legal_name = 'Mehta Interiors LLP' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'ac@x.in', null, '{accountant}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence',
  '{"start_date":"2026-04-01","client_name":"Mr Sharma","site_address":"Bandra, Mumbai"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('se@x.in')]);
select tests.clear_authentication();
insert into public.variations (id, firm_id, project_id, title, amount_paise, status) values
  ('00000000-0000-0000-0000-0000000000a9', current_setting('t.f')::uuid, current_setting('t.p')::uuid, 'Extra wardrobe', 5000000, 'approved');

create temp table inv on commit drop as
select jsonb_build_object('project_id', current_setting('t.p'), 'kind', 'tax_invoice', 'place_of_supply', '27',
  'lines', jsonb_build_array(jsonb_build_object('description', 'Interior works – running bill 1', 'hsn_sac', '995411',
    'qty', 1, 'unit', 'job', 'rate_paise', 10000000, 'gst_rate', 18))) as j;
grant select on inv to authenticated;

select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select set_config('t.i1', public.save_invoice_draft((select j from inv))::text, true);
select is((select cgst_paise || '/' || sgst_paise || '/' || igst_paise || '/' || total_paise from public.sales_invoices
           where id = current_setting('t.i1')::uuid), '900000/900000/0/11800000', 'intra-state: CGST + SGST');
select is((select client_name || ' · ' || client_address from public.sales_invoices where id = current_setting('t.i1')::uuid),
  'Mr Sharma · Bandra, Mumbai', 'client defaults come from the project');
select public.save_invoice_draft((select j || jsonb_build_object('id', current_setting('t.i1'), 'place_of_supply', '29') from inv));
select is((select cgst_paise || '/' || igst_paise || '/' || total_paise from public.sales_invoices where id = current_setting('t.i1')::uuid),
  '0/1800000/11800000', 'inter-state: IGST');
select public.save_invoice_draft((select j || jsonb_build_object('id', current_setting('t.i1')) from inv));

-- Review Focus 1: rounding
select set_config('t.r', public.save_invoice_draft((select j || jsonb_build_object('lines', jsonb_build_array(jsonb_build_object(
  'description', 'Tiles', 'qty', 3, 'rate_paise', 33333, 'gst_rate', 18))) from inv))::text, true);
select is((select taxable_paise || '/' || cgst_paise || '/' || sgst_paise || '/' || round_off_paise || '/' || total_paise
           from public.sales_invoices where id = current_setting('t.r')::uuid), '99999/9000/9000/1/118000', 'per-line tax and round-off');

-- Review Focus 2: numbering
select is(public.issue_invoice(current_setting('t.i1')::uuid, '2026-11-20'), 'INV/2026-27/0001', 'first tax invoice');
select is(public.issue_invoice(current_setting('t.r')::uuid, '2026-11-21'), 'INV/2026-27/0002', 'second tax invoice');
select set_config('t.d', public.save_invoice_draft((select j from inv))::text, true);
select public.delete_invoice_draft(current_setting('t.d')::uuid);
select is(public.issue_invoice(public.save_invoice_draft((select j from inv)), '2026-11-22'), 'INV/2026-27/0003', 'a deleted draft leaves no gap');
select is(public.issue_invoice(public.save_invoice_draft((select j from inv)), '2026-03-31'), 'INV/2025-26/0001', '31 March is the old FY');
select is(public.issue_invoice(public.save_invoice_draft((select j from inv)), '2026-04-01'), 'INV/2026-27/0004', '1 April is the new FY');
select is(public.issue_invoice(public.save_invoice_draft((select j || '{"kind":"proforma"}'::jsonb from inv)), '2026-11-22'),
  'PI/2026-27/0001', 'proforma has its own series');
select throws_ok(format($$ select public.issue_invoice(%L, %L) $$, public.save_invoice_draft((select j from inv)),
  (now() at time zone 'Asia/Kolkata')::date + 30), 'P0001', 'invalid_time', 'issue date far ahead refused');

-- Review Focus 5: locked after issue
select throws_ok(format($$ select public.save_invoice_draft(%L) $$, (select j || jsonb_build_object('id', current_setting('t.i1')) from inv)),
  'P0001', 'invoice_locked', 'an issued invoice cannot be edited');

-- Firm profile needed for a tax invoice, not for a proforma.
select tests.clear_authentication();
update public.firms set gstin = null where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select throws_ok(format($$ select public.issue_invoice(%L, '2026-11-25') $$, public.save_invoice_draft((select j from inv))),
  'P0001', 'firm_profile_incomplete', 'no GSTIN: no tax invoice');
select lives_ok(format($$ select public.issue_invoice(%L, '2026-11-25') $$, public.save_invoice_draft((select j || '{"kind":"proforma"}'::jsonb from inv))),
  'no GSTIN: proforma still issues');
select tests.clear_authentication();
update public.firms set gstin = '27AAPFU0939F1ZV' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('ac@x.in'));

-- Credit notes
select is(public.issue_invoice(public.save_invoice_draft((select j || jsonb_build_object('kind', 'credit_note', 'original_invoice_id', current_setting('t.i1'),
  'lines', jsonb_build_array(jsonb_build_object('description', 'Discount', 'qty', 1, 'rate_paise', 1000000, 'gst_rate', 18))) from inv)), '2026-11-26'),
  'CN/2026-27/0001', 'credit note numbered in its own series');
select tests.clear_authentication();
select is(public.invoice_balance(current_setting('t.i1')::uuid), 10620000::bigint, 'credit note reduces the balance');
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select throws_ok(format($$ select public.save_invoice_draft(%L) $$, (select j || jsonb_build_object('kind', 'credit_note',
  'original_invoice_id', current_setting('t.i1')) from inv)), 'P0001', 'over_allocated', 'credit note above the balance refused');

-- An approved variation goes on one invoice only.
select public.save_invoice_draft((select j || jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('description', 'Extra wardrobe',
  'qty', 1, 'rate_paise', 5000000, 'gst_rate', 18, 'variation_id', '00000000-0000-0000-0000-0000000000a9'))) from inv));
select throws_ok(format($$ select public.save_invoice_draft(%L) $$, (select j || jsonb_build_object('lines', jsonb_build_array(jsonb_build_object(
  'description', 'Extra wardrobe', 'qty', 1, 'rate_paise', 5000000, 'gst_rate', 18, 'variation_id', '00000000-0000-0000-0000-0000000000a9'))) from inv)),
  'P0001', 'invalid_input', 'a variation already on an invoice');

-- Public link
select set_config('t.tok', (select public_token from public.sales_invoices where id = current_setting('t.r')::uuid), true);
select set_config('role', 'anon', true);
select is(public.public_invoice(current_setting('t.tok')) ->> 'number', 'INV/2026-27/0002', 'anyone with the link reads the invoice');
select ok(not (public.public_invoice(current_setting('t.tok')) ?| array['id', 'project_id', 'firm_id', 'created_by']), 'no internal ids');
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select public.reset_invoice_link(current_setting('t.r')::uuid);
select set_config('role', 'anon', true);
select is(public.public_invoice(current_setting('t.tok')), null, 'the old link stops working after a reset');
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select set_config('t.tok2', (select public_token from public.sales_invoices where id = current_setting('t.r')::uuid), true);
select public.cancel_invoice(current_setting('t.r')::uuid, 'Raised twice');
select set_config('role', 'anon', true);
select is(public.public_invoice(current_setting('t.tok2')), null, 'a cancelled invoice has no public link');

-- Visibility (Review Focus 4)
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select throws_ok(format($$ select public.get_invoice(%L) $$, current_setting('t.i1')), 'P0001', 'not_authorized', 'site engineer cannot read invoices');
select tests.authenticate_as(tests.get_user_id('b@g.in'));
select throws_ok(format($$ select public.get_invoice(%L) $$, current_setting('t.i1')), 'P0001', 'not_authorized', 'another firm cannot read invoices');

select * from finish();
rollback;
