-- Stage 8: the DPR's work-done text (the AI DPR draft fills it) and saving an AI project proposal in one transaction.

alter table public.dprs add column work_done text;

create or replace function public.save_dpr(p_project uuid, p_date date, p jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := public.assert_dpr_writer(p_project, p_date);
  v jsonb := coalesce(p, '{}');
  d public.dprs;
begin
  insert into public.dprs (firm_id, project_id, date, updated_by) values (v_firm, p_project, p_date, auth.uid())
  on conflict (project_id, date) do nothing;
  select * into d from public.dprs where project_id = p_project and date = p_date for update;
  if d.status = 'submitted' then
    raise exception 'already_submitted';
  end if;
  update public.dprs set
    work_done = case when v ? 'work_done' then nullif(trim(coalesce(v ->> 'work_done', '')), '') else work_done end,
    manpower_note = case when v ? 'manpower_note' then nullif(trim(coalesce(v ->> 'manpower_note', '')), '') else manpower_note end,
    hindrances = case when v ? 'hindrances' then nullif(trim(coalesce(v ->> 'hindrances', '')), '') else hindrances end,
    safety = case when v ? 'safety' then nullif(trim(coalesce(v ->> 'safety', '')), '') else safety end,
    tomorrow_note = case when v ? 'tomorrow_note' then nullif(trim(coalesce(v ->> 'tomorrow_note', '')), '') else tomorrow_note end,
    weather = case when v ? 'weather' then nullif(trim(coalesce(v ->> 'weather', '')), '') else weather end,
    updated_by = auth.uid(), updated_at = now()
  where id = d.id;
  return d.id;
end;
$$;

create or replace function public.get_dpr(p_project uuid, p_date date)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  d public.dprs;
begin
  if p_date is null or not public.can_view_project(p_project) then
    raise exception 'not_authorized';
  end if;
  select * into d from public.dprs where project_id = p_project and date = p_date;
  return jsonb_build_object(
    'id', d.id, 'project_id', p_project, 'date', p_date, 'status', coalesce(d.status, 'draft'),
    'work_done', d.work_done, 'manpower_note', d.manpower_note, 'hindrances', d.hindrances, 'safety', d.safety, 'tomorrow_note', d.tomorrow_note,
    'weather', d.weather, 'shared_with_client', coalesce(d.shared_with_client, false),
    'submitted_by_name', (select full_name from public.profiles where id = d.submitted_by), 'submitted_at', d.submitted_at,
    'sections', case when d.status = 'submitted' then d.snapshot else public.dpr_sections(p_project, p_date) end);
end;
$$;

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
    'work_done', d.work_done, 'manpower_note', d.manpower_note, 'hindrances', d.hindrances, 'safety', d.safety, 'tomorrow_note', d.tomorrow_note,
    'weather', d.weather, 'shared_with_client', d.shared_with_client,
    'submitted_by_name', (select full_name from public.profiles where id = d.submitted_by), 'submitted_at', d.submitted_at,
    'sections', d.snapshot);
end;
$$;

-- p_proposal: {template_id?, skip_codes: [code] (optional activities only), days: {code: 1..365},
--              add: [{phase_no, name, days}], budget: [{cost_head_id, amount_paise}]}. All-or-nothing.
create or replace function public.create_project_from_proposal(p_firm uuid, p_name text, p_details jsonb, p_proposal jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  p jsonb := coalesce(p_proposal, '{}');
  v_project uuid;
  v_code text;
  v_days int;
  v_phase uuid;
  a jsonb;
begin
  v_project := public.create_project(p_firm, p_name, p_details, public.try_uuid(p ->> 'template_id'));
  for v_code in select jsonb_array_elements_text(coalesce(p -> 'skip_codes', '[]')) loop
    update public.activities set status = 'skipped' where project_id = v_project and code = v_code and optional;
    if not found then
      raise exception 'invalid_input';
    end if;
  end loop;
  for v_code in select jsonb_object_keys(coalesce(p -> 'days', '{}')) loop
    begin
      v_days := (p -> 'days' ->> v_code)::int;
    exception when others then
      raise exception 'invalid_input';
    end;
    if v_days is null or v_days not between 1 and 365 then
      raise exception 'invalid_input';
    end if;
    update public.activities set default_days = v_days where project_id = v_project and code = v_code;
    if not found then
      raise exception 'invalid_input';
    end if;
  end loop;
  for a in select * from jsonb_array_elements(coalesce(p -> 'add', '[]')) loop
    select id into v_phase from public.project_phases where project_id = v_project and position = (a ->> 'phase_no')::int;
    if v_phase is null then
      raise exception 'invalid_input';
    end if;
    perform public.add_activity(v_phase, a ->> 'name', coalesce((a ->> 'days')::int, 1));
  end loop;
  perform public.schedule_project(v_project);
  if jsonb_typeof(p -> 'budget') = 'array' and jsonb_array_length(p -> 'budget') > 0 then
    perform public.set_project_budgets(v_project,
      (select jsonb_object_agg(coalesce(b ->> 'cost_head_id', ''), b -> 'amount_paise') from jsonb_array_elements(p -> 'budget') b));
  end if;
  return v_project;
end;
$$;

grant execute on function public.create_project_from_proposal(uuid, text, jsonb, jsonb) to authenticated;
