-- Dec 5 2026 (run): quest screenshot uploads were blocked for everyone.
-- The quest-proof storage policies call app.my_creator_id() and app.is_admin(), but the authenticated
-- role could not execute them, so every upload failed the policy check with a 403.
grant execute on function app.my_creator_id() to authenticated;
grant execute on function app.is_admin() to authenticated;
