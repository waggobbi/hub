-- =====================================================================
-- Entregas do mês das supervisoras
--   * Atendente destaque do mês (nome + texto)
--   * Resumo mensal da operação + pendências com o cliente
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada.
--
-- Como funciona (sem IA, só o próprio banco):
--   * Quem participa = quem tem a caixinha "Entregas do mês" marcada em
--     Usuários e acessos. O nome vem do cadastro de Colaboradores (pelo e-mail).
--   * Cada supervisora preenche as duas entregas na tela. Pode mudar até
--     você enviar o e-mail daquele assunto.
--   * Você monta UMA mensagem com tudo (o Hub já deixa um rascunho pronto),
--     ajusta o texto e envia pelo Resend (mesma chave da Auditoria).
--   * Lembrete automático: a partir do dia escolhido, o banco manda e-mail
--     só para quem ainda não entregou.
-- Precisa: script 12 (colaboradores), 15 (chave do Resend no cofre) e 17.
-- =====================================================================

create extension if not exists pg_net with schema extensions;
create extension if not exists pg_cron;

-- ---------- 1. Configuração (botão "Lembrete e e-mails" na tela) ----------
create table if not exists public.ent_config (
  id             int primary key default 1 check (id = 1),
  lembrete_ativo boolean not null default false,
  hora           int not null default 9 check (hora between 0 and 23),        -- horário de Brasília
  dia_inicio     int not null default 25 check (dia_inicio between 1 and 28), -- começa a lembrar neste dia
  a_cada         int not null default 2 check (a_cada between 1 and 7),       -- repete a cada N dias (e sempre no último dia)
  remetente      text not null default 'Wagner Gobbi <hub@wagnergobbi.com.br>',
  responder_para text not null default '',   -- quando alguém responder o e-mail, vai para cá
  para_destaque  text not null default '',   -- últimos destinatários usados (viram padrão do mês seguinte)
  cc_destaque    text not null default '',
  para_resumo    text not null default '',
  cc_resumo      text not null default '',
  atualizado_em  timestamptz not null default now()
);
insert into public.ent_config (id, responder_para)
select 1, coalesce((select string_agg(distinct u.email, ', ') from auth.users u
                    join public.acessos a on a.user_id = u.id and a.ferramenta = '*'), '')
on conflict (id) do nothing;
alter table public.ent_config enable row level security;
drop policy if exists "admin configura entregas" on public.ent_config;
create policy "admin configura entregas" on public.ent_config for all to authenticated
  using (public.eh_admin()) with check (public.eh_admin());
grant select, update on public.ent_config to authenticated;

-- ---------- 2. A mensagem que você monta e envia (uma por mês e assunto) ----------
create table if not exists public.ent_mensagens (
  mes           date not null check (extract(day from mes) = 1),
  tipo          text not null check (tipo in ('destaque', 'resumo')),
  assunto       text not null default '',
  corpo         text not null default '',
  para          text not null default '',
  cc            text not null default '',
  enviado_em    timestamptz,                -- preenchido = já foi; as supervisoras não mudam mais
  enviado_para  text,
  pedido_id     bigint,
  atualizado_em timestamptz not null default now(),
  primary key (mes, tipo)
);
alter table public.ent_mensagens enable row level security;
drop policy if exists "admin monta mensagens" on public.ent_mensagens;
create policy "admin monta mensagens" on public.ent_mensagens for all to authenticated
  using (public.eh_admin()) with check (public.eh_admin());
grant select, insert, update, delete on public.ent_mensagens to authenticated;

create or replace function public.ent_enviado(p_mes date, p_tipo text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.ent_mensagens where mes = p_mes and tipo = p_tipo and enviado_em is not null);
$$;
grant execute on function public.ent_enviado(date, text) to authenticated;

