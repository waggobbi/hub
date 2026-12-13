-- =====================================================================
-- Meu Dia: matriz de Eisenhower (urgente x importante) nas tarefas
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada. Não apaga nenhum dado.
--
-- quadrante:  1 = Fazer agora   (urgente e importante)
--             2 = Agendar       (importante, sem urgência)
--             3 = Delegar       (urgente, pouco importante)
--             4 = Deixar de lado (nem urgente nem importante)
--             vazio = ainda não classificada
-- =====================================================================
alter table public.md_tarefas add column if not exists quadrante smallint;

do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'md_tarefas_quadrante_ck') then
    alter table public.md_tarefas add constraint md_tarefas_quadrante_ck check (quadrante between 1 and 4);
  end if;
end $$;
