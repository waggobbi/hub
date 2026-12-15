-- =====================================================================
-- Logins e filas do Intelix
-- Para ler o detalhamento de chamadas, cada atendente é reconhecido pelo
-- login (código) do Intelix, e cada fila (número) pertence a uma operação.
-- Um login pertence a um colaborador só; cada colaborador tem no máximo 1 login.
-- (Quem trabalha em dois CNPJs tem dois cadastros, cada um com o seu login.)
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada.
-- =====================================================================

-- 1. Login do atendente
alter table public.colaboradores add column if not exists login_intelix text;
create unique index if not exists colaboradores_login_intelix_unico
  on public.colaboradores (login_intelix) where login_intelix is not null;

-- 2. Filas de cada operação (uma operação pode ter várias; cada fila é de uma operação só)
create table if not exists public.op_filas (
  fila           text primary key,             -- número da fila no Intelix (ex.: 6001)
  operacao_id    bigint not null references public.hc_operacoes(id) on delete cascade,
  apelido        text,                         -- opcional (ex.: SAC, Retenção)
  atualizado_em  timestamptz not null default now(),
  atualizado_por text default coalesce(auth.jwt() ->> 'email', 'sistema')
);
create index if not exists op_filas_operacao on public.op_filas (operacao_id);
alter table public.op_filas enable row level security;

-- Quem cuida do cadastro (Colaboradores e HC) mexe; Escalas e Ajuste de escala só leem.
drop policy if exists "cadastrar filas" on public.op_filas;
create policy "cadastrar filas" on public.op_filas for all to authenticated
  using (public.tem_acesso('controle-hc') or public.tem_acesso('colaboradores'))
  with check (public.tem_acesso('controle-hc') or public.tem_acesso('colaboradores'));
drop policy if exists "ler filas" on public.op_filas;
create policy "ler filas" on public.op_filas for select to authenticated
  using (public.tem_acesso('escalas') or public.tem_acesso('ajuste-escala'));

-- Conferência: deve mostrar a coluna nova e a tabela de filas (vazia no começo).
select (select count(*) from information_schema.columns where table_schema = 'public' and table_name = 'colaboradores' and column_name = 'login_intelix') as coluna_login,
       (select count(*) from public.op_filas) as filas;
