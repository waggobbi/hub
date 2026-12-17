-- =====================================================================
-- Ajuste de escala: volume de chamadas por operação e meia hora
-- O relatório de chamadas do Intelix (aba "Chamadas") é lido na tela; aqui fica
-- guardado só o resumo: a média de chamadas de cada meia hora, separada em
-- dia útil, sábado e domingo, e a duração média (TMA). Cada importação de uma
-- operação substitui a anterior dela.
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada.
-- =====================================================================

-- 1. Uma linha por operação: de quando é o relatório e a meta usada na conta
create table if not exists public.aj_importacoes (
  operacao_id   bigint primary key references public.hc_operacoes(id) on delete cascade,
  periodo_ini   date,
  periodo_fim   date,
  dias_util     int not null default 0,
  dias_sabado   int not null default 0,
  dias_domingo  int not null default 0,
  chamadas      int not null default 0,          -- total de chamadas da operação no relatório
  arquivo       text,
  meta_ns       numeric not null default 80,     -- % de chamadas atendidas dentro do tempo
  meta_seg      int not null default 20,         -- tempo do NS (20 s)
  em            timestamptz not null default now(),
  por           text default coalesce(auth.jwt() ->> 'email', 'sistema')
);

-- 2. Média por meia hora (slot 0 = 00:00 às 00:30 ... 47 = 23:30 às 24:00)
create table if not exists public.aj_volumes (
  operacao_id  bigint not null references public.hc_operacoes(id) on delete cascade,
  tipo_dia     text not null check (tipo_dia in ('util', 'sabado', 'domingo')),
  slot         smallint not null check (slot between 0 and 47),
  chamadas     numeric not null default 0,       -- média de chamadas que entram por dia nessa meia hora
  tma_seg      numeric,                          -- duração média das atendidas, em segundos
  primary key (operacao_id, tipo_dia, slot)
);

alter table public.aj_importacoes enable row level security;
alter table public.aj_volumes enable row level security;

drop policy if exists "usar importacoes" on public.aj_importacoes;
create policy "usar importacoes" on public.aj_importacoes for all to authenticated
  using (public.tem_acesso('ajuste-escala')) with check (public.tem_acesso('ajuste-escala'));
drop policy if exists "usar volumes" on public.aj_volumes;
create policy "usar volumes" on public.aj_volumes for all to authenticated
  using (public.tem_acesso('ajuste-escala')) with check (public.tem_acesso('ajuste-escala'));

-- 3. A tela também lê as filas cadastradas (Logins e filas)
drop policy if exists "ler filas" on public.op_filas;
create policy "ler filas" on public.op_filas for select to authenticated
  using (public.tem_acesso('escalas') or public.tem_acesso('ajuste-escala'));

-- Conferência: as duas tabelas novas (vazias no começo).
select (select count(*) from public.aj_importacoes) as importacoes, (select count(*) from public.aj_volumes) as volumes;
