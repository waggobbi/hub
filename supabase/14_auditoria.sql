-- =====================================================================
-- Auditoria de chamadas (chamadas curtas enviadas para a pesquisa)
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada.
-- Precisa dos scripts 01 (acessos), 07 (código do robô) e 12 (Colaboradores).
--
-- O que este script faz:
--   1. Guarda cada chamada curta importada da planilha do Intelix e o parecer
--      do auditor (nada some ao fechar o navegador; dá para ver o histórico).
--   2. Guarda, por dia e por atendente, quantas chamadas ele atendeu e quantas
--      encerrou na pesquisa (para calcular as porcentagens).
--   3. Liga o nome do Intelix à pessoa do cadastro de Colaboradores.
--   4. Deixa o perfil do colaborador mostrar as auditorias dele.
--   5. Cria a função que o robô do e-mail diário usa para ler o consolidado.
-- =====================================================================

begin;

-- ---------- 1. Chamadas e pareceres ----------
create table if not exists public.aud_chamadas (
  uniqueid       text primary key,                 -- Unique ID do Intelix
  data           date not null,
  hora           time,
  hora_termino   time,
  duracao        int  not null default 0,          -- segundos
  fila           text not null default '',
  telefone       text not null default '',
  atendente      text not null,                    -- nome como vem do Intelix
  colaborador_id bigint references public.colaboradores(id) on delete set null,
  transferencia  text not null default '',
  alertas        text[] not null default '{}',     -- ex.: 'Rechamada (2x)', 'Sequencial'
  arquivo        text,
  importado_em   timestamptz not null default now(),
  importado_por  text,
  -- Parecer do auditor
  parecer        text not null default 'Pendente'
                 check (parecer in ('Pendente', 'Derrubada confirmada', 'Queda técnica / mudo',
                                    'Atendimento válido', 'Sem gravação / inaudível')),
  motivos        text[] not null default '{}',
  gravidade      text check (gravidade in ('Leve', 'Média', 'Grave')),
  observacao     text not null default '',
  feedback       text check (feedback in ('Pendente', 'Dado')),   -- precisa de conversa com o supervisor?
  feedback_obs   text not null default '',
  feedback_em    timestamptz,
  feedback_por   text,
  auditor        text,
  auditado_em    timestamptz
);
create index if not exists aud_chamadas_data on public.aud_chamadas (data);
create index if not exists aud_chamadas_colab on public.aud_chamadas (colaborador_id, data);
alter table public.aud_chamadas enable row level security;

-- ---------- 2. Totais do dia por atendente ----------
create table if not exists public.aud_resumo (
  data           date not null,
  atendente      text not null,
  colaborador_id bigint references public.colaboradores(id) on delete set null,
  atendidas      int  not null default 0,
  encerradas     int  not null default 0,          -- enviadas para a pesquisa
  curtas         int  not null default 0,          -- enviadas para a pesquisa com menos de 60s
  primary key (data, atendente)
);
alter table public.aud_resumo enable row level security;

-- ---------- 3. Nome do Intelix -> pessoa do cadastro (ligações feitas à mão) ----------
create table if not exists public.aud_vinculos (
  atendente      text primary key,                 -- nome como vem do Intelix
  colaborador_id bigint references public.colaboradores(id) on delete cascade,  -- vazio = "não é do cadastro"
  atualizado_em  timestamptz not null default now()
);
alter table public.aud_vinculos enable row level security;

-- Quem tem a ferramenta Auditoria lê e grava tudo isso.
drop policy if exists "usar auditoria" on public.aud_chamadas;
create policy "usar auditoria" on public.aud_chamadas for all to authenticated
  using (public.tem_acesso('auditoria')) with check (public.tem_acesso('auditoria'));
drop policy if exists "usar auditoria" on public.aud_resumo;
create policy "usar auditoria" on public.aud_resumo for all to authenticated
  using (public.tem_acesso('auditoria')) with check (public.tem_acesso('auditoria'));
drop policy if exists "usar auditoria" on public.aud_vinculos;
create policy "usar auditoria" on public.aud_vinculos for all to authenticated
  using (public.tem_acesso('auditoria')) with check (public.tem_acesso('auditoria'));

-- O perfil do colaborador (Colaboradores e HC) mostra as auditorias da pessoa.
drop policy if exists "ver auditorias no perfil" on public.aud_chamadas;
create policy "ver auditorias no perfil" on public.aud_chamadas for select to authenticated
  using (public.tem_acesso('controle-hc') or public.tem_acesso('colaboradores'));
drop policy if exists "ver auditorias no perfil" on public.aud_resumo;
create policy "ver auditorias no perfil" on public.aud_resumo for select to authenticated
  using (public.tem_acesso('controle-hc') or public.tem_acesso('colaboradores'));

grant select, insert, update, delete on public.aud_chamadas, public.aud_resumo, public.aud_vinculos to authenticated;

