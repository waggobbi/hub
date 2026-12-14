-- =====================================================================
-- Colaboradores: turno de cada pessoa (7h12, 8h24 ou Horista)
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada. Precisa do script 12 (Colaboradores).
--
-- 7h12 e 8h24: o perfil calcula a saída pela entrada (e a entrada pela saída),
-- com 1h de almoço. Horista: tudo preenchido à mão.
-- =====================================================================

alter table public.colaboradores add column if not exists turno text;
alter table public.colaboradores drop constraint if exists colaboradores_turno_check;
alter table public.colaboradores add constraint colaboradores_turno_check
  check (turno is null or turno in ('7h12', '8h24', 'Horista'));

-- Todo mundo começa sem turno: o Wag preenche um por um no perfil (inclusive quem já tem horário).
-- Os horários já cadastrados (entrada, saída, almoço, pausas) continuam como estão.
select set_config('hub.sem_log', '1', true);
update public.colaboradores set turno = null where turno is not null;
select set_config('hub.sem_log', '', true);

-- Confere: quantas pessoas ficaram em cada turno.
select coalesce(turno, '(sem turno)') as turno, count(*) as pessoas
from public.colaboradores where situacao <> 'Desligado'
group by 1 order by 1;
