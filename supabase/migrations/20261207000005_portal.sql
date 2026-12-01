-- Stage 7A: the client portal. Portal clients read their projects only through these functions (they are outside
-- can_view_project); they decide variations, sign off the snag list and the handover, and comment (add_comment).

-- Firm staff may preview the portal; otherwise the caller must be the project's portal client. Internal.
create or replace function public.assert_portal_reader(p_project uuid)
returns void language plpgsql stable security definer set search_path = ''
as $$
begin
  if p_project is null or not (public.is_portal_client(p_project) or public.can_view_project(p_project)) then
    raise exception 'not_authorized';
  end if;
end;
$$;

create or replace function public.portal_projects()
returns setof jsonb language sql stable security definer set search_path = ''
as $$
  select jsonb_build_object('id', p.id, 'firm_id', p.firm_id, 'firm_name', coalesce(f.legal_name, f.name), 'name', p.name,
    'status', p.status, 'pct', public.project_progress(p.id),
    'next_activity', (select jsonb_build_object('name', a.name, 'planned_start', a.planned_start) from public.activities a
                      where a.project_id = p.id and a.parent_id is null and a.status not in ('done', 'skipped')
                      order by a.planned_start, a.position limit 1),
    'pending_approvals', (select count(*) from public.approval_items i where i.project_id = p.id and i.status = 'pending'))
  from public.project_members pm
  join public.projects p on p.id = pm.project_id
  join public.firms f on f.id = p.firm_id
  join public.firm_memberships m on m.firm_id = p.firm_id and m.user_id = pm.user_id and m.status = 'active' and 'client' = any (m.roles)
  where pm.user_id = auth.uid()
  order by f.name, p.name
$$;

create or replace function public.portal_project(p_project uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  p public.projects;
begin
  perform public.assert_portal_reader(p_project);
  select * into p from public.projects where id = p_project;
  return jsonb_build_object(
    'project', jsonb_build_object('id', p.id, 'name', p.name, 'status', p.status, 'start_date', p.start_date, 'target_date', p.target_date,
      'pct', public.project_progress(p.id),
      'firm_name', (select coalesce(legal_name, name) from public.firms where id = p.firm_id)),
    'phases', coalesce((select jsonb_agg(jsonb_build_object('name', ph.name,
        'pct', coalesce((select round(avg(a.progress_pct))::int from public.activities a
                         where a.phase_id = ph.id and a.parent_id is null and a.status <> 'skipped'), 0),
        'activities', coalesce((select jsonb_agg(jsonb_build_object('code', a.code, 'name', a.name, 'status', a.status,
                                  'planned_start', a.planned_start, 'planned_end', a.planned_end) order by a.position)
                                from public.activities a where a.phase_id = ph.id and a.parent_id is null), '[]'::jsonb))
        order by ph.position)
      from public.project_phases ph where ph.project_id = p.id), '[]'::jsonb),
    'upcoming', coalesce((select jsonb_agg(u) from (
        select jsonb_build_object('code', a.code, 'name', a.name, 'status', a.status, 'planned_start', a.planned_start,
                                  'planned_end', a.planned_end) u
        from public.activities a where a.project_id = p.id and a.parent_id is null and a.status not in ('done', 'skipped')
        order by a.planned_start, a.position limit 5) x), '[]'::jsonb),
    'photos', coalesce((select jsonb_agg(ph) from (
        select jsonb_build_object('path', f.path, 'caption', f.caption, 'created_at', f.created_at) ph
        from public.project_files f where f.project_id = p.id and f.kind = 'photo' and f.issue_id is null
        order by f.created_at desc limit 300) x), '[]'::jsonb),
    'reports', coalesce((select jsonb_agg(jsonb_build_object('id', d.id, 'date', d.date) order by d.date desc)
      from public.dprs d where d.project_id = p.id and d.shared_with_client and d.status = 'submitted'), '[]'::jsonb),
    'money', jsonb_build_object(
      'invoices', coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'number', i.number, 'kind', i.kind, 'issue_date', i.issue_date,
          'total_paise', i.total_paise, 'balance_paise', case when i.kind = 'tax_invoice' then public.invoice_balance(i.id) else 0 end,
          'public_token', i.public_token) order by i.issue_date desc, i.number desc)
        from public.sales_invoices i where i.project_id = p.id and i.status = 'issued'), '[]'::jsonb),
      'receipts', coalesce((select jsonb_agg(jsonb_build_object('received_on', r.received_on, 'amount_paise', r.amount_paise, 'mode', r.mode)
          order by r.received_on desc)
        from public.client_receipts r where r.project_id = p.id and not r.cancelled), '[]'::jsonb),
      'balance_due_paise', (select coalesce(sum(public.invoice_balance(i.id)), 0) from public.sales_invoices i
                            where i.project_id = p.id and i.status = 'issued' and i.kind = 'tax_invoice')),
    'variations', coalesce((select jsonb_agg(jsonb_build_object('id', v.id, 'title', v.title, 'description', v.description,
        'amount_paise', v.amount_paise, 'status', v.status, 'decided_via', v.decided_via, 'client_comment', v.client_comment,
        'decided_at', v.decided_at) order by v.created_at desc)
      from public.variations v where v.project_id = p.id), '[]'::jsonb),
    'snags', coalesce((select jsonb_agg(jsonb_build_object('title', s.title, 'room', s.room, 'status', s.status, 'due_date', s.due_date)
        order by s.status, s.created_at)
      from public.snags s where s.project_id = p.id), '[]'::jsonb),
    'signoffs', jsonb_build_object(
      'snag_list', (select jsonb_build_object('accepted', s.accepted, 'comment', s.comment, 'at', s.created_at,
                      'by_name', (select full_name from public.profiles where id = s.signed_by))
                    from public.client_signoffs s where s.project_id = p.id and s.kind = 'snag_list' order by s.created_at desc limit 1),
      'handover', (select jsonb_build_object('accepted', s.accepted, 'comment', s.comment, 'at', s.created_at,
                     'by_name', (select full_name from public.profiles where id = s.signed_by))
                   from public.client_signoffs s where s.project_id = p.id and s.kind = 'handover' order by s.created_at desc limit 1)),
    'open_snags', (select count(*) from public.snags s where s.project_id = p.id and s.status = 'open'),
    'approvals', coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'title', i.title, 'room', i.room, 'category', i.category,
        'status', i.status, 'revision', i.revision, 'due_date', i.due_date)
        order by case i.status when 'pending' then 0 else 1 end, i.due_date nulls last, i.created_at)
      from public.approval_items i where i.project_id = p.id and i.status <> 'draft'), '[]'::jsonb),
    'comments', coalesce((select jsonb_agg(c order by c ->> 'created_at') from (
        select jsonb_build_object('author_name', (select full_name from public.profiles where id = pc.author_id), 'body', pc.body,
                                  'created_at', pc.created_at, 'mine', pc.author_id = auth.uid()) c
        from public.project_comments pc where pc.project_id = p.id order by pc.created_at desc limit 100) x), '[]'::jsonb));
