-- Owner decision (2 Dec 2026): no payment module; IPMAPP is free for every firm. New firms start as free_forever, and
-- firms on a trial or past due become free_forever, which has full write access and no user or project limit.
-- Suspended firms stay suspended (the owner's choice, not billing). Statuses and write modes stay for later use.
alter table public.firms alter column status set default 'free_forever';
update public.firms set status = 'free_forever', past_due_since = null where status in ('trial', 'past_due');
