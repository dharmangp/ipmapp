-- Stage 7A: new alert kinds (own migration: enum values must commit before use).
alter type public.alert_kind add value if not exists 'lead_follow_up';
alter type public.alert_kind add value if not exists 'approval_pending';
alter type public.alert_kind add value if not exists 'approval_overdue';
