-- =====================================================================
-- Escalas: horários de fim de semana numa lista única (todas as operações)
-- e horários FIXOS (os "horários mínimos" para rodar 24h), que aparecem
-- sozinhos em todas as operações, em todos os dias do quadro.
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada. Precisa do script 22.
-- =====================================================================
begin;

alter table public.esc_horarios_fds add column if not exists fixo boolean not null default false;
alter table public.esc_horarios_fds alter column operacao_id drop not null;
alter table public.esc_horarios_fds drop constraint if exists esc_horarios_fds_operacao_id_entrada_saida_key;

-- Horários repetidos em operações diferentes viram um só (o quadro passa a apontar para ele).
with canon as (
  select id, min(id) over (partition by entrada, saida) as fica from public.esc_horarios_fds
)
update public.esc_fds_linhas l set horario_id = c.fica
from canon c where l.horario_id = c.id and c.id <> c.fica;

delete from public.esc_horarios_fds h
using public.esc_horarios_fds o
where h.entrada = o.entrada and h.saida = o.saida and h.id > o.id;

update public.esc_horarios_fds set operacao_id = null where operacao_id is not null;

alter table public.esc_horarios_fds drop constraint if exists esc_horarios_fds_unico;
alter table public.esc_horarios_fds add constraint esc_horarios_fds_unico unique (entrada, saida);

commit;

-- Confere: lista de horários
select to_char(entrada, 'HH24:MI') || ' às ' || to_char(saida, 'HH24:MI') as horario,
       case when fixo then 'fixo' else '' end as fixo
from public.esc_horarios_fds order by entrada;
