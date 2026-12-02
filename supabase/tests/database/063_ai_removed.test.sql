-- Owner decision (2 Dec 2026): the AI features are removed. Their tables, functions and plan column are gone;
-- the DPR's work-done text (typed by hand) and the hidden project budget column stay.
begin;
select plan(8);

select hasnt_table('public', 'ai_usage', 'the AI usage log is gone');
select hasnt_type('public', 'ai_feature', 'the AI feature type is gone');
select hasnt_column('public', 'plans', 'ai_monthly_limit', 'plans have no AI limit');
select hasnt_function('public', 'ai_begin', 'ai_begin is gone');
select hasnt_function('public', 'admin_set_plan_ai_limit', 'the owner AI limit RPC is gone');
select hasnt_function('public', 'create_project_from_proposal', 'the AI proposal save is gone');
select ok(not exists (select 1 from pg_proc p, unnest(p.proargnames) a where p.proname = 'admin_list_firms' and a = 'ai_used_month'), 'the owner firm list has no AI column');
select has_column('public', 'dprs', 'work_done', 'the DPR keeps its work-done text');

select * from finish();
rollback;
