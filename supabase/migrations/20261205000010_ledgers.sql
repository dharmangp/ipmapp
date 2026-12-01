-- Stage 5: ledgers for vendors, workers, contractors, clients (by project) and projects. Debit and credit
-- per entry; the app computes the running balance. Only money that moved counts as paid (marked paid or
-- confirmed).

-- Every entry of one party, all dates. Internal.
create or replace function public.ledger_entries(p_firm uuid, p_kind text, p_id uuid)
returns table (on_date date, ref text, description text, debit_paise bigint, credit_paise bigint)
language sql stable security definer set search_path = ''
as $$
  -- vendor: bills (credit), payments made (debit)
  select b.bill_date, b.bill_no, 'Bill' || coalesce(' · ' || (select name from public.projects where id = b.project_id), ''),
         0::bigint, b.total_paise
  from public.purchase_bills b where p_kind = 'vendor' and b.vendor_id = p_id and b.firm_id = p_firm and not b.cancelled
  union all
  select p.paid_on, concat_ws(' ', p.mode::text, p.reference), 'Payment', p.amount_paise, 0
  from public.payments p where p_kind = 'vendor' and p.vendor_id = p_id and p.firm_id = p_firm
    and p.status in ('pending_verification', 'confirmed')
  -- worker: day pay (credit), payments made and write-offs (debit)
  union all
  select d.date, d.day_type::text, coalesce((select name from public.projects where id = d.project_id), ''),
         0, round(public.day_units(d.day_type, w.pay_type) * public.day_rate_paise(w, d.date))::bigint
  from public.attendance_days d join public.workers w on w.id = d.worker_id
  where p_kind = 'worker' and d.worker_id = p_id and w.firm_id = p_firm
    and public.day_units(d.day_type, w.pay_type) > 0
  union all
  select p.paid_on, p.kind::text, coalesce(p.note, 'Payment'), p.amount_paise, 0
  from public.payments p where p_kind = 'worker' and p.worker_id = p_id and p.firm_id = p_firm
    and p.status in ('pending_verification', 'confirmed')
  union all
  select s.up_to, 'write-off', coalesce(s.reason, 'Written off'),
         greatest(s.balance_paise, 0), greatest(-s.balance_paise, 0)
  from public.labour_settlements s where p_kind = 'worker' and s.worker_id = p_id and s.firm_id = p_firm and s.written_off
  -- contractor: approved requests (credit), payments made and write-offs (debit)
  union all
  select p.created_at::date, coalesce(p.stage::text, p.kind::text), coalesce(p.note, 'Request'), 0, p.amount_paise
  from public.payments p where p_kind = 'contractor' and p.contractor_id = p_id and p.firm_id = p_firm
    and p.kind = 'contractor_request' and p.status in ('pending', 'pending_verification', 'confirmed')
  union all
  select p.paid_on, concat_ws(' ', p.mode::text, p.reference), 'Payment', p.amount_paise, 0
  from public.payments p where p_kind = 'contractor' and p.contractor_id = p_id and p.firm_id = p_firm
    and p.status in ('pending_verification', 'confirmed')
  union all
  select s.up_to, 'write-off', coalesce(s.reason, 'Written off'),
         greatest(s.balance_paise, 0), greatest(-s.balance_paise, 0)
  from public.labour_settlements s where p_kind = 'contractor' and s.contractor_id = p_id and s.firm_id = p_firm and s.written_off
  -- client (by project): tax invoices (debit), receipts and credit notes (credit)
  union all
  select i.issue_date, i.number, case i.kind when 'tax_invoice' then 'Tax invoice' else 'Credit note' end,
         case when i.kind = 'tax_invoice' then i.total_paise else 0 end,
         case when i.kind = 'credit_note' then i.total_paise else 0 end
  from public.sales_invoices i where p_kind = 'client' and i.project_id = p_id and i.firm_id = p_firm
    and i.status = 'issued' and i.kind in ('tax_invoice', 'credit_note')
  union all
  select r.received_on, r.number, 'Receipt' || coalesce(' · ' || r.reference, ''), 0, r.amount_paise
  from public.client_receipts r where p_kind in ('client', 'project') and r.project_id = p_id and r.firm_id = p_firm and not r.cancelled
  -- project: spending (debit), client receipts (credit, above)
  union all
  select e.spent_on, 'expense', e.description, e.amount_paise, 0
  from public.expenses e where p_kind = 'project' and e.project_id = p_id and e.firm_id = p_firm and e.status = 'approved'
  union all
  select b.bill_date, b.bill_no, 'Bill · ' || (select name from public.vendors where id = b.vendor_id), b.total_paise, 0
  from public.purchase_bills b where p_kind = 'project' and b.project_id = p_id and b.firm_id = p_firm and not b.cancelled
  union all
  select d.date, 'labour', w.name, round(public.day_units(d.day_type, w.pay_type) * public.day_rate_paise(w, d.date))::bigint, 0
  from public.attendance_days d join public.workers w on w.id = d.worker_id
  where p_kind = 'project' and d.project_id = p_id and w.firm_id = p_firm and public.day_units(d.day_type, w.pay_type) > 0
  union all
  select c.date, 'chowk', c.trade || ' × ' || c.headcount, c.amount_paise, 0
  from public.chowk_entries c where p_kind = 'project' and c.project_id = p_id and c.firm_id = p_firm
  union all
  select p.created_at::date, 'contractor', coalesce((select name from public.contractors where id = p.contractor_id), ''), p.amount_paise, 0
  from public.payments p where p_kind = 'project' and p.project_id = p_id and p.firm_id = p_firm
    and p.kind = 'contractor_request' and p.status in ('pending', 'pending_verification', 'confirmed')
