-- =====================================================================
-- Auditoria de chamadas: e-mail automático do consolidado (pelo Resend)
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada.
-- Precisa do script 14 (Auditoria).
--
-- Como funciona (sem IA, só o próprio banco):
--   * Todo dia, no horário escolhido na tela da Auditoria (padrão 18h),
--     o banco olha quais dias ANTERIORES tiveram pareceres dados hoje
--     (normalmente ontem) e manda o consolidado de cada um.
--   * Cada supervisora recebe só a equipe dela (e-mail do cadastro de
--     Colaboradores). Você recebe o consolidado de todas as equipes.
--   * Se o auditor mexer de novo num dia já enviado, ele é reenviado.
--   * O envio é feito pelo Resend (resend.com). A chave do Resend fica
--     guardada no cofre do Supabase (Vault), nunca no site.
--
-- ANTES DE RODAR: troque COLE_A_CHAVE_AQUI (lá embaixo, parte 6) pela
-- chave do Resend (começa com re_). Se já guardou a chave antes, pode
-- deixar como está.
-- =====================================================================

create extension if not exists pg_net with schema extensions;
create extension if not exists pg_cron;

-- ---------- 1. Configuração (editada na tela da Auditoria, botão ✉) ----------
create table if not exists public.aud_email_config (
  id          int primary key default 1 check (id = 1),
  ativo       boolean not null default false,
  hora        int not null default 18 check (hora between 0 and 23),   -- horário de Brasília
  remetente   text not null default 'Hub · Auditoria <auditoria@wagnergobbi.com.br>',
  para_mim    text not null default '',      -- quem recebe o consolidado de todas as equipes (separe por vírgula)
  atualizado_em timestamptz not null default now()
);
insert into public.aud_email_config (id, para_mim)
select 1, coalesce((select string_agg(distinct u.email, ', ') from auth.users u
                    join public.acessos a on a.user_id = u.id and a.ferramenta = '*'), '')
on conflict (id) do nothing;
alter table public.aud_email_config enable row level security;

-- Só o administrador (acesso '*') vê e muda a configuração e os envios.
create or replace function public.aud_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.acessos where user_id = auth.uid() and ferramenta = '*');
$$;
grant execute on function public.aud_admin() to authenticated;

drop policy if exists "admin configura e-mail" on public.aud_email_config;
create policy "admin configura e-mail" on public.aud_email_config for all to authenticated
  using (public.aud_admin()) with check (public.aud_admin());
grant select, update on public.aud_email_config to authenticated;

-- ---------- 2. Registro de envios ----------
create table if not exists public.aud_envios (
  id          bigint generated always as identity primary key,
  data        date not null,                 -- dia das chamadas
  escopo      text not null,                 -- 'geral' ou o id da supervisora
  para        text not null,
  assunto     text not null,
  pedido_id   bigint,                        -- número do pedido no pg_net (para ver se o Resend aceitou)
  automatico  boolean not null default true,
  enviado_em  timestamptz not null default now()
);
create index if not exists aud_envios_data on public.aud_envios (data, escopo);
alter table public.aud_envios enable row level security;
drop policy if exists "admin vê envios" on public.aud_envios;
create policy "admin vê envios" on public.aud_envios for select to authenticated using (public.aud_admin());
grant select on public.aud_envios to authenticated;

-- ---------- 3. Monta o e-mail (HTML) de um dia, de todas ou de uma equipe ----------
create or replace function public.aud_html(t text) returns text language sql immutable as $$
  select replace(replace(replace(coalesce(t, ''), '&', '&amp;'), '<', '&lt;'), '>', '&gt;');
$$;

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
  select count(*) filter (where parecer <> 'Pendente'), count(*) filter (where parecer = 'Derrubada confirmada'),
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
                      count(*) filter (where parecer = 'Derrubada confirmada') derr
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
    where a.data = p_data and a.parecer = 'Derrubada confirmada' and a.atendente = any(eq)
    order by coalesce(c.nome, a.atendente), a.hora
  loop
    derr := derr || '<tr>' || ini || 'text-align:left"><b>' || aud_html(initcap(lower(r.nome))) || '</b><br><span style="color:#64748b;font-size:12px">'
      || to_char(r.hora, 'HH24:MI') || ' · ' || r.duracao || 's · ' || aud_html(r.fila) || ' · ID ' || aud_html(r.uniqueid) || '</span></td>'
      || ini || 'text-align:left">' || aud_html(array_to_string(r.motivos, ', '))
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

-- ---------- 4. Envia o consolidado de um dia ----------
-- p_automatico = true: chamado pelo relógio do banco. false: botão "Enviar agora" da tela.
create or replace function public.aud_enviar_dia(p_data date, p_automatico boolean default false)
returns int language plpgsql security definer set search_path = public, extensions as $$
declare
  cfg aud_email_config; chave text; s record; para text[]; assunto text; pid bigint; n int := 0;
