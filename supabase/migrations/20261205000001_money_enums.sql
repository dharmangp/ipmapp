-- Stage 5: new enum values on Stage 4 types. Kept in their own migration: Postgres can't use a value
-- inside the transaction that adds it.
alter type public.payment_party add value if not exists 'vendor';
alter type public.payment_kind add value if not exists 'vendor_bill';
alter type public.payment_kind add value if not exists 'vendor_advance';
