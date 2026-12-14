-- =====================================================================
-- Auditoria de chamadas: pareceres e motivos editáveis na própria tela
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada.
-- Precisa dos scripts 14 e 15 (Auditoria e e-mail).
--
-- O que este script faz:
--   1. Os pareceres deixam de ser fixos: ficam na tabela aud_pareceres e
--      podem ser criados, renomeados e escondidos na tela. Cada parecer diz
--      se "conta como derrubada" (entra nos números e no e-mail).
--   2. Cada chamada pode ter MAIS DE UM parecer (coluna pareceres).
--   3. Os motivos ("O que aconteceu?") também ficam na tabela aud_motivos.
--   4. Atualiza o e-mail diário e o consolidado para o jeito novo.
--   Esconder ou renomear não muda as auditorias antigas.
-- =====================================================================

begin;

-- ---------- 1. Pareceres ----------
create table if not exists public.aud_pareceres (
  id          bigint generated always as identity primary key,
  nome        text not null check (length(trim(nome)) between 1 and 40),
  derrubada   boolean not null default false,     -- conta como derrubada nos números e no e-mail
  ordem       int  not null default 999,
  ativo       boolean not null default true,
  criado_por  text,
  criado_em   timestamptz not null default now()
);
create unique index if not exists aud_pareceres_unico on public.aud_pareceres (lower(trim(nome)));
alter table public.aud_pareceres enable row level security;
drop policy if exists "usar pareceres da auditoria" on public.aud_pareceres;
create policy "usar pareceres da auditoria" on public.aud_pareceres for all to authenticated
  using (public.tem_acesso('auditoria')) with check (public.tem_acesso('auditoria'));
grant select, insert, update on public.aud_pareceres to authenticated;

insert into public.aud_pareceres (nome, derrubada, ordem)
select n, d, o from (values
  ('Derrubada confirmada', true, 1), ('Queda técnica / mudo', false, 2),
  ('Atendimento válido', false, 3), ('Sem gravação / inaudível', false, 4)
) v(n, d, o)
where not exists (select 1 from public.aud_pareceres);

-- ---------- 2. Mais de um parecer por chamada ----------
alter table public.aud_chamadas drop constraint if exists aud_chamadas_parecer_check;
alter table public.aud_chamadas add column if not exists pareceres text[] not null default '{}';
alter table public.aud_chamadas add column if not exists derrubada boolean not null default false;

-- "parecer" continua existindo: 'Pendente' quando não tem nenhum, senão o primeiro escolhido.
create or replace function public.aud_chamadas_pareceres()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  -- Compatível com quem ainda grava só "parecer" (página antiga aberta)
  if tg_op = 'UPDATE' and new.parecer is distinct from old.parecer and new.pareceres is not distinct from old.pareceres then
    new.pareceres := case when new.parecer = 'Pendente' then '{}'::text[] else array[new.parecer] end;
  end if;
  new.parecer := coalesce(new.pareceres[1], 'Pendente');
  new.derrubada := exists (select 1 from aud_pareceres p where p.derrubada and p.nome = any(new.pareceres));
  return new;
end $$;
drop trigger if exists aud_chamadas_pareceres on public.aud_chamadas;
create trigger aud_chamadas_pareceres before insert or update on public.aud_chamadas
  for each row execute function public.aud_chamadas_pareceres();

-- Chamadas já auditadas passam para o formato novo
update public.aud_chamadas set pareceres = array[parecer]
where parecer <> 'Pendente' and cardinality(pareceres) = 0;

-- ---------- 3. Motivos ----------
create table if not exists public.aud_motivos (
  id          bigint generated always as identity primary key,
  parecer     text not null,                      -- nome do parecer (aud_pareceres)
  texto       text not null check (length(trim(texto)) between 1 and 60),
  ordem       int  not null default 999,
  ativo       boolean not null default true,
  criado_por  text,
  criado_em   timestamptz not null default now()
);
create unique index if not exists aud_motivos_unico on public.aud_motivos (parecer, lower(trim(texto)));
alter table public.aud_motivos enable row level security;

drop policy if exists "usar motivos da auditoria" on public.aud_motivos;
create policy "usar motivos da auditoria" on public.aud_motivos for all to authenticated
  using (public.tem_acesso('auditoria')) with check (public.tem_acesso('auditoria'));
