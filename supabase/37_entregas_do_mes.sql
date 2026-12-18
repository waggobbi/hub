-- =====================================================================
-- Entregas do mês das supervisoras (uma por operação)
--   * Atendente destaque do mês (nome + texto)
--   * Resumo mensal da operação + pendências com o cliente
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada.
--
-- Como funciona (sem IA, só o próprio banco):
--   * Quem participa = quem tem a caixinha "Entregas do mês" marcada em
--     Usuários e acessos. Nome e operação vêm do cadastro de Colaboradores
--     (pelo e-mail do login).
--   * Prazo: última sexta-feira do mês (se for feriado nacional, o dia útil anterior).
--   * O que a supervisora manda fica travado. Para corrigir, ela faz uma
--     nova versão; a primeira continua guardada.
--   * Você monta UMA mensagem com tudo (o Hub deixa um rascunho pronto),
--     ajusta e o Hub manda para o SEU e-mail. Você encaminha.
--   * Lembrete automático só para quem ainda não entregou, com cópia
--     para você.
-- Precisa: script 12 (colaboradores), 15 (chave do Resend no cofre) e 17.
-- =====================================================================

create extension if not exists pg_net with schema extensions;
create extension if not exists pg_cron;

-- ---------- 1. Configuração (botão "Lembrete automático" na tela) ----------
create table if not exists public.ent_config (
  id              int primary key default 1 check (id = 1),
  lembrete_ativo  boolean not null default false,
  hora            int not null default 9 check (hora between 0 and 23),       -- horário de Brasília
  dias_antes      int not null default 4 check (dias_antes between 0 and 14), -- começa N dias antes do prazo
  a_cada          int not null default 2 check (a_cada between 1 and 7),      -- repete a cada N dias (o dia do prazo sempre entra)
  depois_do_prazo boolean not null default true,                              -- atrasadas: todo dia útil até o fim do mês
  copia_para_mim  boolean not null default true,                              -- você recebe um resumo de quem foi cobrado
  remetente       text not null default 'Hub <hub@wagnergobbi.com.br>',
  meu_email       text not null default '',                                   -- recebe a mensagem montada e as cópias
  atualizado_em   timestamptz not null default now()
);
insert into public.ent_config (id, meu_email)
select 1, coalesce((select string_agg(distinct u.email, ', ') from auth.users u
                    join public.acessos a on a.user_id = u.id and a.ferramenta = '*'), '')
on conflict (id) do nothing;
alter table public.ent_config enable row level security;
drop policy if exists "admin configura entregas" on public.ent_config;
create policy "admin configura entregas" on public.ent_config for all to authenticated
  using (public.eh_admin()) with check (public.eh_admin());
grant select, update on public.ent_config to authenticated;

-- Páscoa (para achar a Sexta-feira Santa)
create or replace function public.ent_pascoa(a int) returns date language plpgsql immutable as $$
declare b int; c int; d int; e int; f int; g int; h int; i int; k int; l int; m int; mes int; dia int;
begin
  b := a / 100; c := a % 100; d := b / 4; e := b % 4; f := (b + 8) / 25; g := (b - f + 1) / 3;
  h := (19 * (a % 19) + b - d - g + 15) % 30; i := c / 4; k := c % 4;
  l := (32 + 2 * e + 2 * i - h - k) % 7; m := ((a % 19) + 11 * h + 22 * l) / 451;
  mes := (h + l - 7 * m + 114) / 31; dia := ((h + l - 7 * m + 114) % 31) + 1;
  return make_date(a, mes, dia);
end $$;

-- Feriado nacional (fixos + Sexta-feira Santa)
create or replace function public.ent_feriado(d date) returns boolean language sql immutable as $$
  select to_char(d, 'DD/MM') in ('01/01','21/04','01/05','07/09','12/10','02/11','15/11','20/11','25/12')
      or d = public.ent_pascoa(extract(year from d)::int) - 2;
$$;

-- Prazo do mês = última sexta-feira; se for feriado, o dia útil anterior
create or replace function public.ent_prazo(p_mes date) returns date language plpgsql immutable as $$
declare u date := (date_trunc('month', p_mes) + interval '1 month - 1 day')::date;
begin
  u := u - ((extract(dow from u)::int - 5 + 7) % 7);
  while public.ent_feriado(u) or extract(dow from u) in (0, 6) loop u := u - 1; end loop;
  return u;
