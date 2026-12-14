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

-- Quem já tem horário ganha o turno pela conta atual (saída − entrada − almoço):
-- exatamente 7h12 → 7h12; exatamente 8h24 → 8h24; menos de 6h → Horista. O resto fica em branco.
select set_config('hub.sem_log', '1', true);
with conta as (
  select id,
         ((extract(epoch from (saida - entrada))::int / 60 + 1440) % 1440)
         - coalesce(((extract(epoch from (almoco_fim - almoco_ini))::int / 60 + 1440) % 1440), 0) as liquida
  from public.colaboradores
  where turno is null and entrada is not null and saida is not null
)
update public.colaboradores c
set turno = case when conta.liquida = 432 then '7h12' when conta.liquida = 504 then '8h24' else 'Horista' end
from conta
where c.id = conta.id and (conta.liquida in (432, 504) or conta.liquida between 1 and 359);
select set_config('hub.sem_log', '', true);

-- Confere: quantas pessoas ficaram em cada turno.
select coalesce(turno, '(sem turno)') as turno, count(*) as pessoas
from public.colaboradores where situacao <> 'Desligado'
group by 1 order by 1;