begin
  if auth.uid() is not null and not public.aud_admin() then raise exception 'Só o administrador envia' using errcode = '42501'; end if;
  select * into cfg from aud_email_config where id = 1;
  select decrypted_secret into chave from vault.decrypted_secrets where name = 'resend_api_key';
  if chave is null or chave = '' then raise exception 'Falta guardar a chave do Resend (rode o script 15 com a chave).'; end if;
  if not exists (select 1 from aud_resumo where data = p_data) then raise exception 'Nada importado em %', to_char(p_data, 'DD/MM/YYYY'); end if;

  -- 1) Consolidado geral para você
  para := array(select trim(e) from unnest(string_to_array(cfg.para_mim, ',')) e where trim(e) like '%@%');
  if array_length(para, 1) > 0 then
    assunto := 'Auditoria de chamadas · ' || to_char(p_data, 'DD/MM') || ' · todas as equipes';
    select net.http_post(
      url := 'https://api.resend.com/emails',
      headers := jsonb_build_object('Authorization', 'Bearer ' || chave, 'Content-Type', 'application/json'),
      body := jsonb_build_object('from', cfg.remetente, 'to', to_jsonb(para), 'subject', assunto, 'html', aud_email_corpo(p_data, null)),
      timeout_milliseconds := 10000) into pid;
    insert into aud_envios (data, escopo, para, assunto, pedido_id, automatico) values (p_data, 'geral', array_to_string(para, ', '), assunto, pid, p_automatico);
    n := n + 1;
  end if;

  -- 2) Cada supervisora com e-mail no cadastro recebe a equipe dela
  for s in
    select distinct sup.id, sup.nome, trim(sup.email) email
    from aud_resumo r join colaboradores c on c.id = r.colaborador_id join colaboradores sup on sup.id = c.supervisor_id
    where r.data = p_data and r.curtas > 0 and coalesce(trim(sup.email), '') like '%@%'
  loop
    assunto := 'Auditoria de chamadas · ' || to_char(p_data, 'DD/MM') || ' · equipe ' || initcap(lower(split_part(s.nome, ' ', 1)));
    select net.http_post(
      url := 'https://api.resend.com/emails',
      headers := jsonb_build_object('Authorization', 'Bearer ' || chave, 'Content-Type', 'application/json'),
      body := jsonb_build_object('from', cfg.remetente, 'to', jsonb_build_array(s.email), 'subject', assunto, 'html', aud_email_corpo(p_data, s.id)),
      timeout_milliseconds := 10000) into pid;
    insert into aud_envios (data, escopo, para, assunto, pedido_id, automatico) values (p_data, s.id::text, s.email, assunto, pid, p_automatico);
    n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function public.aud_enviar_dia(date, boolean) from public, anon;
grant execute on function public.aud_enviar_dia(date, boolean) to authenticated;

-- ---------- 5. O relógio: toda hora confere se é o horário escolhido ----------
create or replace function public.aud_envio_automatico()
returns void language plpgsql security definer set search_path = public as $$
declare cfg aud_email_config; d date; agora timestamptz := now(); hoje date := (now() at time zone 'America/Sao_Paulo')::date;
begin
  select * into cfg from aud_email_config where id = 1;
  if not cfg.ativo or extract(hour from now() at time zone 'America/Sao_Paulo') <> cfg.hora then return; end if;
  -- Dias anteriores com parecer dado hoje que ainda não foram enviados depois desse parecer
  for d in
    select a.data from aud_chamadas a
    where a.data < hoje and a.auditado_em is not null and (a.auditado_em at time zone 'America/Sao_Paulo')::date = hoje
    group by a.data
    having max(a.auditado_em) > coalesce((select max(enviado_em) from aud_envios e where e.data = a.data), '-infinity')
    order by a.data
  loop
    begin
      perform public.aud_enviar_dia(d, true);
    exception when others then
      insert into aud_envios (data, escopo, para, assunto, automatico) values (d, 'erro', '', left(sqlerrm, 300), true);
    end;
  end loop;
end $$;
revoke all on function public.aud_envio_automatico() from public, anon, authenticated;

select cron.unschedule(jobid) from cron.job where jobname = 'auditoria-email';
select cron.schedule('auditoria-email', '0 * * * *', 'select public.aud_envio_automatico()');

-- Situação dos últimos envios (o Resend aceitou?), para a tela.
create or replace function public.aud_envios_recentes()
returns table (data date, escopo text, para text, assunto text, automatico boolean, enviado_em timestamptz, situacao text)
language sql stable security definer set search_path = public, extensions as $$
  select e.data, e.escopo, e.para, e.assunto, e.automatico, e.enviado_em,
         case when e.escopo = 'erro' then 'Erro: ' || e.assunto
              when r.id is null then 'Enviando…'
              when r.status_code between 200 and 299 then 'Enviado'
              else 'Erro ' || coalesce(r.status_code::text, '') || ': ' || left(coalesce(r.content, r.error_msg, ''), 200) end
  from aud_envios e left join net._http_response r on r.id = e.pedido_id
  where public.aud_admin()
  order by e.enviado_em desc limit 30;
$$;
grant execute on function public.aud_envios_recentes() to authenticated;

-- ---------- 6. Guarda a chave do Resend no cofre ----------
do $$
declare chave text := 'COLE_A_CHAVE_AQUI';
begin
  if chave like 're\_%' then
    if exists (select 1 from vault.secrets where name = 'resend_api_key') then
      perform vault.update_secret((select id from vault.secrets where name = 'resend_api_key'), chave);
    else
      perform vault.create_secret(chave, 'resend_api_key', 'Chave do Resend para o e-mail da Auditoria');
    end if;
  end if;
end $$;

-- Confere: "sim" quando a chave está guardada.
select case when exists (select 1 from vault.secrets where name = 'resend_api_key') then 'sim' else 'NÃO (troque COLE_A_CHAVE_AQUI e rode de novo)' end as chave_do_resend_guardada;