end $$;
grant execute on function public.ent_prazo(date) to authenticated;

-- ---------- 2. O que cada supervisora mandou (cada envio é uma versão travada) ----------
create table if not exists public.ent_indicacoes (
  id                      bigint generated always as identity primary key,
  mes                     date not null check (extract(day from mes) = 1),
  tipo                    text not null check (tipo in ('destaque', 'resumo')),
  operacao_id             bigint not null references public.hc_operacoes(id),
  versao                  int not null default 1,
  user_id                 uuid not null default auth.uid() references auth.users(id) on delete cascade,
  autor                   text not null default '',
  destaque_colaborador_id bigint references public.colaboradores(id) on delete set null,
  destaque_nome           text not null default '',
  texto                   text not null default '',   -- destaque: por que | resumo: como foi o mês
  pendencias              text not null default '',   -- só no resumo: pendências com o cliente
  criado_em               timestamptz not null default now(),
  unique (mes, tipo, operacao_id, versao)
);
alter table public.ent_indicacoes enable row level security;

-- Numera a versão e carimba quem mandou (o site não escolhe esses campos)
create or replace function public.ent_indicacoes_carimbo()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null then new.user_id := auth.uid(); end if;
  new.criado_em := now();
  new.autor := coalesce((select c.nome from colaboradores c join auth.users u on lower(trim(c.email)) = lower(u.email)
                         where u.id = new.user_id order by (c.situacao = 'Ativo') desc, c.id limit 1),
                        (select split_part(email, '@', 1) from auth.users where id = new.user_id), '');
  perform pg_advisory_xact_lock(hashtext(new.mes::text || new.tipo || new.operacao_id::text));
  new.versao := coalesce((select max(versao) from ent_indicacoes
                          where mes = new.mes and tipo = new.tipo and operacao_id = new.operacao_id), 0) + 1;
  return new;
end $$;
drop trigger if exists ent_indicacoes_carimbo on public.ent_indicacoes;
create trigger ent_indicacoes_carimbo before insert on public.ent_indicacoes
  for each row execute function public.ent_indicacoes_carimbo();

-- Vê: quem mandou e o administrador. Manda: quem tem acesso. Ninguém muda nem apaga.
drop policy if exists "ver entregas" on public.ent_indicacoes;
create policy "ver entregas" on public.ent_indicacoes for select to authenticated
  using (user_id = auth.uid() or public.eh_admin());
drop policy if exists "mandar entrega" on public.ent_indicacoes;
create policy "mandar entrega" on public.ent_indicacoes for insert to authenticated
  with check (public.tem_acesso('entregas-mes'));
revoke update, delete on public.ent_indicacoes from authenticated;
grant select, insert on public.ent_indicacoes to authenticated;