-- ---------- 3. O que cada supervisora mandou ----------
create table if not exists public.ent_indicacoes (
  id                      bigint generated always as identity primary key,
  mes                     date not null check (extract(day from mes) = 1),
  tipo                    text not null check (tipo in ('destaque', 'resumo')),
  user_id                 uuid not null default auth.uid() references auth.users(id) on delete cascade,
  destaque_colaborador_id bigint references public.colaboradores(id) on delete set null,
  destaque_nome           text not null default '',
  texto                   text not null default '',   -- destaque: por que | resumo: como foi o mês
  pendencias              text not null default '',   -- só no resumo: pendências com o cliente
  criado_em               timestamptz not null default now(),
  atualizado_em           timestamptz not null default now(),
  unique (mes, tipo, user_id)
);
alter table public.ent_indicacoes enable row level security;

create or replace function public.ent_indicacoes_carimbo()
returns trigger language plpgsql as $$
begin
  new.atualizado_em := now();
  if tg_op = 'INSERT' and auth.uid() is not null then new.user_id := auth.uid(); end if;
  return new;
end $$;
drop trigger if exists ent_indicacoes_carimbo on public.ent_indicacoes;
create trigger ent_indicacoes_carimbo before insert or update on public.ent_indicacoes
  for each row execute function public.ent_indicacoes_carimbo();

drop policy if exists "ver entregas" on public.ent_indicacoes;
create policy "ver entregas" on public.ent_indicacoes for select to authenticated
  using (user_id = auth.uid() or public.eh_admin());
drop policy if exists "mandar entrega" on public.ent_indicacoes;
create policy "mandar entrega" on public.ent_indicacoes for insert to authenticated
  with check (user_id = auth.uid() and public.tem_acesso('entregas-mes') and not public.ent_enviado(mes, tipo));
drop policy if exists "mudar entrega" on public.ent_indicacoes;
create policy "mudar entrega" on public.ent_indicacoes for update to authenticated
  using (user_id = auth.uid() and not public.ent_enviado(mes, tipo))
  with check (user_id = auth.uid() and not public.ent_enviado(mes, tipo));
drop policy if exists "apagar entrega" on public.ent_indicacoes;
create policy "apagar entrega" on public.ent_indicacoes for delete to authenticated
  using (user_id = auth.uid() and not public.ent_enviado(mes, tipo));
grant select, insert, update, delete on public.ent_indicacoes to authenticated;

-- ---------- 4. Registro de e-mails (lembretes e envios) ----------
create table if not exists public.ent_envios (
  id          bigint generated always as identity primary key,
  mes         date not null,
  tipo        text not null,                -- 'lembrete', 'destaque', 'resumo' ou 'erro'
  para        text not null default '',
  assunto     text not null default '',
  pedido_id   bigint,
  automatico  boolean not null default false,
  enviado_em  timestamptz not null default now()
);
create index if not exists ent_envios_mes on public.ent_envios (mes, tipo);
alter table public.ent_envios enable row level security;
drop policy if exists "admin vê envios das entregas" on public.ent_envios;
create policy "admin vê envios das entregas" on public.ent_envios for select to authenticated using (public.eh_admin());
grant select on public.ent_envios to authenticated;

-- ---------- 5. Quem participa e o que já mandou ----------
drop function if exists public.ent_participantes(date);
create or replace function public.ent_participantes(p_mes date)
returns table (user_id uuid, nome text, email text, operacao text, destaque_em timestamptz, resumo_em timestamptz)
language sql stable security definer set search_path = public as $$
  select u.id, coalesce(c.nome, split_part(u.email, '@', 1)), u.email::text, o.nome,
         d.atualizado_em, r.atualizado_em
  from public.acessos a
  join auth.users u on u.id = a.user_id
  left join lateral (select * from public.colaboradores c
                     where lower(trim(c.email)) = lower(u.email)
                     order by (c.situacao = 'Ativo') desc, c.id limit 1) c on true
  left join public.hc_operacoes o on o.id = c.operacao_id
  left join public.ent_indicacoes d on d.user_id = u.id and d.mes = p_mes and d.tipo = 'destaque'
  left join public.ent_indicacoes r on r.user_id = u.id and r.mes = p_mes and r.tipo = 'resumo'
  where a.ferramenta = 'entregas-mes'
    and (u.banned_until is null or u.banned_until < now())
    and (auth.uid() is null or public.eh_admin())
  order by 2;
