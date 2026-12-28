-- =====================================================================
-- Supervisor com mais de uma operação
-- Antes: o perfil aceitava uma operação só, e as Entregas do mês cobravam
-- só essa. Agora cada supervisor tem a lista das operações que supervisiona
-- (sup_ops), marcada no perfil em Colaboradores e HC.
-- A lista já começa preenchida com as operações do time de cada um.
-- Mexe também em: Entregas do mês (uma linha por operação, um só e-mail de
-- lembrete por pessoa) e Mural (recado por operação chega ao supervisor).
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada. Precisa dos scripts 20 (mural), 31 e 37.
-- =====================================================================

alter table public.colaboradores add column if not exists sup_ops bigint[] not null default '{}';

-- Começa com as operações de quem é do time (e a do próprio perfil). Só preenche quem está vazio.
select set_config('hub.sem_log', '1', false);
update public.colaboradores s
   set sup_ops = coalesce((select array_agg(o.id order by o.ordem, o.id) from public.hc_operacoes o
                           where o.id = s.operacao_id
                              or exists (select 1 from public.colaboradores t where t.supervisor_id = s.id
                                         and t.operacao_id = o.id and t.situacao <> 'Desligado')), '{}')
 where s.cargo in ('Supervisor', 'Coordenador') and s.situacao <> 'Desligado' and cardinality(s.sup_ops) = 0;
select set_config('hub.sem_log', '', false);

-- As operações de uma pessoa: supervisor = todas as marcadas; os outros = a própria.
create or replace function public.colab_operacoes(p_cargo text, p_operacao bigint, p_sup_ops bigint[])
returns bigint[] language sql immutable as $$
  select array_remove(case when p_cargo in ('Supervisor', 'Coordenador') then p_sup_ops || p_operacao
                           else array[p_operacao] end, null);
$$;

-- Linha do tempo: registra também as operações que supervisiona.
create or replace function public.colaboradores_apoio_log()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  quem text := coalesce(auth.jwt() ->> 'email', 'sistema');
  nomes text;
begin
  if coalesce(current_setting('hub.sem_log', true), '') = '1' then return new; end if;
  if (new.apoio, new.apoio_ops) is distinct from (old.apoio, old.apoio_ops) then
    insert into colab_historico (colaborador_id, descricao, por)
    values (new.id,
            case when new.apoio then 'Grupo de Apoio: ' || coalesce((select string_agg(o.nome, ', ' order by o.ordem, o.id)
                                                                      from hc_operacoes o where o.id = any(new.apoio_ops)), 'nenhuma operação')
                 else 'Saiu do Grupo de Apoio' end,
            quem);
  end if;
  if new.semana_ops is distinct from old.semana_ops then
    select string_agg(o.nome, ', ' order by o.ordem, o.id) into nomes from hc_operacoes o where o.id = any(new.semana_ops);
    insert into colab_historico (colaborador_id, descricao, por)
    values (new.id, case when cardinality(new.semana_ops) > 0 then 'Compartilhado de segunda a sexta: ' || coalesce(nomes, '')
                         else 'Deixou de ser compartilhado de segunda a sexta' end, quem);
  end if;
  if new.sup_ops is distinct from old.sup_ops then
    select string_agg(o.nome, ', ' order by o.ordem, o.id) into nomes from hc_operacoes o where o.id = any(new.sup_ops);
    insert into colab_historico (colaborador_id, descricao, por)
    values (new.id, 'Operações que supervisiona: ' || coalesce(nomes, 'nenhuma'), quem);
  end if;
  return new;
end;
$$;

-- Entregas do mês: uma linha por operação de cada participante.
create or replace function public.ent_participantes(p_mes date)
returns table (user_id uuid, nome text, email text, operacao_id bigint, operacao text,
               destaque_em timestamptz, destaque_versoes int, resumo_em timestamptz, resumo_versoes int)
