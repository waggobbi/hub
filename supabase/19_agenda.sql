-- =====================================================================
-- Agenda do Outlook no Meu Dia (reuniões de hoje)
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada.
-- Precisa que os scripts 01 (acessos) e 07 (NS, código do robô) já tenham sido rodados.
--
-- Como os dados chegam: uma tarefa agendada do Claude lê o calendário do Outlook
-- algumas vezes por dia e chama a função agenda_gravar, com o MESMO código do robô
-- do NS (cabeçalho x-hub-robo). Só vai para o banco: horário, título, local e se
-- a presença está confirmada. Nada de participantes, descrição ou links de reunião.
--
-- Quem vê: só quem tem acesso total ('*'), ou seja, o Wag. Supervisores não veem.
-- =====================================================================

-- ---------- 1. Compromissos ----------
create table if not exists public.agenda_eventos (
  id          text primary key,              -- id do evento no Outlook
  dia         date not null,                 -- dia (horário de Brasília)
  inicio      timestamptz,                   -- vazio = dia inteiro
  fim         timestamptz,
  titulo      text not null default '',
  local       text not null default '',
  situacao    text not null default 'ocupado', -- ocupado, a-confirmar, livre
  link        text not null default '',      -- abrir o evento no Outlook (exige login)
  gravado_em  timestamptz not null default now()
);
create index if not exists agenda_eventos_dia on public.agenda_eventos (dia);

alter table public.agenda_eventos enable row level security;
drop policy if exists "ver agenda" on public.agenda_eventos;
create policy "ver agenda" on public.agenda_eventos
  for select to authenticated using (public.tem_acesso('agenda'));
grant select on public.agenda_eventos to authenticated;
revoke insert, update, delete on public.agenda_eventos from anon, authenticated;

-- ---------- 2. Última leitura (para a tela mostrar "atualizado às …") ----------
create table if not exists public.agenda_status (
  id          int primary key default 1 check (id = 1),
  lido_em     timestamptz not null default now(),
  resumo      text not null default ''
);
alter table public.agenda_status enable row level security;
drop policy if exists "ver status agenda" on public.agenda_status;
create policy "ver status agenda" on public.agenda_status
  for select to authenticated using (public.tem_acesso('agenda'));
grant select on public.agenda_status to authenticated;
revoke insert, update, delete on public.agenda_status from anon, authenticated;

-- ---------- 3. Função que o robô chama ----------
-- p = { "de": "2026-12-14", "ate": "2026-12-20", "eventos": [ {id, dia, inicio, fim, titulo, local, situacao, link}, ... ] }
-- Apaga o que havia entre "de" e "ate" e grava a lista nova (assim reuniões
-- canceladas ou remarcadas somem sozinhas). Apaga também o que for mais velho que 30 dias.
create or replace function public.agenda_gravar(p jsonb)
returns text language plpgsql security definer set search_path = public as $$
declare
  cab  text := coalesce(current_setting('request.headers', true), '{}')::json ->> 'x-hub-robo';
  ok   text;
  de   date := (p ->> 'de')::date;
  ate  date := (p ->> 'ate')::date;
  n    int;
begin
  select codigo into ok from public.ns_robo where id = 1;
  if cab is null or ok is null or cab <> ok then
    raise exception 'código do robô inválido' using errcode = '42501';
  end if;
  if de is null or ate is null or ate < de or ate - de > 31 then
    raise exception 'período inválido';
  end if;

  delete from public.agenda_eventos where dia between de and ate;
  delete from public.agenda_eventos where dia < current_date - 30;

  insert into public.agenda_eventos (id, dia, inicio, fim, titulo, local, situacao, link, gravado_em)
  select e ->> 'id',
         (e ->> 'dia')::date,
         nullif(e ->> 'inicio', '')::timestamptz,
         nullif(e ->> 'fim', '')::timestamptz,
         left(coalesce(e ->> 'titulo', ''), 300),
         left(coalesce(e ->> 'local', ''), 200),
         coalesce(nullif(e ->> 'situacao', ''), 'ocupado'),
         left(coalesce(e ->> 'link', ''), 1000),
         now()
  from jsonb_array_elements(coalesce(p -> 'eventos', '[]'::jsonb)) e
  where (e ->> 'dia')::date between de and ate
  on conflict (id) do update set
    dia = excluded.dia, inicio = excluded.inicio, fim = excluded.fim, titulo = excluded.titulo,
    local = excluded.local, situacao = excluded.situacao, link = excluded.link, gravado_em = now();
  get diagnostics n = row_count;

  insert into public.agenda_status (id, lido_em, resumo)
  values (1, now(), left(coalesce(p ->> 'resumo', n || ' compromissos'), 500))
  on conflict (id) do update set lido_em = now(), resumo = excluded.resumo;
  return n || ' compromissos gravados';
end $$;

revoke all on function public.agenda_gravar(jsonb) from public;
grant execute on function public.agenda_gravar(jsonb) to anon, authenticated;

select 'Agenda pronta' as resultado;
