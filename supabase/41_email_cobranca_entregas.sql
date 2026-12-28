-- =====================================================================
-- Entregas do mês: modelo novo do e-mail de cobrança
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada. Não envia nenhum e-mail.
--
--   * Um e-mail por supervisora, com um quadro por operação mostrando o
--     que já foi recebido e o que falta enviar.
--   * Três textos: antes do prazo, no dia do prazo e em atraso.
--   * Para mudar o texto, mexa só em ent_lembrete_email.
-- Precisa: scripts 37 e 40.
-- =====================================================================

-- ---------- 1. O texto do e-mail (só monta, não envia) ----------
-- p_ops: [{"operacao": "NOME", "destaque": true/false, "resumo": true/false}]  (true = já recebido)
create or replace function public.ent_lembrete_email(p_mes date, p_hoje date, p_nome text, p_ops jsonb)
returns table (assunto text, html text) language plpgsql stable set search_path = public as $$
declare
  prazo date := ent_prazo(p_mes);
  dia text := (array['domingo','segunda-feira','terça-feira','quarta-feira','quinta-feira','sexta-feira','sábado'])[extract(dow from prazo)::int + 1];
  dm text := to_char(prazo, 'DD/MM');
  mes_ano text := ent_mes_nome(p_mes);
  mes text := split_part(mes_ano, '/', 1);
  veja text := case when jsonb_array_length(p_ops) > 1 then 'Veja o que falta em cada operação:' else 'Veja o que falta:' end;
  abre text; fecha text; quadros text;
  ok constant text := '<b style="color:#2e7d4f">já recebido</b>';
  falta constant text := '<b style="color:#b3372f">falta enviar</b>';
begin
  if p_hoje < prazo then
    assunto := 'Entregas de ' || mes || ': enviar até ' || split_part(dia, '-', 1) || ', ' || dm;
    abre := 'Está chegando o prazo das entregas de <b>' || mes_ano || '</b>. ' || veja;
    fecha := 'Por favor, envie até <b>' || dia || ', ' || dm || '</b>. Com isso eu fecho o resumo do mês.';
  elsif p_hoje = prazo then
    assunto := 'É hoje: entregas de ' || mes;
    abre := '<b>Hoje, ' || dm || ', é o último dia</b> para enviar as entregas de <b>' || mes_ano || '</b>. ' || veja;
    fecha := 'Por favor, envie <b>ainda hoje</b>. Com isso eu fecho o resumo do mês.';
  else
    assunto := 'Entregas de ' || mes || ' em atraso (prazo era ' || dm || ')';
    abre := 'As entregas de <b>' || mes_ano || '</b> estão em atraso. O prazo era <b>' || dia || ', ' || dm || '</b>. ' || veja;
    fecha := 'Preciso delas para fechar o resumo do mês. Por favor, envie <b>hoje</b>.';
  end if;

  select string_agg('<div style="border:1px solid #e3e5e8;border-radius:8px;padding:12px 16px;margin:0 0 10px"><b>'
      || replace(replace(replace(o->>'operacao', '&', '&amp;'), '<', '&lt;'), '>', '&gt;') || '</b>'
      || '<div style="margin-top:4px">Atendente destaque: ' || case when (o->>'destaque')::boolean then ok else falta end || '</div>'
      || '<div style="margin-top:4px">Resumo do mês e pendências com o cliente: ' || case when (o->>'resumo')::boolean then ok else falta end || '</div></div>',
      '' order by n)
    into quadros from jsonb_array_elements(p_ops) with ordinality as t(o, n);

  html := '<div style="font-family:Segoe UI,Arial,sans-serif;font-size:14px;color:#1b1c1e;max-width:600px;line-height:1.6">'
    || '<p>Oi, ' || replace(replace(initcap(lower(split_part(p_nome, ' ', 1))), '<', ''), '>', '') || '!</p>'
    || '<p>' || abre || '</p>' || quadros || '<p>' || fecha || '</p>'
    || '<p style="margin:22px 0"><a href="https://hub.wagnergobbi.com.br/ferramentas/entregas-mes.html" '
    || 'style="background:#1b1c1e;color:#fff;text-decoration:none;padding:10px 18px;border-radius:8px;display:inline-block">Preencher no Hub</a></p>'
    || '<p>Se tiver alguma dificuldade para enviar, responda este e-mail.</p><p>Obrigado,<br>Wag</p>'
    || '<p style="color:#8a8f98;font-size:12px">Mensagem automática do Hub. Ela para de chegar assim que tudo for enviado.</p></div>';
  return next;
end $$;
revoke all on function public.ent_lembrete_email(date, date, text, jsonb) from public, anon, authenticated;

-- ---------- 2. Lembrete para quem ainda não entregou (usa o texto acima) ----------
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

  -- Um e-mail por pessoa, com um quadro por operação dela (o que já chegou e o que falta)
  for s in
    select p.nome, p.email,
           jsonb_agg(jsonb_build_object('operacao', p.operacao, 'destaque', p.destaque_versoes > 0, 'resumo', p.resumo_versoes > 0) order by p.operacao) as ops,
           string_agg(p.operacao || ' (' || concat_ws(' e ', case when p.destaque_versoes = 0 then 'destaque' end,
                                 case when p.resumo_versoes = 0 then 'resumo' end) || ')', ', ' order by p.operacao)
             filter (where p.destaque_versoes = 0 or p.resumo_versoes = 0) as curto
    from ent_participantes(p_mes) p
    where p.operacao_id is not null and p.email like '%@%'
    group by p.user_id, p.nome, p.email
    having bool_or(p.destaque_versoes = 0 or p.resumo_versoes = 0)
    order by p.nome
  loop
    select e.assunto, e.html into assunto, html from ent_lembrete_email(p_mes, hoje, s.nome, s.ops) e;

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
revoke all on function public.ent_lembrar(date, boolean) from public, anon;
grant execute on function public.ent_lembrar(date, boolean) to authenticated;