grant select, insert, update on public.aud_motivos to authenticated;

-- Os motivos que já existiam
insert into public.aud_motivos (parecer, texto, ordem)
select p, t, o from (values
  ('Derrubada confirmada', 'Encerrou sem falar', 1),
  ('Derrubada confirmada', 'Desligou na fala do cliente', 2),
  ('Derrubada confirmada', 'Mandou para a pesquisa sem resolver', 3),
  ('Derrubada confirmada', 'Não fez a saudação', 4),
  ('Derrubada confirmada', 'Atendimento ríspido', 5),
  ('Derrubada confirmada', 'Não deu protocolo', 6),
  ('Queda técnica / mudo', 'Linha muda', 1),
  ('Queda técnica / mudo', 'Áudio cortando / chiado', 2),
  ('Queda técnica / mudo', 'Cliente não respondeu', 3),
  ('Queda técnica / mudo', 'Ligação caiu sozinha', 4),
  ('Atendimento válido', 'Resolvido rápido', 1),
  ('Atendimento válido', 'Cliente desligou', 2),
  ('Atendimento válido', 'Ligação errada / engano', 3),
  ('Atendimento válido', 'Cliente vai retornar depois', 4),
  ('Atendimento válido', 'Transferência correta', 5),
  ('Sem gravação / inaudível', 'Gravação não encontrada', 1),
  ('Sem gravação / inaudível', 'Áudio inaudível', 2)
) v(p, t, o)
where not exists (select 1 from public.aud_motivos);

alter table public.aud_motivos drop constraint if exists aud_motivos_parecer_check;

-- Renomear um parecer leva os motivos junto; mudar "derrubada" recalcula as chamadas
create or replace function public.aud_pareceres_renomear()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.nome is distinct from old.nome then
    update aud_motivos set parecer = new.nome where parecer = old.nome;
  end if;
  -- Mudou o "conta como derrubada": recalcula as chamadas que usam esse parecer
  if new.derrubada is distinct from old.derrubada then
    update aud_chamadas set pareceres = pareceres where new.nome = any(pareceres);
  end if;
  return null;
end $$;
drop trigger if exists aud_pareceres_renomear on public.aud_pareceres;
create trigger aud_pareceres_renomear after update of nome, derrubada on public.aud_pareceres
  for each row execute function public.aud_pareceres_renomear();

-- ---------- 4. E-mail diário e consolidado usam "derrubada" ----------
create or replace function public.aud_email_corpo(p_data date, p_supervisor bigint)
returns text language plpgsql stable security definer set search_path = public as $$
declare
  ini text := '<td style="padding:6px 8px;border-bottom:1px solid #e2e8f0;';
  th  text := '<th style="padding:6px 8px;background:#f1f5f9;color:#475569;font-size:11px;text-transform:uppercase;text-align:';
  h text; linhas text; derr text; r record; eq text[];
  tot_en int; tot_curtas int; tot_aud int; tot_derr int; pend int;
