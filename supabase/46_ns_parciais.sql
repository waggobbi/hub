-- =====================================================================
-- NS: números de hoje da calculadora, visíveis para todos
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada.
-- Precisa dos scripts 01 (acessos), 07 (NS) e 12 (Colaboradores).
--
-- Cada vez que alguém grava os números de hoje de uma operação na aba NS
-- (recebidas, atendidas, até 20s), fica uma linha aqui com quem gravou e
-- o horário. A tela mostra para todos o último lançamento de cada operação.
-- Nome, horário e dia são preenchidos pelo banco (ninguém consegue fingir).
-- =====================================================================

begin;

create table if not exists public.ns_parciais (
  id          bigint generated always as identity primary key,
  dia         date not null,
  operacao    text not null,          -- id da operação na tela (araraquara-sac, limeira, ...)
  recebidas   integer check (recebidas >= 0),
  atendidas   integer check (atendidas >= 0),
  ate20       integer check (ate20 >= 0),
  user_id     uuid,
  autor       text not null default '',
  em          timestamptz not null default now()
);
create index if not exists ns_parciais_dia on public.ns_parciais (dia, operacao, em desc);

create or replace function public.ns_parciais_preencher()
returns trigger language plpgsql security definer set search_path = public, auth as $$
declare v_email text;
begin
  new.user_id := auth.uid();
  new.em := now();
  new.dia := (now() at time zone 'America/Sao_Paulo')::date;
  select u.email into v_email from auth.users u where u.id = auth.uid();
  new.autor := coalesce(
    (select c.nome from public.colaboradores c
      where lower(trim(c.email)) = lower(v_email)
      order by (c.situacao = 'Desligado'), c.id limit 1),
    split_part(coalesce(v_email, ''), '@', 1));
  return new;
end $$;
drop trigger if exists ns_parciais_preencher on public.ns_parciais;
create trigger ns_parciais_preencher before insert on public.ns_parciais
  for each row execute function public.ns_parciais_preencher();

alter table public.ns_parciais enable row level security;
drop policy if exists "ver parciais NS" on public.ns_parciais;
create policy "ver parciais NS" on public.ns_parciais
  for select to authenticated using (public.tem_acesso('ns'));
drop policy if exists "gravar parciais NS" on public.ns_parciais;
create policy "gravar parciais NS" on public.ns_parciais
  for insert to authenticated with check (public.tem_acesso('ns'));
grant select, insert on public.ns_parciais to authenticated;
-- Lançamentos não são alterados nem apagados: cada gravação é uma linha nova.
revoke update, delete on public.ns_parciais from anon, authenticated;

commit;
