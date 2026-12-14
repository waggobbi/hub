-- =====================================================================
-- Escalas: folgas de cada pessoa, dia a dia, com o padrão de folga
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada.
-- Precisa que os scripts 01 (acessos) e 03 (Controle de HC) já tenham sido rodados:
-- as pessoas e as operações vêm do Controle de HC.
-- =====================================================================

-- ---------- 1. Dias marcados na escala ----------
-- Dia sem linha = ainda não preenchido (a tela trata como trabalho).
-- tipo: 'T'  = trabalho
--       'F'  = folga
--       'FR' = folga de feriado
--       'FE' = férias ou afastamento (não conta no cálculo do mês)
--       'BH' = banco de horas (só organização; não conta como folga)
create table if not exists public.esc_dias (
  pessoa_id      bigint not null references public.hc_pessoas(id) on delete cascade,
  dia            date   not null,
  tipo           text   not null check (tipo in ('T', 'F', 'FR', 'FE', 'BH')),
  atualizado_em  timestamptz not null default now(),
  atualizado_por text,
  primary key (pessoa_id, dia)
);
alter table public.esc_dias enable row level security;

drop policy if exists "usar escala" on public.esc_dias;
create policy "usar escala" on public.esc_dias
  for all to authenticated
  using (public.tem_acesso('escalas'))
  with check (public.tem_acesso('escalas'));

-- ---------- 2. Padrão de folga de cada pessoa ----------
-- folga_fixa: dia fixo de folga na semana (1 = segunda ... 5 = sexta), ou vazio.
-- fds: 'alterna' = alterna sábado e domingo
--      'folga'   = folga sábado e domingo (trabalha só de segunda a sexta)
--      'trabalha'= trabalha todo fim de semana
-- sabado_ref: um sábado em que a folga do fim de semana é no sábado (para saber a alternância).
create table if not exists public.esc_padroes (
  pessoa_id      bigint primary key references public.hc_pessoas(id) on delete cascade,
  folga_fixa     smallint check (folga_fixa between 1 and 5),
  fds            text not null default 'alterna' check (fds in ('alterna', 'folga', 'trabalha')),
  sabado_ref     date,
  atualizado_em  timestamptz not null default now(),
  atualizado_por text
);
alter table public.esc_padroes enable row level security;

drop policy if exists "usar padrões de escala" on public.esc_padroes;
create policy "usar padrões de escala" on public.esc_padroes
  for all to authenticated
  using (public.tem_acesso('escalas'))
  with check (public.tem_acesso('escalas'));

grant select, insert, update, delete on public.esc_dias to authenticated;
grant select, insert, update, delete on public.esc_padroes to authenticated;

-- A tela de Escalas lê as pessoas e operações do Controle de HC.
-- Quem tiver acesso só à Escala (ex.: supervisor no futuro) também pode LER essas listas.
drop policy if exists "ler operações pela escala" on public.hc_operacoes;
create policy "ler operações pela escala" on public.hc_operacoes
  for select to authenticated using (public.tem_acesso('escalas'));

drop policy if exists "ler pessoas pela escala" on public.hc_pessoas;
create policy "ler pessoas pela escala" on public.hc_pessoas
  for select to authenticated using (public.tem_acesso('escalas'));
