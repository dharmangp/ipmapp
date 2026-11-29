-- Project files: private Storage bucket with path-based policies, file records, comments.
-- Object paths: {firm_id}/projects/{project_id}/{file_id}.{ext}

insert into storage.buckets (id, name, public, file_size_limit)
values ('project-files', 'project-files', false, 20971520)
on conflict (id) do nothing;

-- True when the caller may write to the project now: a member or manager, and the firm's write mode
-- allows it (free-role callers keep writing during the grace period).
create or replace function public.can_upload_to_project(p_project_id uuid)
returns boolean language plpgsql stable security definer set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(p_project_id);
  v_mode text;
begin
  if v_firm is null or not (public.is_project_member(p_project_id) or public.can_manage_project(p_project_id)) then
    return false;
  end if;
  v_mode := public.firm_write_mode(v_firm);
  return v_mode = 'full' or (v_mode = 'free_roles_only' and public.caller_is_free_role(v_firm));
end;
$$;

-- Single entry point for Storage policies. p_access: 'read' | 'write' | 'manage'.
-- Parses the path, checks the firm segment matches the project's firm, then the access rule.
create or replace function public.can_access_project_file(p_name text, p_access text)
returns boolean language plpgsql stable security definer set search_path = ''
as $$
declare
  v_parts text[] := string_to_array(coalesce(p_name, ''), '/');
  v_project uuid;
begin
  if cardinality(v_parts) < 4 or v_parts[2] <> 'projects' then
    return false;
  end if;
  v_project := public.try_uuid(v_parts[3]);
  if v_project is null or public.project_firm(v_project)::text is distinct from v_parts[1] then
    return false;
  end if;
  return case p_access
    when 'read' then public.can_view_project(v_project)
    when 'write' then public.can_upload_to_project(v_project)
    when 'manage' then public.can_manage_project(v_project)
    else false
  end;
end;
$$;

create policy project_files_read on storage.objects for select to authenticated
  using (bucket_id = 'project-files' and public.can_access_project_file(name, 'read'));
create policy project_files_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'project-files' and public.can_access_project_file(name, 'write'));
create policy project_files_delete on storage.objects for delete to authenticated
  using (bucket_id = 'project-files'
         and ((owner_id = auth.uid()::text and public.can_access_project_file(name, 'read'))
              or public.can_access_project_file(name, 'manage')));

-- Records an uploaded object. p_links keys: activity_id, update_id, snag_id, issue_id, caption.
create or replace function public.register_project_file(p_project_id uuid, p_path text, p_name text, p_mime text,
                                                        p_size_bytes bigint, p_kind public.file_kind,
                                                        p_links jsonb default '{}')
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(p_project_id);
  v_links jsonb := coalesce(p_links, '{}');
  v_activity uuid := public.try_uuid(v_links ->> 'activity_id');
  v_update uuid := public.try_uuid(v_links ->> 'update_id');
  v_snag uuid := public.try_uuid(v_links ->> 'snag_id');
  v_issue uuid := public.try_uuid(v_links ->> 'issue_id');
  v_id uuid;
begin
  if v_firm is null or not public.can_upload_to_project(p_project_id) then
    raise exception 'not_authorized';
  end if;
  if p_path is null or left(p_path, char_length(v_firm::text || '/projects/' || p_project_id::text || '/'))
                       <> v_firm::text || '/projects/' || p_project_id::text || '/'
     or char_length(trim(coalesce(p_name, ''))) = 0 or coalesce(p_size_bytes, -1) < 0 or p_kind is null
     or (v_activity is not null and not exists (select 1 from public.activities where id = v_activity and project_id = p_project_id))
     or (v_update is not null and not exists (select 1 from public.activity_updates where id = v_update and project_id = p_project_id))
     or (v_snag is not null and not exists (select 1 from public.snags where id = v_snag and project_id = p_project_id))
     or (v_issue is not null and not exists (select 1 from public.issues where id = v_issue and project_id = p_project_id)) then
    raise exception 'invalid_input';
  end if;

  insert into public.project_files (firm_id, project_id, kind, path, name, mime, size_bytes, caption,
                                    activity_id, update_id, snag_id, issue_id, uploaded_by)
  values (v_firm, p_project_id, p_kind, p_path, trim(p_name), p_mime, p_size_bytes,
          nullif(trim(coalesce(v_links ->> 'caption', '')), ''), v_activity, v_update, v_snag, v_issue, auth.uid())
  returning id into v_id;
  return v_id;
end;
$$;

-- Deletes the record and returns the object path so the client removes the stored object.
create or replace function public.delete_project_file(p_file_id uuid)
returns text language plpgsql security definer set search_path = ''
as $$
declare
  f public.project_files;
begin
  select * into f from public.project_files where id = p_file_id;
  if f.id is null or not ((f.uploaded_by = auth.uid() and public.can_view_project(f.project_id))
                          or public.can_manage_project(f.project_id)) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(f.firm_id, public.caller_is_free_role(f.firm_id));
  delete from public.project_files where id = p_file_id;
  return f.path;
end;
$$;

create or replace function public.add_comment(p_project_id uuid, p_body text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(p_project_id);
  v_id uuid;
begin
  if v_firm is null or not (public.is_project_member(p_project_id) or public.can_manage_project(p_project_id)) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, public.caller_is_free_role(v_firm));
  if char_length(trim(coalesce(p_body, ''))) not between 1 and 4000 then
    raise exception 'invalid_input';
  end if;
  insert into public.project_comments (firm_id, project_id, author_id, body)
  values (v_firm, p_project_id, auth.uid(), trim(p_body))
  returning id into v_id;
  return v_id;
end;
$$;

grant execute on function public.can_upload_to_project(uuid) to authenticated;
grant execute on function public.can_access_project_file(text, text) to authenticated;
grant execute on function public.register_project_file(uuid, text, text, text, bigint, public.file_kind, jsonb) to authenticated;
grant execute on function public.delete_project_file(uuid) to authenticated;
grant execute on function public.add_comment(uuid, text) to authenticated;
