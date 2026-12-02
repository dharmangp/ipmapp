-- Stage 8 review fixes. A project's budget was readable through the REST API by anyone who could see the project;
-- the app only shows it through get_project (managers and money.view). Ask IPMAPP reads tables as the person, so the
-- column is now hidden from the API, as boq_lines' money columns are.
revoke select on public.projects from authenticated, anon;
grant select (id, firm_id, name, client_name, client_phone, client_email, site_address, lat, lng, geofence_m, type, area_sqft,
              start_date, target_date, status, created_by, created_at)
  on public.projects to authenticated;
