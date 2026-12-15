-- =====================================================================
-- Grupo de Apoio: tirar do quadro de fim de semana de UMA operação só
-- A pessoa do apoio colocada num horário aparece no mesmo horário de todas
-- as operações que ela ajuda. A coluna apoio_fora guarda as operações de
-- onde ela foi tirada naquele horário (ela continua nas outras).
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada. Precisa dos scripts 22 e 27.
-- =====================================================================

alter table public.esc_fds_linhas add column if not exists apoio_fora bigint[] not null default '{}';

-- Conferência: deve mostrar a coluna nova.
select column_name, data_type, column_default
  from information_schema.columns
 where table_schema = 'public' and table_name = 'esc_fds_linhas' and column_name = 'apoio_fora';