-- ---------- 4. Lista de colaboradores para quem só tem a Auditoria ----------
-- O auditor (ex.: jovem aprendiz) não vê o cadastro inteiro: só nome, operação e supervisor.
create or replace function public.aud_colaboradores()
returns table (id bigint, nome text, cargo text, situacao text, operacao text, supervisor text)
language sql stable security definer set search_path = public as $$
  select c.id, c.nome, c.cargo, c.situacao, o.nome, s.nome
  from colaboradores c
  left join hc_operacoes o on o.id = c.operacao_id
  left join colaboradores s on s.id = c.supervisor_id
  where public.tem_acesso('auditoria')
  order by c.nome;
$$;
revoke all on function public.aud_colaboradores() from public;
grant execute on function public.aud_colaboradores() to authenticated;

-- Liga (ou desliga) um nome do Intelix a uma pessoa, inclusive nas chamadas já importadas.
create or replace function public.aud_ligar(p_atendente text, p_colaborador bigint)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.tem_acesso('auditoria') then raise exception 'Sem acesso'; end if;
  insert into aud_vinculos (atendente, colaborador_id, atualizado_em) values (p_atendente, p_colaborador, now())
  on conflict (atendente) do update set colaborador_id = excluded.colaborador_id, atualizado_em = now();
  update aud_chamadas set colaborador_id = p_colaborador where atendente = p_atendente;
  update aud_resumo   set colaborador_id = p_colaborador where atendente = p_atendente;
end $$;
revoke all on function public.aud_ligar(text, bigint) from public;
grant execute on function public.aud_ligar(text, bigint) to authenticated;

-- ---------- 5. Consolidado de um dia (usado pelo e-mail automático) ----------
-- Pode ser chamado por quem tem a Auditoria ou pelo robô (cabeçalho x-hub-robo, o mesmo do NS).
create or replace function public.aud_consolidado(p_data date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  cab text := coalesce(current_setting('request.headers', true), '{}')::json ->> 'x-hub-robo';
  ok  text;
begin
  select codigo into ok from public.ns_robo where id = 1;
  if not (public.tem_acesso('auditoria') or (cab is not null and ok is not null and cab = ok)) then
    raise exception 'Sem acesso' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'data', p_data,
    'totais', (select jsonb_build_object(
        'atendidas', coalesce(sum(atendidas), 0), 'encerradas', coalesce(sum(encerradas), 0), 'curtas', coalesce(sum(curtas), 0))
      from aud_resumo where data = p_data),
    'pareceres', (select coalesce(jsonb_object_agg(parecer, n), '{}'::jsonb)
      from (select parecer, count(*) n from aud_chamadas where data = p_data group by parecer) x),
    'por_colaborador', (select coalesce(jsonb_agg(x order by x.derrubadas desc, x.curtas desc), '[]'::jsonb) from (
        select coalesce(c.nome, r.atendente) as nome, o.nome as operacao, s.nome as supervisor,
               sum(r.atendidas) as atendidas, sum(r.encerradas) as encerradas, sum(r.curtas) as curtas,
               coalesce(sum(a.auditadas), 0) as auditadas, coalesce(sum(a.derrubadas), 0) as derrubadas
        from aud_resumo r
        left join (select atendente, count(*) filter (where parecer <> 'Pendente') as auditadas,
                          count(*) filter (where parecer = 'Derrubada confirmada') as derrubadas
                   from aud_chamadas where data = p_data group by atendente) a on a.atendente = r.atendente
        left join colaboradores c on c.id = r.colaborador_id
        left join hc_operacoes o on o.id = c.operacao_id
        left join colaboradores s on s.id = c.supervisor_id
        where r.data = p_data and r.curtas > 0
        group by coalesce(c.nome, r.atendente), o.nome, s.nome) x),
    'derrubadas', (select coalesce(jsonb_agg(jsonb_build_object(
          'nome', coalesce(c.nome, a.atendente), 'hora', to_char(a.hora, 'HH24:MI'), 'duracao', a.duracao,
          'fila', a.fila, 'uniqueid', a.uniqueid, 'gravidade', a.gravidade, 'motivos', a.motivos,
          'observacao', a.observacao, 'auditor', a.auditor) order by a.hora), '[]'::jsonb)
      from aud_chamadas a left join colaboradores c on c.id = a.colaborador_id
      where a.data = p_data and a.parecer = 'Derrubada confirmada')
  );
end $$;
revoke all on function public.aud_consolidado(date) from public;
grant execute on function public.aud_consolidado(date) to anon, authenticated;

commit;

-- Confere: deve mostrar 3 tabelas.
select count(*) as tabelas_da_auditoria from information_schema.tables
where table_schema = 'public' and table_name in ('aud_chamadas', 'aud_resumo', 'aud_vinculos');
