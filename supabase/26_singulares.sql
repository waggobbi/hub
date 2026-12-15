-- =====================================================================
-- Singulares (Unimed Nordeste Paulista): histórico mensal
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada.
-- Precisa do script 01 (acessos).
--
-- O que este script faz:
--   1. Cadastro dos números de cada singular (começa com Norte Paulista,
--      Mococa e Ibitinga). Uma singular pode ter mais de um número.
--   2. Um registro por mês enviado, com o período, os totais e as
--      pendências (números parecidos, status diferentes, duplicados).
--   3. As chamadas das singulares de cada mês, já separadas nas abas
--      07H30 - 17H30, 17H30 - 07H30 e FINAL DE SEMANA.
--   4. Função que grava o mês de uma vez só. Mandar o mesmo mês de novo
--      substitui o que estava gravado.
-- Quem pode usar: quem tem a ferramenta "singulares" (ou acesso total).
-- =====================================================================

begin;

-- ---------- 1. Números das singulares ----------
create table if not exists public.sing_numeros (
  numero      text primary key,                 -- só dígitos, com DDD (ex.: 1638303000)
  singular    text not null,                    -- nome que vai para a planilha
  telefone    text not null,                    -- como aparece na planilha, ex.: (16) 3830-3000
  criado_em   timestamptz not null default now()
);

insert into public.sing_numeros (numero, singular, telefone) values
  ('1638303000', 'Unimed Norte Paulista', '(16) 3830-3000'),
  ('1936666666', 'Unimed Mococa',         '(19) 3666-6666'),
  ('1633419100', 'Unimed Ibitinga',       '(16) 3341-9100')
on conflict (numero) do nothing;

-- ---------- 2. Meses enviados ----------
create table if not exists public.sing_relatorios (
  id             bigint generated always as identity primary key,
  mes            date not null unique,            -- 1º dia do mês do relatório
  de             date not null,                   -- primeira data encontrada
  ate            date not null,                   -- última data encontrada
  arquivo        text,
  lidos          int not null default 0,          -- linhas lidas do relatório
  selecionados   int not null default 0,          -- chamadas das singulares
  resumo         jsonb not null default '{}',     -- totais por singular (para o histórico)
  pendencias     jsonb not null default '{}',     -- números parecidos, status diferentes, duplicados
  gravado_por    uuid default auth.uid() references auth.users(id) on delete set null,
  gravado_em     timestamptz not null default now()
);

-- ---------- 3. Chamadas das singulares ----------
create table if not exists public.sing_chamadas (
  id                 bigint generated always as identity primary key,
  relatorio_id       bigint not null references public.sing_relatorios(id) on delete cascade,
  aba                text not null check (aba in ('comercial', 'noturno', 'fds')),
  singular           text not null,
  id_fila            text,
  nome_fila          text,
  unique_id          text,
  data               date not null,
  dia_semana         text,
  tipo               text,
  situacao           text,                        -- Atendida, Abandonada ou o texto original
  numero             text,
  hora_entrada       text,
  hora_atendimento   text,
  hora_termino       text,
  tempo_espera       text,
  tempo_atendimento  text
);
create index if not exists sing_chamadas_rel on public.sing_chamadas (relatorio_id, aba, data, hora_entrada);

-- ---------- 4. Gravar um mês (tudo de uma vez) ----------
create or replace function public.sing_gravar_mes(p_relatorio jsonb, p_chamadas jsonb)
returns bigint language plpgsql security invoker set search_path = public as $$
declare
  v_id bigint;
begin
  if not public.tem_acesso('singulares') then
    raise exception 'Sem acesso à ferramenta Singulares.';
  end if;

  insert into public.sing_relatorios (mes, de, ate, arquivo, lidos, selecionados, resumo, pendencias, gravado_por, gravado_em)
  values ((p_relatorio->>'mes')::date, (p_relatorio->>'de')::date, (p_relatorio->>'ate')::date, p_relatorio->>'arquivo',
          coalesce((p_relatorio->>'lidos')::int, 0), coalesce((p_relatorio->>'selecionados')::int, 0),
          coalesce(p_relatorio->'resumo', '{}'), coalesce(p_relatorio->'pendencias', '{}'), auth.uid(), now())
  on conflict (mes) do update set
    de = excluded.de, ate = excluded.ate, arquivo = excluded.arquivo, lidos = excluded.lidos,
    selecionados = excluded.selecionados, resumo = excluded.resumo, pendencias = excluded.pendencias,
    gravado_por = excluded.gravado_por, gravado_em = excluded.gravado_em
  returning id into v_id;

  delete from public.sing_chamadas where relatorio_id = v_id;

  insert into public.sing_chamadas (relatorio_id, aba, singular, id_fila, nome_fila, unique_id, data, dia_semana, tipo,
                                    situacao, numero, hora_entrada, hora_atendimento, hora_termino, tempo_espera, tempo_atendimento)
  select v_id, c->>'aba', c->>'singular', c->>'id_fila', c->>'nome_fila', c->>'unique_id', (c->>'data')::date, c->>'dia_semana',
         c->>'tipo', c->>'situacao', c->>'numero', c->>'hora_entrada', c->>'hora_atendimento', c->>'hora_termino',
         c->>'tempo_espera', c->>'tempo_atendimento'
  from jsonb_array_elements(p_chamadas) c;

  return v_id;
end;
$$;
revoke all on function public.sing_gravar_mes(jsonb, jsonb) from public, anon;
grant execute on function public.sing_gravar_mes(jsonb, jsonb) to authenticated;

-- ---------- 5. Regras de segurança ----------
alter table public.sing_numeros enable row level security;
alter table public.sing_relatorios enable row level security;
alter table public.sing_chamadas enable row level security;

drop policy if exists "singulares numeros" on public.sing_numeros;
create policy "singulares numeros" on public.sing_numeros for all to authenticated
  using (public.tem_acesso('singulares')) with check (public.tem_acesso('singulares'));

drop policy if exists "singulares relatorios" on public.sing_relatorios;
create policy "singulares relatorios" on public.sing_relatorios for all to authenticated
  using (public.tem_acesso('singulares')) with check (public.tem_acesso('singulares'));

drop policy if exists "singulares chamadas" on public.sing_chamadas;
create policy "singulares chamadas" on public.sing_chamadas for all to authenticated
  using (public.tem_acesso('singulares')) with check (public.tem_acesso('singulares'));

commit;