$$;

create or replace function public.ledger(p_firm uuid, p_kind text, p_id uuid, p_from date, p_to date)
returns table (on_date date, ref text, description text, debit_paise bigint, credit_paise bigint)
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_ok boolean;
  v_net bigint;
begin
  if p_kind is null or p_kind not in ('vendor', 'worker', 'contractor', 'client', 'project') or p_from is null or p_to is null
     or p_to < p_from or p_id is null then
    raise exception 'invalid_input';
  end if;
  v_ok := public.is_firm_member(p_firm) and case p_kind
    when 'vendor' then public.can_view_accounts(p_firm)
                       and exists (select 1 from public.vendors where id = p_id and firm_id = p_firm)
    when 'client' then public.can_view_accounts(p_firm) and public.project_firm(p_id) = p_firm
    when 'project' then public.can_view_spend(p_firm) and public.project_firm(p_id) = p_firm and public.can_view_project(p_id)
    when 'worker' then exists (select 1 from public.workers where id = p_id and firm_id = p_firm)
                       and public.can_see_pay_of(p_firm, p_id)
    else exists (select 1 from public.contractors where id = p_id and firm_id = p_firm)
         and (public.can_view_pay(p_firm) or public.has_permission(p_firm, 'labour.manage') or public.is_person_self(null, p_id))
  end;
  if not coalesce(v_ok, false) then
    raise exception 'not_authorized';
  end if;
  select coalesce(sum(e.credit_paise - e.debit_paise), 0) into v_net
  from public.ledger_entries(p_firm, p_kind, p_id) e where e.on_date < p_from;
  return query
  select p_from, null::text, 'Opening balance'::text, greatest(-v_net, 0), greatest(v_net, 0)
  union all
  (select e.on_date, e.ref, e.description, e.debit_paise, e.credit_paise
   from public.ledger_entries(p_firm, p_kind, p_id) e
   where e.on_date between p_from and p_to
   order by e.on_date, e.ref);
end;
$$;

grant execute on function public.ledger(uuid, text, uuid, date, date) to authenticated;
