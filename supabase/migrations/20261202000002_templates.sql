-- Project templates: the default interior template (seeded for every firm), save-as-template, default, delete.

create or replace function public.seed_default_template(p_firm_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_template uuid;
begin
  insert into public.project_templates (firm_id, name, is_default)
  values (p_firm_id, 'Interior – full scope', true)
  returning id into v_template;

  -- Activity names, numbers and phases are the owner's; durations and dependencies are defaults.
  insert into public.template_activities
    (firm_id, template_id, phase_no, phase_name, position, code, name, default_days, depends_on_codes, optional, kind)
  select p_firm_id, v_template, v.phase_no, v.phase_name, v.position, v.code, v.name, v.days, v.deps, v.opt, v.kind::public.activity_kind
  from (values
    (1, 'Site prep & MEP rough-ins', 1, '1', 'Site Cleaning & Preparation', 1, '{}'::text[], false, 'standard'),
    (1, 'Site prep & MEP rough-ins', 2, '2', 'Site Marking & Layout', 1, '{1}', false, 'standard'),
    (1, 'Site prep & MEP rough-ins', 3, '3', 'Electrical Conduit Laying', 4, '{2}', false, 'standard'),
    (1, 'Site prep & MEP rough-ins', 4, '4', 'Plumbing Line Laying', 3, '{2}', false, 'standard'),
    (1, 'Site prep & MEP rough-ins', 5, '5', 'HVAC Line Laying', 3, '{2}', false, 'standard'),
    (2, 'Ceiling, walls & flooring', 6, '6', 'False Ceiling Framing', 4, '{3,5}', false, 'standard'),
    (2, 'Ceiling, walls & flooring', 7, '7', 'False Ceiling Board Installation & Finishing', 5, '{6}', false, 'standard'),
    (2, 'Ceiling, walls & flooring', 8, '8', 'Wall Surface Preparation', 3, '{3,4}', false, 'standard'),
    (2, 'Ceiling, walls & flooring', 9, '9', 'Primer & Base Coat Painting', 3, '{7,8}', false, 'standard'),
    (2, 'Ceiling, walls & flooring', 10, '10', 'Electrical Switch & Light Point Box Fixing', 2, '{9}', false, 'standard'),
    (2, 'Ceiling, walls & flooring', 11, '11', 'Tile / Stone Flooring Laying', 6, '{4}', true, 'standard'),
    (2, 'Ceiling, walls & flooring', 12, '12', 'Bathroom Fixtures Installation', 2, '{8,11}', false, 'standard'),
    (3, 'Carpentry & woodwork', 13, '13', 'Furniture Framework Marking & Measurement', 1, '{9}', false, 'standard'),
    (3, 'Carpentry & woodwork', 14, '14', 'Material Procurement for Carpentry', 5, '{13}', false, 'standard'),
    (3, 'Carpentry & woodwork', 15, '15', 'Plywood Structure Framing & Base Work', 8, '{14}', false, 'standard'),
    (3, 'Carpentry & woodwork', 16, '16', 'Laminate / Veneer Finishing', 6, '{15}', false, 'standard'),
    (3, 'Carpentry & woodwork', 17, '17', 'Shutter & Drawer Fixing', 4, '{16}', false, 'standard'),
    (3, 'Carpentry & woodwork', 18, '18', 'Hardware Installation', 2, '{17}', false, 'standard'),
    (3, 'Carpentry & woodwork', 19, '20', 'Furniture Polishing', 3, '{18}', true, 'standard'),
    (4, 'Finishing & installations', 20, '21', 'Final Cleaning & Inspection (pre-paint)', 1, '{18,20}', false, 'standard'),
    (4, 'Finishing & installations', 21, '22', 'Painting Final Coat', 4, '{21}', false, 'standard'),
    (4, 'Finishing & installations', 22, '19', 'Soft Furnishings (Curtains, Upholstery)', 2, '{22}', false, 'standard'),
    (4, 'Finishing & installations', 23, '23', 'Light Fixture Installation', 2, '{22}', false, 'standard'),
    (4, 'Finishing & installations', 24, '24', 'AC Installation', 1, '{22}', false, 'standard'),
    (4, 'Finishing & installations', 25, '25', 'Appliance Installation', 1, '{22}', false, 'standard'),
    (5, 'Handover', 26, '26', 'Deep Cleaning', 1, '{19,23,24,25}', false, 'standard'),
    (5, 'Handover', 27, '27', 'Client Walkthrough & Snag List', 1, '{26}', false, 'snag_walkthrough'),
    (5, 'Handover', 28, '28', 'Snag Rectification', 3, '{27}', false, 'snag_rectification'),
    (5, 'Handover', 29, '29', 'Final Handover', 1, '{28}', false, 'handover')
  ) as v(phase_no, phase_name, position, code, name, days, deps, opt, kind);

  return v_template;
end;
$$;

create or replace function public.seed_template_on_firm_insert()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.seed_default_template(new.id);
  return new;
end;
$$;

create trigger seed_template_on_firm_insert after insert on public.firms
  for each row execute function public.seed_template_on_firm_insert();

-- Backfill firms created before this migration.
select public.seed_default_template(f.id)
from public.firms f
where not exists (select 1 from public.project_templates t where t.firm_id = f.id);

-- Saves a project's current plan as a template (optionally replacing one). Skipped optional activities
-- are left out; sub-tasks become top-level rows; dependencies are kept as codes.
create or replace function public.save_project_as_template(p_project_id uuid, p_name text, p_replace_template_id uuid default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(p_project_id);
  v_template uuid;
begin
  if v_firm is null or not public.can_manage_project(p_project_id) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  if char_length(trim(coalesce(p_name, ''))) not between 2 and 120 then
    raise exception 'invalid_input';
  end if;

  if p_replace_template_id is not null then
    if not public.has_role(v_firm, '{admin}') then
      raise exception 'not_authorized';
    end if;
    update public.project_templates set name = trim(p_name)
    where id = p_replace_template_id and firm_id = v_firm
    returning id into v_template;
    if v_template is null then
      raise exception 'invalid_input';
    end if;
    delete from public.template_activities where template_id = v_template;
  else
    insert into public.project_templates (firm_id, name, created_by)
    values (v_firm, trim(p_name), auth.uid())
    returning id into v_template;
  end if;

  with kept as (
    select a.id, a.code, a.name, a.kind, a.optional, a.planned_start, a.planned_end,
           ph.position as phase_pos, ph.name as phase_name,
           row_number() over (order by ph.position, coalesce(pa.position, a.position), a.parent_id nulls first, a.position) as pos
    from public.activities a
    join public.project_phases ph on ph.id = a.phase_id
    left join public.activities pa on pa.id = a.parent_id
    where a.project_id = p_project_id and not (a.status = 'skipped' and a.optional)
  )
  insert into public.template_activities
    (firm_id, template_id, phase_no, phase_name, position, code, name, default_days, depends_on_codes, optional, kind)
  select v_firm, v_template,
         dense_rank() over (order by k.phase_pos), k.phase_name, k.pos::int, k.code, k.name,
         (k.planned_end - k.planned_start + 1),
         coalesce((select array_agg(dk.code order by dk.pos)
                   from public.activity_dependencies d join kept dk on dk.id = d.depends_on_id
                   where d.activity_id = k.id), '{}'),
         k.optional, k.kind
  from kept k;

  return v_template;
end;
$$;

create or replace function public.set_default_template(p_template_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_firm uuid;
begin
  select firm_id into v_firm from public.project_templates where id = p_template_id;
  if v_firm is null or not public.has_role(v_firm, '{admin}') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  update public.project_templates set is_default = false where firm_id = v_firm and is_default;
  update public.project_templates set is_default = true where id = p_template_id;
end;
$$;

create or replace function public.delete_template(p_template_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_firm uuid;
  v_was_default boolean;
begin
  select firm_id, is_default into v_firm, v_was_default from public.project_templates where id = p_template_id;
  if v_firm is null or not public.has_role(v_firm, '{admin}') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  if (select count(*) from public.project_templates where firm_id = v_firm) <= 1 then
    raise exception 'invalid_input';
  end if;
  delete from public.project_templates where id = p_template_id;
  if v_was_default then
    update public.project_templates set is_default = true
    where id = (select id from public.project_templates where firm_id = v_firm order by created_at, id limit 1);
  end if;
end;
$$;

grant execute on function public.save_project_as_template(uuid, text, uuid) to authenticated;
grant execute on function public.set_default_template(uuid) to authenticated;
grant execute on function public.delete_template(uuid) to authenticated;