begin
  -- Pessoas do escopo: todas (p_supervisor nulo) ou a equipe da supervisora
  eq := array(select distinct rr.atendente from aud_resumo rr left join colaboradores c on c.id = rr.colaborador_id
              where rr.data = p_data and (p_supervisor is null or c.supervisor_id = p_supervisor));

  select coalesce(sum(encerradas), 0), coalesce(sum(curtas), 0) into tot_en, tot_curtas
  from aud_resumo where data = p_data and atendente = any(eq);
  select count(*) filter (where parecer <> 'Pendente'), count(*) filter (where derrubada),
         count(*) filter (where parecer = 'Pendente')
    into tot_aud, tot_derr, pend
  from aud_chamadas where data = p_data and atendente = any(eq);

  h := '<div style="font-family:Segoe UI,Arial,sans-serif;color:#0f172a;max-width:760px">'
    || '<h2 style="margin:0 0 4px;font-size:20px">Auditoria de chamadas · ' || to_char(p_data, 'DD/MM/YYYY') || '</h2>'
    || '<p style="margin:0 0 16px;color:#64748b;font-size:13px">'
    || case when p_supervisor is null then 'Todas as equipes'
            else 'Equipe de ' || aud_html(initcap(lower((select nome from colaboradores where id = p_supervisor)))) end
    || ' · chamadas enviadas para a pesquisa com menos de 60 segundos</p>'
    || '<table style="border-collapse:collapse;margin-bottom:18px"><tr>'
    || '<td style="padding:10px 16px;background:#f1f5f9;border-radius:8px;text-align:center"><div style="font-size:22px;font-weight:700">' || tot_en || '</div><div style="font-size:11px;color:#64748b">NA PESQUISA</div></td><td width="8"></td>'
    || '<td style="padding:10px 16px;background:#fef3c7;border-radius:8px;text-align:center"><div style="font-size:22px;font-weight:700">' || tot_curtas || '</div><div style="font-size:11px;color:#92400e">MENOS DE 60S</div></td><td width="8"></td>'
    || '<td style="padding:10px 16px;background:#e0f2fe;border-radius:8px;text-align:center"><div style="font-size:22px;font-weight:700">' || tot_aud || '</div><div style="font-size:11px;color:#0369a1">AUDITADAS</div></td><td width="8"></td>'
    || '<td style="padding:10px 16px;background:#fce7f3;border-radius:8px;text-align:center"><div style="font-size:22px;font-weight:700;color:#be185d">' || tot_derr || '</div><div style="font-size:11px;color:#be185d">DERRUBADAS</div></td>'
    || '</tr></table>'
    || case when pend > 0 then '<p style="color:#b45309;font-size:13px;margin:0 0 14px">Atenção: ' || pend || ' chamada(s) deste dia ainda não foram escutadas.</p>' else '' end;

  -- Tabela por colaborador
  linhas := '';
  for r in
    select coalesce(c.nome, x.atendente) nome, coalesce(split_part(sup.nome, ' ', 1), '—') sup, sum(x.encerradas) en, sum(x.curtas) curtas,
           coalesce(sum(a.aud), 0) aud, coalesce(sum(a.derr), 0) derr
    from aud_resumo x
    left join colaboradores c on c.id = x.colaborador_id
    left join colaboradores sup on sup.id = c.supervisor_id
    left join (select atendente, count(*) filter (where parecer <> 'Pendente') aud,
                      count(*) filter (where derrubada) derr
               from aud_chamadas where data = p_data group by atendente) a on a.atendente = x.atendente
    where x.data = p_data and x.curtas > 0 and x.atendente = any(eq)
    group by coalesce(c.nome, x.atendente), sup.nome
    order by 6 desc, 4 desc, 1
  loop
    linhas := linhas || '<tr>' || ini || 'text-align:left">' || aud_html(initcap(lower(r.nome))) || '</td>'
      || case when p_supervisor is null then ini || 'text-align:left;color:#64748b">' || aud_html(initcap(lower(r.sup))) || '</td>' else '' end
      || ini || 'text-align:center">' || r.en || '</td>' || ini || 'text-align:center">' || r.curtas || '</td>'
      || ini || 'text-align:center">' || r.aud || '</td>'
      || ini || 'text-align:center;' || case when r.derr > 0 then 'color:#be185d;font-weight:700' else 'color:#94a3b8' end || '">' || r.derr || '</td>'
      || ini || 'text-align:center;' || case when r.derr > 0 then 'color:#be185d;font-weight:700' else 'color:#94a3b8' end || '">'
      || case when r.en > 0 then replace(to_char(round(100.0 * r.derr / r.en, 1), 'FM990.0'), '.', ',') || '%' else '—' end || '</td></tr>';
  end loop;
  if linhas <> '' then
    h := h || '<table style="border-collapse:collapse;width:100%;font-size:13px;margin-bottom:20px"><tr>'
      || th || 'left">Colaborador</th>' || case when p_supervisor is null then th || 'left">Supervisora</th>' else '' end || th || 'center">Na pesquisa</th>' || th || 'center">Menos de 60s</th>'
      || th || 'center">Auditadas</th>' || th || 'center">Derrubadas</th>' || th || 'center">% derrubada</th></tr>'
      || linhas || '</table>';
  else
    h := h || '<p style="color:#64748b">Nenhuma chamada abaixo de 60s neste dia.</p>';
  end if;

  -- Derrubadas confirmadas, uma a uma
  derr := '';
  for r in
    select coalesce(c.nome, a.atendente) nome, a.* from aud_chamadas a left join colaboradores c on c.id = a.colaborador_id
    where a.data = p_data and a.derrubada and a.atendente = any(eq)
    order by coalesce(c.nome, a.atendente), a.hora
  loop
    derr := derr || '<tr>' || ini || 'text-align:left"><b>' || aud_html(initcap(lower(r.nome))) || '</b><br><span style="color:#64748b;font-size:12px">'
      || to_char(r.hora, 'HH24:MI') || ' · ' || r.duracao || 's · ' || aud_html(r.fila) || ' · ID ' || aud_html(r.uniqueid) || '</span></td>'
      || ini || 'text-align:left">' || '<b>' || aud_html(array_to_string(r.pareceres, ' + ')) || '</b>' || case when cardinality(r.motivos) > 0 then '<br>' || aud_html(array_to_string(r.motivos, ', ')) else '' end
      || case when r.observacao <> '' then '<br><i style="color:#475569">“' || aud_html(r.observacao) || '”</i>' else '' end || '</td>'
      || ini || 'text-align:center">' || coalesce(r.gravidade, '—')
      || case when r.feedback = 'Pendente' then '<br><span style="color:#b45309;font-size:11px;font-weight:700">PRECISA DE FEEDBACK</span>' else '' end || '</td></tr>';
  end loop;
  if derr <> '' then
    h := h || '<h3 style="font-size:15px;margin:0 0 8px">Derrubadas confirmadas</h3>'
      || '<table style="border-collapse:collapse;width:100%;font-size:13px;margin-bottom:20px"><tr>'
      || th || 'left">Colaborador</th>' || th || 'left">O que aconteceu</th>' || th || 'center">Gravidade</th></tr>' || derr || '</table>';
  end if;

  h := h || '<p style="font-size:12px;color:#94a3b8;margin-top:24px">Enviado automaticamente pelo Hub · '
    || '<a href="https://hub.wagnergobbi.com.br/ferramentas/auditoria.html" style="color:#0284c7">abrir a Auditoria</a></p></div>';
  return h;
