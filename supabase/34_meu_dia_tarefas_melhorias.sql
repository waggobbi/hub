-- =====================================================================
-- Meu Dia: melhorias nas tarefas (subtarefas, repetição, etiquetas)
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada. Não apaga nenhum dado.
--
-- subtarefas: passos dentro da tarefa, lista [{"t":"texto","f":true/false}]
-- repetir:    diaria | uteis (seg a sex) | semanal | mensal | vazio = não repete
--             Ao concluir, o Hub cria a próxima vez sozinho.
-- a_partir:   a tarefa só aparece na lista a partir deste dia (usado na repetição)
-- etiqueta:   assunto da tarefa (ex.: Escalas, RH, NS), para filtrar
-- =====================================================================
alter table public.md_tarefas add column if not exists subtarefas jsonb not null default '[]'::jsonb;
alter table public.md_tarefas add column if not exists repetir    text;
alter table public.md_tarefas add column if not exists a_partir   date;
alter table public.md_tarefas add column if not exists etiqueta   text;

do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'md_tarefas_repetir_ck') then
    alter table public.md_tarefas add constraint md_tarefas_repetir_ck
      check (repetir in ('diaria','uteis','semanal','mensal'));
  end if;
end $$;
