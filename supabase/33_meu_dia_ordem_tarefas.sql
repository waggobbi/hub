-- =====================================================================
-- Meu Dia: ordem das tarefas (arrastar para mudar a posição)
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada. Não apaga nenhum dado.
--
-- ordem: posição da tarefa na lista (1 = primeira).
-- Vazio = ainda não arrumada; fica no fim, pela ordem de antes.
-- =====================================================================
alter table public.md_tarefas add column if not exists ordem int;