end $$;
revoke all on function public.aud_email_corpo(date, bigint) from public, anon, authenticated;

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
    'pareceres', (select coalesce(jsonb_object_agg(p, n), '{}'::jsonb)
      from (select p, count(*) n from aud_chamadas, unnest(case when cardinality(pareceres) = 0 then array['Pendente'] else pareceres end) p
            where data = p_data group by p) x),
    'por_colaborador', (select coalesce(jsonb_agg(x order by x.derrubadas desc, x.curtas desc), '[]'::jsonb) from (
        select coalesce(c.nome, r.atendente) as nome, o.nome as operacao, s.nome as supervisor,
               sum(r.atendidas) as atendidas, sum(r.encerradas) as encerradas, sum(r.curtas) as curtas,
               coalesce(sum(a.auditadas), 0) as auditadas, coalesce(sum(a.derrubadas), 0) as derrubadas
        from aud_resumo r
        left join (select atendente, count(*) filter (where parecer <> 'Pendente') as auditadas,
                          count(*) filter (where derrubada) as derrubadas
                   from aud_chamadas where data = p_data group by atendente) a on a.atendente = r.atendente
        left join colaboradores c on c.id = r.colaborador_id
        left join hc_operacoes o on o.id = c.operacao_id
        left join colaboradores s on s.id = c.supervisor_id
        where r.data = p_data and r.curtas > 0
        group by coalesce(c.nome, r.atendente), o.nome, s.nome) x),
    'derrubadas', (select coalesce(jsonb_agg(jsonb_build_object(
          'nome', coalesce(c.nome, a.atendente), 'hora', to_char(a.hora, 'HH24:MI'), 'duracao', a.duracao,
          'fila', a.fila, 'uniqueid', a.uniqueid, 'gravidade', a.gravidade, 'pareceres', a.pareceres, 'motivos', a.motivos,
          'observacao', a.observacao, 'auditor', a.auditor) order by a.hora), '[]'::jsonb)
      from aud_chamadas a left join colaboradores c on c.id = a.colaborador_id
      where a.data = p_data and a.derrubada)
  );
end $$;
revoke all on function public.aud_consolidado(date) from public;
grant execute on function public.aud_consolidado(date) to anon, authenticated;

commit;

-- Confere: pareceres e motivos cadastrados.
select (select count(*) from public.aud_pareceres) as pareceres, (select count(*) from public.aud_motivos) as motivos;
