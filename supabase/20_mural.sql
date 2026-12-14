-- =====================================================================
-- Mural de recados
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada.
-- Precisa dos scripts 01 (acessos), 12 (Colaboradores) e 17 (Usuários).
--
-- O que este script faz:
--   1. Cria a tabela de recados. Só o administrador (acesso total) publica,
--      edita e apaga.
--   2. Cada recado vai para: todos, alguns cargos, algumas operações ou
--      pessoas escolhidas. Cargo e operação vêm do perfil do colaborador
--      ligado ao login (mesmo e-mail).
--   3. Guarda quem clicou em "Li e entendi" e quando.
--   4. Dá ao administrador a lista de quem já leu e de quem falta ler.
-- =====================================================================

begin;

-- ---------- 1. Tabelas ----------
create table if not exists public.recados (
  id            bigint generated always as identity primary key,
  titulo        text not null,
  texto         text not null default '',
  importante    boolean not null default false,   -- abre numa janela ao entrar no Hub
  fixado        boolean not null default false,   -- fica no topo do mural
  expira_em     date,                             -- some do mural depois deste dia
  para_tipo     text not null default 'todos' check (para_tipo in ('todos', 'cargo', 'operacao', 'pessoas')),
  para_valores  text[] not null default '{}',     -- cargos, ids de operação ou ids de login
  autor         text,                             -- nome mostrado no recado
  criado_por    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  criado_em     timestamptz not null default now(),
  editado_em    timestamptz
);

create table if not exists public.recados_leituras (
  recado_id  bigint not null references public.recados(id) on delete cascade,
  user_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  lido_em    timestamptz not null default now(),
  primary key (recado_id, user_id)
);

-- ---------- 2. Para quem vai cada recado ----------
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
                                  and c.operacao_id::text = any(p_valores))
    else false end;
$$;
revoke all on function public.recado_alcanca(text, text[], uuid, text) from public, anon;
grant execute on function public.recado_alcanca(text, text[], uuid, text) to authenticated;

-- Dia de hoje no horário de Brasília
create or replace function public.hoje_br()
returns date language sql stable as $$ select (now() at time zone 'America/Sao_Paulo')::date; $$;

-- ---------- 3. Regras de segurança ----------
alter table public.recados enable row level security;
alter table public.recados_leituras enable row level security;

drop policy if exists "ver recados" on public.recados;
create policy "ver recados" on public.recados for select to authenticated using (
  public.eh_admin() or criado_por = auth.uid()
  or ((expira_em is null or expira_em >= public.hoje_br())
      and public.recado_alcanca(para_tipo, para_valores, auth.uid(), auth.jwt() ->> 'email'))
);

drop policy if exists "admin publica recados" on public.recados;
create policy "admin publica recados" on public.recados for all to authenticated
  using (public.eh_admin()) with check (public.eh_admin());

drop policy if exists "ver leituras" on public.recados_leituras;
create policy "ver leituras" on public.recados_leituras for select to authenticated
  using (user_id = auth.uid() or public.eh_admin());

drop policy if exists "marcar lido" on public.recados_leituras;
create policy "marcar lido" on public.recados_leituras for insert to authenticated
  with check (user_id = auth.uid() and exists (select 1 from public.recados r where r.id = recado_id));

-- ---------- 4. Quem recebe / quem já leu (só administrador) ----------
create or replace function public.recados_destinos(p_tipo text, p_valores text[], p_autor uuid)
returns table (user_id uuid, email text, nome text)
language sql stable security definer set search_path = public, auth as $$
  select u.id, u.email::text,
         coalesce((select c.nome from public.colaboradores c
                   where lower(trim(c.email)) = lower(u.email)
                   order by (c.situacao = 'Desligado'), c.id limit 1), u.email::text)
  from auth.users u
  where (u.banned_until is null or u.banned_until < now())
    and u.id is distinct from p_autor
    and public.recado_alcanca(p_tipo, p_valores, u.id, u.email);
$$;
revoke all on function public.recados_destinos(text, text[], uuid) from public, anon, authenticated;

-- Quantas pessoas um recado vai alcançar (prévia na hora de escrever)
create or replace function public.recados_contar_destinos(p_tipo text, p_valores text[])
returns integer language plpgsql stable security definer set search_path = public, auth as $$
begin
  if not public.eh_admin() then raise exception 'Só o administrador pode fazer isso.'; end if;
  return (select count(*) from public.recados_destinos(p_tipo, p_valores, auth.uid()));
end $$;
revoke all on function public.recados_contar_destinos(text, text[]) from public, anon;
grant execute on function public.recados_contar_destinos(text, text[]) to authenticated;

-- Para cada recado: quantos recebem e quantos já leram
create or replace function public.recados_contagem()
returns table (recado_id bigint, total integer, lidos integer)
language plpgsql stable security definer set search_path = public, auth as $$
begin
  if not public.eh_admin() then raise exception 'Só o administrador pode fazer isso.'; end if;
  return query
  select r.id, count(d.user_id)::int, count(l.user_id)::int
  from public.recados r
  left join lateral public.recados_destinos(r.para_tipo, r.para_valores, r.criado_por) d on true
  left join public.recados_leituras l on l.recado_id = r.id and l.user_id = d.user_id
  group by r.id;
end $$;
revoke all on function public.recados_contagem() from public, anon;
grant execute on function public.recados_contagem() to authenticated;

-- Lista de quem já leu e de quem falta ler um recado
create or replace function public.recados_leitores(p_recado bigint)
returns table (user_id uuid, nome text, email text, lido_em timestamptz)
language plpgsql stable security definer set search_path = public, auth as $$
begin
  if not public.eh_admin() then raise exception 'Só o administrador pode fazer isso.'; end if;
  return query
  select d.user_id, d.nome, d.email, l.lido_em
  from public.recados r
  cross join lateral public.recados_destinos(r.para_tipo, r.para_valores, r.criado_por) d
  left join public.recados_leituras l on l.recado_id = r.id and l.user_id = d.user_id
  where r.id = p_recado
  order by l.lido_em nulls first, d.nome;
end $$;
revoke all on function public.recados_leitores(bigint) from public, anon;
grant execute on function public.recados_leitores(bigint) to authenticated;

commit;

-- Confere: deve mostrar as duas tabelas novas
select table_name from information_schema.tables
where table_schema = 'public' and table_name like 'recados%' order by 1;
