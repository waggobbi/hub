-- =====================================================================
-- Escalas: padrão de folga "trabalha só sábado" e "trabalha só domingo"
-- Para quem não alterna: trabalha todo sábado e folga todo domingo (ou o contrário).
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada. Precisa do script 08.
-- =====================================================================

alter table public.esc_padroes drop constraint if exists esc_padroes_fds_check;
alter table public.esc_padroes add constraint esc_padroes_fds_check
  check (fds in ('alterna', 'folga', 'trabalha', 'so_sabado', 'so_domingo'));

-- Conferência: deve mostrar a regra nova com so_sabado e so_domingo.
select pg_get_constraintdef(oid) from pg_constraint where conname = 'esc_padroes_fds_check';
