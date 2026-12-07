begin;
-- Match other private entry points: guard functions are not executable directly by authenticated.
alter function alpha_private.business_capabilities() security definer;
commit;