-- ---------- 3. A mensagem que você monta (uma por mês e assunto) ----------
create table if not exists public.ent_mensagens (
  mes           date not null check (extract(day from mes) = 1),
  tipo          text not null check (tipo in ('destaque', 'resumo')),
  assunto       text not null default '',
  corpo         text not null default '',
  enviado_em    timestamptz,                -- última vez que o Hub mandou para o seu e-mail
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

-- ---------- 4. Registro de e-mails (lembretes e envios) ----------
create table if not exists public.ent_envios (
  id          bigint generated always as identity primary key,
  mes         date not null,
  tipo        text not null,                -- 'lembrete', 'copia', 'destaque', 'resumo' ou 'erro'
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

-- ---------- 5. Quem participa, a operação de cada uma e o que já mandou ----------
-- Uma linha por supervisora participante (operação do cadastro dela).
drop function if exists public.ent_participantes(date);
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
  left join public.hc_operacoes o on o.id = c.operacao_id
  left join lateral (select min(i.criado_em) primeiro, count(*) n from public.ent_indicacoes i
                     where i.mes = p_mes and i.tipo = 'destaque' and i.operacao_id = o.id) d on true
  left join lateral (select min(i.criado_em) primeiro, count(*) n from public.ent_indicacoes i
                     where i.mes = p_mes and i.tipo = 'resumo' and i.operacao_id = o.id) r on true
  where a.ferramenta = 'entregas-mes'
    and (u.banned_until is null or u.banned_until < now())
    and (auth.uid() is null or public.eh_admin())
  order by o.nome nulls last, 2;
$$;
revoke all on function public.ent_participantes(date) from public, anon;
grant execute on function public.ent_participantes(date) to authenticated;

-- Para a supervisora: a operação dela, a lista de operações e de atendentes.
drop function if exists public.ent_eu();
create or replace function public.ent_eu()
returns table (nome text, operacao_id bigint)
language sql stable security definer set search_path = public as $$
  select c.nome, c.operacao_id from public.colaboradores c join auth.users u on lower(trim(c.email)) = lower(u.email)
  where u.id = auth.uid() order by (c.situacao = 'Ativo') desc, c.id limit 1;
$$;
revoke all on function public.ent_eu() from public, anon;
grant execute on function public.ent_eu() to authenticated;

drop function if exists public.ent_operacoes();
create or replace function public.ent_operacoes()
returns table (id bigint, nome text)
language sql stable security definer set search_path = public as $$
  select o.id, o.nome from public.hc_operacoes o where public.tem_acesso('entregas-mes') order by o.nome;
$$;
revoke all on function public.ent_operacoes() from public, anon;
grant execute on function public.ent_operacoes() to authenticated;

drop function if exists public.ent_meu_time();
create or replace function public.ent_meu_time()
returns table (id bigint, nome text, operacao_id bigint, operacao text)
language sql stable security definer set search_path = public as $$
  select c.id, c.nome, c.operacao_id, o.nome
  from public.colaboradores c left join public.hc_operacoes o on o.id = c.operacao_id
  where public.tem_acesso('entregas-mes') and c.situacao <> 'Desligado'
    and c.cargo not in ('Supervisor', 'Coordenador')
  order by c.nome;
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

-- ---------- 7. Mandar a mensagem montada para o SEU e-mail ----------
create or replace function public.ent_enviar(p_mes date, p_tipo text)
returns bigint language plpgsql security definer set search_path = public, extensions as $$
declare cfg ent_config; m ent_mensagens; chave text; v_para text[]; pid bigint;
begin
  if not public.eh_admin() then raise exception 'Só o administrador envia' using errcode = '42501'; end if;
  select * into cfg from ent_config where id = 1;
  select * into m from ent_mensagens where mes = p_mes and tipo = p_tipo;
  if m.mes is null or trim(m.corpo) = '' then raise exception 'A mensagem está vazia.'; end if;
  v_para := ent_lista_emails(cfg.meu_email);
  if coalesce(array_length(v_para, 1), 0) = 0 then raise exception 'Coloque o seu e-mail em "Lembrete automático".'; end if;
  select decrypted_secret into chave from vault.decrypted_secrets where name = 'resend_api_key';
  if chave is null or chave = '' then raise exception 'Falta guardar a chave do Resend (script 15).'; end if;

  select net.http_post(url := 'https://api.resend.com/emails',
    headers := jsonb_build_object('Authorization', 'Bearer ' || chave, 'Content-Type', 'application/json'),
    body := jsonb_build_object('from', cfg.remetente, 'to', to_jsonb(v_para), 'subject', m.assunto,
      'html', '<div style="font-family:Segoe UI,Arial,sans-serif;font-size:14px;color:#1b1c1e;max-width:720px">'
              || ent_texto_html(m.corpo) || '</div>',
      'text', replace(m.corpo, '**', '')),
    timeout_milliseconds := 10000) into pid;

  update ent_mensagens set enviado_em = now(), pedido_id = pid, enviado_para = array_to_string(v_para, ', ')
   where mes = p_mes and tipo = p_tipo;
  insert into ent_envios (mes, tipo, para, assunto, pedido_id, automatico)
  values (p_mes, p_tipo, array_to_string(v_para, ', '), m.assunto, pid, false);
  return pid;
end $$;
revoke all on function public.ent_enviar(date, text) from public, anon;
grant execute on function public.ent_enviar(date, text) to authenticated;

-- ---------- 8. Lembrete para quem ainda não entregou ----------
create or replace function public.ent_lembrar(p_mes date, p_automatico boolean default false)
returns int language plpgsql security definer set search_path = public, extensions as $$
declare
  cfg ent_config; chave text; s record; falta text[]; assunto text; html text; pid bigint; n int := 0;
  prazo date := ent_prazo(p_mes); hoje date := (now() at time zone 'America/Sao_Paulo')::date;
  meus text[]; cobradas text[] := '{}';
begin
  if auth.uid() is not null and not public.eh_admin() then raise exception 'Só o administrador cobra' using errcode = '42501'; end if;
  select * into cfg from ent_config where id = 1;
  meus := ent_lista_emails(cfg.meu_email);
  select decrypted_secret into chave from vault.decrypted_secrets where name = 'resend_api_key';
  if chave is null or chave = '' then raise exception 'Falta guardar a chave do Resend (script 15).'; end if;

  for s in select * from ent_participantes(p_mes) where operacao_id is not null loop
    falta := '{}';
    if s.destaque_versoes = 0 then falta := array_append(falta, 'o <b>atendente destaque</b> do mês (nome e texto)'); end if;
    if s.resumo_versoes = 0 then falta := array_append(falta, 'o <b>resumo mensal da operação</b> e as pendências com o cliente'); end if;
    continue when cardinality(falta) = 0 or coalesce(s.email, '') not like '%@%';

    assunto := case when hoje > prazo then 'Atrasado: ' else 'Lembrete: ' end || 'entregas de ' || ent_mes_nome(p_mes) || ' no Hub';
    html := '<div style="font-family:Segoe UI,Arial,sans-serif;font-size:14px;color:#1b1c1e;max-width:600px;line-height:1.6">'
      || '<p>Oi, ' || replace(replace(initcap(lower(split_part(s.nome, ' ', 1))), '<', ''), '>', '') || '!</p>'
      || '<p>Ainda falta mandar no Hub, da operação <b>' || replace(replace(s.operacao, '<', ''), '>', '') || '</b>, referente a <b>' || ent_mes_nome(p_mes) || '</b>:</p>'
      || '<ul style="margin:0 0 14px;padding-left:20px">' || (select string_agg('<li>' || f || '</li>', '') from unnest(falta) f) || '</ul>'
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
    cobradas := array_append(cobradas, initcap(lower(split_part(s.nome, ' ', 1))) || ' (' || s.operacao || '): '
      || array_to_string(array(select case when f like '%destaque%' then 'destaque' else 'resumo' end from unnest(falta) f), ' e '));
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

-- É dia de lembrete? (usado pelo relógio). Nunca em fim de semana ou feriado.
create or replace function public.ent_dia_de_lembrete(p_dia date, p_dias_antes int, p_a_cada int, p_depois boolean)
returns boolean language sql immutable as $$
  select case
    when p_dia <= ent_prazo(p_dia) then p_dia >= ent_prazo(p_dia) - p_dias_antes and (ent_prazo(p_dia) - p_dia) % p_a_cada = 0
                                       and extract(dow from p_dia) between 1 and 5 and not ent_feriado(p_dia)
    else p_depois and extract(dow from p_dia) between 1 and 5 and not ent_feriado(p_dia)
  end;
$$;

-- O relógio: toda hora confere se hoje é dia de lembrete e se é o horário escolhido.
create or replace function public.ent_lembrete_automatico()
returns void language plpgsql security definer set search_path = public as $$
declare
  cfg ent_config;
  agora timestamp := now() at time zone 'America/Sao_Paulo';
  hoje date := agora::date;
  mes date := date_trunc('month', hoje)::date;
begin
  select * into cfg from ent_config where id = 1;
  if cfg.id is null or not cfg.lembrete_ativo or extract(hour from agora) <> cfg.hora then return; end if;
  if not ent_dia_de_lembrete(hoje, cfg.dias_antes, cfg.a_cada, cfg.depois_do_prazo) then return; end if;
  if exists (select 1 from ent_envios where tipo in ('lembrete', 'erro') and automatico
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

-- Confere: configuração (lembrete começa desligado) e o prazo deste mês.
select lembrete_ativo, hora, dias_antes, a_cada, meu_email,
       to_char(public.ent_prazo(current_date), 'DD/MM') as prazo_deste_mes
from public.ent_config;
