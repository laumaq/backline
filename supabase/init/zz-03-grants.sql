-- Grants exécutés en dernier (après création des rôles par l'image et des
-- tables par base.sql / schema.sql).
grant usage on schema public to anon, authenticated, service_role;
grant all on all tables in schema public to anon, authenticated, service_role;
grant all on all sequences in schema public to anon, authenticated, service_role;