language sql stable security definer set search_path = public as $$
  select u.id, coalesce(c.nome, split_part(u.email, '@', 1)), u.email::text, o.id, o.nome,
         d.primeiro, coalesce(d.n, 0)::int, r.primeiro, coalesce(r.n, 0)::int
  from public.acessos a
  join auth.users u on u.id = a.user_id
  left join lateral (select * from public.colaboradores c
                     where lower(trim(c.email)) = lower(u.email)
                     order by (c.situacao = 'Ativo') desc, c.id limit 1) c on true
  left join public.hc_operacoes o on o.id = any(public.colab_operacoes(c.cargo, c.operacao_id, c.sup_ops))
  left join lateral (select min(i.criado_em) primeiro, count(*) n from public.ent_indicacoes i
                     where i.mes = p_mes and i.tipo = 'destaque' and i.operacao_id = o.id) d on true
  left join lateral (select min(i.criado_em) primeiro, count(*) n from public.ent_indicacoes i
                     where i.mes = p_mes and i.tipo = 'resumo' and i.operacao_id = o.id) r on true
  where a.ferramenta = 'entregas-mes'
    and (u.banned_until is null or u.banned_until < now())
    and (auth.uid() is null or public.eh_admin())
  order by o.nome nulls last, 2;
$$;

-- Entregas do mês: as operações de quem está logado (uma linha por operação).
create or replace function public.ent_eu()
returns table (nome text, operacao_id bigint)
language sql stable security definer set search_path = public as $$
  select c.nome, o.id
  from (select x.* from public.colaboradores x join auth.users u on lower(trim(x.email)) = lower(u.email)
        where u.id = auth.uid() order by (x.situacao = 'Ativo') desc, x.id limit 1) c
  left join public.hc_operacoes o on o.id = any(public.colab_operacoes(c.cargo, c.operacao_id, c.sup_ops))
  order by o.nome;
$$;

-- Lembrete: um e-mail por pessoa, com o que falta em cada operação.
create or replace function public.ent_lembrar(p_mes date, p_automatico boolean default false)
returns int language plpgsql security definer set search_path = public, extensions as $$
declare
  cfg ent_config; chave text; s record; assunto text; html text; pid bigint; n int := 0;
  prazo date := ent_prazo(p_mes); hoje date := (now() at time zone 'America/Sao_Paulo')::date;
  meus text[]; cobradas text[] := '{}';
