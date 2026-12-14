-- =====================================================================
-- Escalas: marcação BH (banco de horas)
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- BH é só para organização: não conta como folga.
-- =====================================================================
alter table public.esc_dias drop constraint if exists esc_dias_tipo_check;
alter table public.esc_dias add constraint esc_dias_tipo_check check (tipo in ('T', 'F', 'FR', 'FE', 'BH'));