end;
$$;

-- A shared, submitted DPR in the get_dpr shape.
create or replace function public.portal_dpr(p_dpr uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  d public.dprs;
begin
  select * into d from public.dprs where id = p_dpr;
  if d.id is null or not d.shared_with_client or d.status <> 'submitted' then
    raise exception 'not_authorized';
  end if;
  perform public.assert_portal_reader(d.project_id);
  return jsonb_build_object(
    'id', d.id, 'project_id', d.project_id, 'date', d.date, 'status', d.status,
    'manpower_note', d.manpower_note, 'hindrances', d.hindrances, 'safety', d.safety, 'tomorrow_note', d.tomorrow_note,
    'weather', d.weather, 'shared_with_client', d.shared_with_client,
    'submitted_by_name', (select full_name from public.profiles where id = d.submitted_by), 'submitted_at', d.submitted_at,
    'sections', d.snapshot);
end;
$$;

create or replace function public.client_decide_variation(p_variation uuid, p_approve boolean, p_comment text)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v public.variations;
  v_comment text := nullif(trim(coalesce(p_comment, '')), '');
begin
  select * into v from public.variations where id = p_variation for update;
  if v.id is null or not public.is_portal_client(v.project_id) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v.firm_id, true);
  if v.status <> 'draft' then
    raise exception 'invalid_state';
  end if;
  if p_approve is null or (not p_approve and v_comment is null) then
    raise exception 'invalid_input';
  end if;
  update public.variations set status = case when p_approve then 'approved' else 'rejected' end::public.variation_status,
    decided_at = now(), decided_by = auth.uid(), decided_via = 'client', client_comment = v_comment
  where id = p_variation;
end;
$$;

-- Redefined from Stage 2: also records who decided.
create or replace function public.set_variation_status(p_variation_id uuid, p_status public.variation_status)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_project uuid := (select project_id from public.variations where id = p_variation_id);
begin
  perform public.assert_can_manage(v_project);
  update public.variations
  set status = p_status, decided_at = case when p_status in ('approved', 'rejected') then now() end,
      decided_by = case when p_status in ('approved', 'rejected') then auth.uid() end,
      decided_via = case when p_status in ('approved', 'rejected') then 'firm' end
  where id = p_variation_id;
end;
$$;

-- The client accepts or rejects (with a comment) the snag list or the handover; an accepted handover needs no open snag.
create or replace function public.client_signoff(p_project uuid, p_kind public.signoff_kind, p_accept boolean, p_comment text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(p_project);
  v_comment text := nullif(trim(coalesce(p_comment, '')), '');
  v_id uuid;
begin
  if v_firm is null or not public.is_portal_client(p_project) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, true);
  if p_kind is null or p_accept is null or (not p_accept and v_comment is null) then
    raise exception 'invalid_input';
  end if;
  perform 1 from public.projects where id = p_project for update;
  if p_kind = 'handover' and p_accept and exists (select 1 from public.snags where project_id = p_project and status = 'open') then
    raise exception 'open_snags';
  end if;
  insert into public.client_signoffs (firm_id, project_id, kind, accepted, comment, signed_by)
  values (v_firm, p_project, p_kind, p_accept, v_comment, auth.uid())
  returning id into v_id;
  return v_id;
end;
$$;

-- Redefined from the approvals migration: the handover activity also waits for the client's accepted sign-off.
create or replace function public.activity_status_gate()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if new.status in ('in_progress', 'done') and old.status is distinct from new.status
     and old.status not in ('in_progress', 'done')
     and exists (select 1 from public.approval_activity_links l join public.approval_items i on i.id = l.item_id
                 where l.activity_id = new.id and i.blocks_activities and i.status <> 'approved') then
    raise exception 'approvals_pending';
  end if;
  if new.kind = 'handover' and new.status = 'done' and old.status is distinct from 'done'
     and not coalesce((select s.accepted from public.client_signoffs s where s.project_id = new.project_id and s.kind = 'handover'
                       order by s.created_at desc limit 1), false) then
    raise exception 'signoff_pending';
  end if;
  return new;
end;
$$;

grant execute on function public.portal_projects() to authenticated;
grant execute on function public.portal_project(uuid) to authenticated;
grant execute on function public.portal_dpr(uuid) to authenticated;
grant execute on function public.client_decide_variation(uuid, boolean, text) to authenticated;
grant execute on function public.client_signoff(uuid, public.signoff_kind, boolean, text) to authenticated;