begin
  if auth.uid() is not null and not public.eh_admin() then raise exception 'Só o administrador cobra' using errcode = '42501'; end if;
  select * into cfg from ent_config where id = 1;
  meus := ent_lista_emails(cfg.meu_email);
  select decrypted_secret into chave from vault.decrypted_secrets where name = 'resend_api_key';
  if chave is null or chave = '' then raise exception 'Falta guardar a chave do Resend (script 15).'; end if;

  -- Um e-mail por pessoa, com tudo o que falta em cada operação dela
  for s in
    select p.nome, p.email,
           string_agg('<li><b>' || replace(replace(p.operacao, '<', ''), '>', '') || '</b>: '
             || concat_ws(' e ', case when p.destaque_versoes = 0 then 'atendente destaque (nome e texto)' end,
                                 case when p.resumo_versoes = 0 then 'resumo mensal e pendências com o cliente' end) || '</li>', '' order by p.operacao) as itens,
           string_agg(p.operacao || ' (' || concat_ws(' e ', case when p.destaque_versoes = 0 then 'destaque' end,
                                 case when p.resumo_versoes = 0 then 'resumo' end) || ')', ', ' order by p.operacao) as curto
    from ent_participantes(p_mes) p
    where p.operacao_id is not null and p.email like '%@%' and (p.destaque_versoes = 0 or p.resumo_versoes = 0)
    group by p.user_id, p.nome, p.email order by p.nome
  loop
    assunto := case when hoje > prazo then 'Atrasado: ' else 'Lembrete: ' end || 'entregas de ' || ent_mes_nome(p_mes) || ' no Hub';
    html := '<div style="font-family:Segoe UI,Arial,sans-serif;font-size:14px;color:#1b1c1e;max-width:600px;line-height:1.6">'
      || '<p>Oi, ' || replace(replace(initcap(lower(split_part(s.nome, ' ', 1))), '<', ''), '>', '') || '!</p>'
      || '<p>Ainda falta mandar no Hub, referente a <b>' || ent_mes_nome(p_mes) || '</b>:</p>'
      || '<ul style="margin:0 0 14px;padding-left:20px">' || s.itens || '</ul>'
      || '<p>' || case when hoje > prazo then 'O prazo era ' else 'Prazo: ' end || '<b>' || (array['domingo','segunda-feira','terça-feira','quarta-feira','quinta-feira','sexta-feira','sábado'])[extract(dow from prazo)::int + 1] || ', ' || to_char(prazo, 'DD/MM') || '</b>.</p>'
      || '<p style="margin:22px 0"><a href="https://hub.wagnergobbi.com.br/ferramentas/entregas-mes.html" '
      || 'style="background:#1b1c1e;color:#fff;text-decoration:none;padding:10px 18px;border-radius:8px;display:inline-block">Abrir no Hub</a></p>'
      || '<p style="color:#8a8f98;font-size:12px">Lembrete automático do Hub. Quando você mandar, os lembretes param.</p></div>';

    select net.http_post(url := 'https://api.resend.com/emails',
      headers := jsonb_build_object('Authorization', 'Bearer ' || chave, 'Content-Type', 'application/json'),
      body := jsonb_build_object('from', cfg.remetente, 'to', jsonb_build_array(s.email), 'subject', assunto, 'html', html)
              || case when coalesce(array_length(meus, 1), 0) > 0 then jsonb_build_object('reply_to', to_jsonb(meus)) else '{}'::jsonb end,
      timeout_milliseconds := 10000) into pid;
    insert into ent_envios (mes, tipo, para, assunto, pedido_id, automatico) values (p_mes, 'lembrete', s.email, assunto, pid, p_automatico);
    cobradas := array_append(cobradas, initcap(lower(split_part(s.nome, ' ', 1))) || ': ' || s.curto);
    n := n + 1;
  end loop;

  -- Cópia para você: um e-mail só, com quem foi cobrado
  if n > 0 and cfg.copia_para_mim and coalesce(array_length(meus, 1), 0) > 0 then
    assunto := 'Cópia: ' || n || ' lembrete(s) das entregas de ' || ent_mes_nome(p_mes);
    select net.http_post(url := 'https://api.resend.com/emails',
      headers := jsonb_build_object('Authorization', 'Bearer ' || chave, 'Content-Type', 'application/json'),
      body := jsonb_build_object('from', cfg.remetente, 'to', to_jsonb(meus), 'subject', assunto,
        'html', '<div style="font-family:Segoe UI,Arial,sans-serif;font-size:14px;color:#1b1c1e;line-height:1.6"><p>O Hub cobrou hoje quem ainda não entregou '
          || ent_mes_nome(p_mes) || ' (prazo ' || to_char(prazo, 'DD/MM') || '):</p><ul>'
          || (select string_agg('<li>' || replace(replace(c, '<', ''), '>', '') || '</li>', '') from unnest(cobradas) c) || '</ul></div>'),
      timeout_milliseconds := 10000) into pid;
    insert into ent_envios (mes, tipo, para, assunto, pedido_id, automatico) values (p_mes, 'copia', array_to_string(meus, ', '), assunto, pid, p_automatico);
  end if;
  return n;
end $$;

-- Mural: recado para uma operação chega também a quem a supervisiona.
create or replace function public.recado_alcanca(p_tipo text, p_valores text[], p_user uuid, p_email text)
returns boolean language sql stable security definer set search_path = public as $$
  select case p_tipo
    when 'todos'   then true
    when 'pessoas' then p_user::text = any(p_valores)
    when 'cargo'   then exists (select 1 from public.colaboradores c
                                where lower(trim(c.email)) = lower(p_email) and c.situacao <> 'Desligado'
                                  and c.cargo = any(p_valores))
    when 'operacao' then exists (select 1 from public.colaboradores c
                                where lower(trim(c.email)) = lower(p_email) and c.situacao <> 'Desligado'
                                  and public.colab_operacoes(c.cargo, c.operacao_id, c.sup_ops)::text[] && p_valores)
    else false end;
$$;

-- Confere: as operações de cada supervisor.
select c.nome, string_agg(o.nome, ', ' order by o.ordem, o.id) as operacoes
from public.colaboradores c left join public.hc_operacoes o on o.id = any(c.sup_ops)
where c.cargo in ('Supervisor', 'Coordenador') and c.situacao <> 'Desligado' group by c.nome order by c.nome;