$$;
revoke all on function public.ent_participantes(date) from public, anon;
grant execute on function public.ent_participantes(date) to authenticated;

-- Para a supervisora: o próprio nome e a lista de atendentes para escolher o destaque.
-- Quem é do time dela vem primeiro (do_time = true).
drop function if exists public.ent_meu_time();
create or replace function public.ent_meu_time()
returns table (id bigint, nome text, operacao text, do_time boolean, eu boolean)
language sql stable security definer set search_path = public as $$
  with me as (
    select c.id from public.colaboradores c join auth.users u on lower(trim(c.email)) = lower(u.email)
    where u.id = auth.uid() order by (c.situacao = 'Ativo') desc, c.id limit 1
  )
  select c.id, c.nome, o.nome, c.supervisor_id is not null and c.supervisor_id = (select id from me), c.id = (select id from me)
  from public.colaboradores c
  left join public.hc_operacoes o on o.id = c.operacao_id
  where public.tem_acesso('entregas-mes')
    and (c.situacao <> 'Desligado' and (c.cargo not in ('Supervisor', 'Coordenador') or c.id = (select id from me)))
  order by 4 desc, 2;
$$;
revoke all on function public.ent_meu_time() from public, anon;
grant execute on function public.ent_meu_time() to authenticated;

-- ---------- 6. Texto -> HTML do e-mail ----------
-- Linha em branco = novo parágrafo. **assim** = negrito.
create or replace function public.ent_texto_html(t text) returns text language sql immutable as $$
  select '<p style="margin:0 0 14px;line-height:1.6">'
      || replace(
           regexp_replace(
             regexp_replace(
               replace(replace(replace(replace(coalesce(t, ''), E'\r', ''), '&', '&amp;'), '<', '&lt;'), '>', '&gt;'),
               '\*\*(.+?)\*\*', '<b>\1</b>', 'g'),
             E'\\n[ \\t]*\\n+', '</p><p style="margin:0 0 14px;line-height:1.6">', 'g'),
           E'\n', '<br>')
      || '</p>';
$$;

create or replace function public.ent_mes_nome(d date) returns text language sql immutable as $$
  select (array['janeiro','fevereiro','março','abril','maio','junho','julho','agosto','setembro','outubro','novembro','dezembro'])[extract(month from d)::int]
      || '/' || extract(year from d)::int;
$$;

create or replace function public.ent_lista_emails(t text) returns text[] language sql immutable as $$
  select coalesce(array(select trim(e) from unnest(regexp_split_to_array(coalesce(t, ''), '[,;]')) e where trim(e) like '%@%'), '{}');
$$;

-- ---------- 7. Enviar a mensagem montada (botão "Enviar e-mail") ----------
create or replace function public.ent_enviar(p_mes date, p_tipo text)
returns bigint language plpgsql security definer set search_path = public, extensions as $$
declare
  cfg ent_config; m ent_mensagens; chave text; v_para text[]; v_cc text[]; resp text[]; corpo jsonb; pid bigint;
