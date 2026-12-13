-- =====================================================================
-- Bônus ligado ao cadastro de Colaboradores: histórico de meta individual
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada.
-- Precisa dos scripts 04 (Apuração de Bônus) e 12 (Colaboradores).
--
-- Ao fechar um mês na Apuração de Bônus, o resultado de cada pessoa ligada ao
-- cadastro fica guardado aqui e aparece no perfil dela (Colaboradores e HC).
-- Reabrir o mês apaga o resultado daquele mês; fechar de novo grava outra vez.
-- =====================================================================

create table if not exists public.colab_metas (
  id             bigint generated always as identity primary key,
  colaborador_id bigint not null references public.colaboradores(id) on delete cascade,
  mes            text   not null check (mes ~ '^\d{4}-\d{2}$'),
  ponto_id       text   not null,          -- nome|equipe no ponto (a mesma pessoa pode ter 2 cadastros no ponto)
  papel          text   not null default 'atendente' check (papel in ('atendente', 'supervisor')),
  operacao       text,
  canal          text,                     -- VOZ ou DIGITAL
  pesquisa       numeric,                  -- % da pesquisa no 360 (voz)
  ns             numeric,                  -- NS atingido da operação (média, para supervisor)
  ns_meta        numeric,
  faltas         int,
  advertencias   int,
  erros          int,
  dias           int,
  elegivel       boolean,
  total          numeric not null default 0,
  detalhe        jsonb   not null default '[]'::jsonb,   -- as linhas da conta, como no card
  gravado_em     timestamptz not null default now(),
  unique (colaborador_id, mes, ponto_id)
);
create index if not exists colab_metas_mes on public.colab_metas (mes);
alter table public.colab_metas enable row level security;

drop policy if exists "ver metas dos colaboradores" on public.colab_metas;
create policy "ver metas dos colaboradores" on public.colab_metas
  for select to authenticated
  using (public.tem_acesso('apuracao-bonus') or public.tem_acesso('controle-hc') or public.tem_acesso('colaboradores'));
grant select on public.colab_metas to authenticated;

-- A Apuração de Bônus precisa ler a lista de colaboradores para ligar os nomes do ponto.
drop policy if exists "ler colaboradores pelo bônus" on public.colaboradores;
create policy "ler colaboradores pelo bônus" on public.colaboradores
  for select to authenticated using (public.tem_acesso('apuracao-bonus'));

-- Grava (ou apaga, com lista vazia) o resultado de um mês de uma vez só.
create or replace function public.bonus_gravar_historico(p_mes text, p_linhas jsonb)
returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if not public.tem_acesso('apuracao-bonus') then raise exception 'Sem acesso'; end if;
  delete from colab_metas where mes = p_mes;
  insert into colab_metas (colaborador_id, mes, ponto_id, papel, operacao, canal, pesquisa, ns, ns_meta,
                           faltas, advertencias, erros, dias, elegivel, total, detalhe)
  select (l ->> 'colaborador_id')::bigint, p_mes, l ->> 'ponto_id', coalesce(l ->> 'papel', 'atendente'),
         l ->> 'operacao', l ->> 'canal', (l ->> 'pesquisa')::numeric, (l ->> 'ns')::numeric, (l ->> 'ns_meta')::numeric,
         (l ->> 'faltas')::int, (l ->> 'advertencias')::int, (l ->> 'erros')::int, (l ->> 'dias')::int,
         (l ->> 'elegivel')::boolean, coalesce((l ->> 'total')::numeric, 0), coalesce(l -> 'detalhe', '[]'::jsonb)
  from jsonb_array_elements(coalesce(p_linhas, '[]'::jsonb)) l
  where exists (select 1 from colaboradores c where c.id = (l ->> 'colaborador_id')::bigint)
  on conflict (colaborador_id, mes, ponto_id) do nothing;
  get diagnostics n = row_count;
  return n;
end;
$$;
grant execute on function public.bonus_gravar_historico(text, jsonb) to authenticated;

-- Confere: deve mostrar 0 (a tabela começa vazia; os meses fechados entram ao abrir a Apuração de Bônus).
select count(*) as metas_gravadas from public.colab_metas;