begin
  if not public.eh_admin() then raise exception 'Só o administrador envia' using errcode = '42501'; end if;
  select * into cfg from ent_config where id = 1;
  select * into m from ent_mensagens where mes = p_mes and tipo = p_tipo;
  if m.mes is null or trim(m.corpo) = '' then raise exception 'A mensagem está vazia.'; end if;
  v_para := ent_lista_emails(m.para); v_cc := ent_lista_emails(m.cc); resp := ent_lista_emails(cfg.responder_para);
  if coalesce(array_length(v_para, 1), 0) = 0 then raise exception 'Coloque pelo menos um e-mail em "Para".'; end if;
  select decrypted_secret into chave from vault.decrypted_secrets where name = 'resend_api_key';
  if chave is null or chave = '' then raise exception 'Falta guardar a chave do Resend (script 15).'; end if;

  corpo := jsonb_build_object('from', cfg.remetente, 'to', to_jsonb(v_para), 'subject', m.assunto,
    'html', '<div style="font-family:Segoe UI,Arial,sans-serif;font-size:14px;color:#1b1c1e;max-width:720px">'
            || ent_texto_html(m.corpo) || '</div>',
    'text', m.corpo);
  if coalesce(array_length(v_cc, 1), 0) > 0 then corpo := corpo || jsonb_build_object('cc', to_jsonb(v_cc)); end if;
  if coalesce(array_length(resp, 1), 0) > 0 then corpo := corpo || jsonb_build_object('reply_to', to_jsonb(resp)); end if;

  select net.http_post(url := 'https://api.resend.com/emails',
    headers := jsonb_build_object('Authorization', 'Bearer ' || chave, 'Content-Type', 'application/json'),
    body := corpo, timeout_milliseconds := 10000) into pid;

  update ent_mensagens set enviado_em = now(), pedido_id = pid,
         enviado_para = array_to_string(v_para || v_cc, ', ')
   where mes = p_mes and tipo = p_tipo;
  insert into ent_envios (mes, tipo, para, assunto, pedido_id, automatico)
  values (p_mes, p_tipo, array_to_string(v_para || v_cc, ', '), m.assunto, pid, false);
  -- Os destinatários viram o padrão dos próximos meses
  if p_tipo = 'destaque' then update ent_config set para_destaque = m.para, cc_destaque = m.cc where id = 1;
  else update ent_config set para_resumo = m.para, cc_resumo = m.cc where id = 1; end if;
  return pid;
end $$;
revoke all on function public.ent_enviar(date, text) from public, anon;
grant execute on function public.ent_enviar(date, text) to authenticated;

-- Reabrir (desfaz a trava: as supervisoras podem mudar de novo; o histórico de envios fica)
create or replace function public.ent_reabrir(p_mes date, p_tipo text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.eh_admin() then raise exception 'Só o administrador reabre' using errcode = '42501'; end if;
  update ent_mensagens set enviado_em = null where mes = p_mes and tipo = p_tipo;
end $$;
revoke all on function public.ent_reabrir(date, text) from public, anon;
grant execute on function public.ent_reabrir(date, text) to authenticated;

-- ---------- 8. Lembrete para quem ainda não entregou ----------
create or replace function public.ent_lembrar(p_mes date, p_automatico boolean default false)
returns int language plpgsql security definer set search_path = public, extensions as $$
declare
  cfg ent_config; chave text; s record; falta text[]; assunto text; html text; pid bigint; n int := 0;
  prazo date := (date_trunc('month', p_mes) + interval '1 month - 1 day')::date;
  resp text[];
begin
  if auth.uid() is not null and not public.eh_admin() then raise exception 'Só o administrador cobra' using errcode = '42501'; end if;
  select * into cfg from ent_config where id = 1;
  resp := ent_lista_emails(cfg.responder_para);
  select decrypted_secret into chave from vault.decrypted_secrets where name = 'resend_api_key';
  if chave is null or chave = '' then raise exception 'Falta guardar a chave do Resend (script 15).'; end if;

  for s in select * from ent_participantes(p_mes) loop
    falta := '{}';
    if s.destaque_em is null and not ent_enviado(p_mes, 'destaque') then falta := array_append(falta, 'o <b>atendente destaque</b> do mês (nome e texto)'); end if;
    if s.resumo_em is null and not ent_enviado(p_mes, 'resumo') then falta := array_append(falta, 'o <b>resumo mensal da operação</b> e as pendências com o cliente'); end if;
    continue when cardinality(falta) = 0 or coalesce(s.email, '') not like '%@%';

    assunto := 'Lembrete: entregas de ' || ent_mes_nome(p_mes) || ' no Hub';
    html := '<div style="font-family:Segoe UI,Arial,sans-serif;font-size:14px;color:#1b1c1e;max-width:600px;line-height:1.6">'
      || '<p>Oi, ' || replace(replace(initcap(lower(split_part(s.nome, ' ', 1))), '<', ''), '>', '') || '!</p>'
      || '<p>Ainda falta mandar no Hub, referente a <b>' || ent_mes_nome(p_mes) || '</b>:</p><ul style="margin:0 0 14px;padding-left:20px">'
      || (select string_agg('<li>' || f || '</li>', '') from unnest(falta) f) || '</ul>'
      || '<p>Prazo: até <b>' || to_char(prazo, 'DD/MM') || '</b>.</p>'
      || '<p style="margin:22px 0"><a href="https://hub.wagnergobbi.com.br/ferramentas/entregas-mes.html" '
      || 'style="background:#1b1c1e;color:#fff;text-decoration:none;padding:10px 18px;border-radius:8px;display:inline-block">Abrir no Hub</a></p>'
      || '<p style="color:#8a8f98;font-size:12px">Lembrete automático do Hub. Quando você mandar, os lembretes param.</p></div>';

    select net.http_post(url := 'https://api.resend.com/emails',
      headers := jsonb_build_object('Authorization', 'Bearer ' || chave, 'Content-Type', 'application/json'),
      body := jsonb_build_object('from', cfg.remetente, 'to', jsonb_build_array(s.email), 'subject', assunto, 'html', html)
              || case when coalesce(array_length(resp, 1), 0) > 0 then jsonb_build_object('reply_to', to_jsonb(resp)) else '{}'::jsonb end,
      timeout_milliseconds := 10000) into pid;
    insert into ent_envios (mes, tipo, para, assunto, pedido_id, automatico) values (p_mes, 'lembrete', s.email, assunto, pid, p_automatico);
    n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function public.ent_lembrar(date, boolean) from public, anon;
grant execute on function public.ent_lembrar(date, boolean) to authenticated;

-- O relógio: toda hora confere se hoje é dia de lembrete e se é o horário escolhido.
create or replace function public.ent_lembrete_automatico()
returns void language plpgsql security definer set search_path = public as $$
declare
  cfg ent_config;
  agora timestamp := now() at time zone 'America/Sao_Paulo';
  hoje date := agora::date;
  ultimo int := extract(day from (date_trunc('month', hoje) + interval '1 month - 1 day'))::int;
  dia int := extract(day from hoje)::int;
  mes date := date_trunc('month', hoje)::date;
begin
  select * into cfg from ent_config where id = 1;
  if cfg.id is null or not cfg.lembrete_ativo or extract(hour from agora) <> cfg.hora then return; end if;
  if dia < cfg.dia_inicio or not ((dia - cfg.dia_inicio) % cfg.a_cada = 0 or dia = ultimo) then return; end if;
  if exists (select 1 from ent_envios where tipo = 'lembrete' and automatico
             and (enviado_em at time zone 'America/Sao_Paulo')::date = hoje) then return; end if;
  begin
    perform public.ent_lembrar(mes, true);
  exception when others then
    insert into ent_envios (mes, tipo, assunto, automatico) values (mes, 'erro', left(sqlerrm, 300), true);
  end;
end $$;
revoke all on function public.ent_lembrete_automatico() from public, anon, authenticated;

select cron.unschedule(jobid) from cron.job where jobname = 'entregas-lembrete';
select cron.schedule('entregas-lembrete', '5 * * * *', 'select public.ent_lembrete_automatico()');

-- ---------- 9. Últimos e-mails (o Resend aceitou?), para a tela ----------
drop function if exists public.ent_envios_recentes();
create or replace function public.ent_envios_recentes()
returns table (mes date, tipo text, para text, assunto text, automatico boolean, enviado_em timestamptz, situacao text)
language sql stable security definer set search_path = public, extensions as $$
  select e.mes, e.tipo, e.para, e.assunto, e.automatico, e.enviado_em,
         case when e.tipo = 'erro' then 'Erro: ' || e.assunto
              when r.id is null then 'Enviando…'
              when r.status_code between 200 and 299 then 'Enviado'
              else 'Erro ' || coalesce(r.status_code::text, '') || ': ' || left(coalesce(r.content, r.error_msg, ''), 200) end
  from public.ent_envios e left join net._http_response r on r.id = e.pedido_id
  where public.eh_admin()
  order by e.enviado_em desc limit 30;
$$;
revoke all on function public.ent_envios_recentes() from public, anon;
grant execute on function public.ent_envios_recentes() to authenticated;

-- Confere: deve aparecer a configuração com o lembrete ainda desligado.
select lembrete_ativo, hora, dia_inicio, a_cada, remetente, responder_para from public.ent_config;
