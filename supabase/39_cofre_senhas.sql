-- =====================================================================
-- Cofre de senhas: usuários e senhas dos sistemas da equipe
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada (a chave não é trocada).
-- Precisa dos scripts 01 (acessos) e 17 (Usuários).
--
-- Como protege:
--   1. Senha e observação ficam criptografadas (AES-256). A chave fica no
--      Vault do Supabase, separada da tabela, e nunca vai para o navegador.
--   2. As tabelas não podem ser lidas direto: só pelas funções daqui.
--   3. As funções exigem login no Hub com a ferramenta "cofre" liberada.
--   4. Cada senha é vista por quem cadastrou, pelo administrador e pelas
--      pessoas marcadas nela. Ver, copiar e mudar fica no histórico.
-- =====================================================================

begin;

-- ---------- 1. Chave (criada uma única vez) ----------
do $$
begin
  if not exists (select 1 from vault.secrets where name = 'cofre_chave') then
    perform vault.create_secret(encode(extensions.gen_random_bytes(32), 'hex'), 'cofre_chave',
      'Chave do Cofre de senhas do Hub. Se for apagada, as senhas guardadas se perdem.');
  end if;
end $$;

-- ---------- 2. Tabelas ----------
create table if not exists public.cofre_itens (
  id             bigint generated always as identity primary key,
  sistema        text not null,
  categoria      text,
  endereco       text,
  usuario        text,
  senha_cripto   bytea not null,
  obs_cripto     bytea,
  senha_em       timestamptz not null default now(),
  criado_por     uuid references auth.users(id) on delete set null,
  criado_em      timestamptz not null default now(),
  atualizado_em  timestamptz not null default now()
);
create table if not exists public.cofre_pessoas (
  item_id bigint not null references public.cofre_itens(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  primary key (item_id, user_id)
);
-- Sem ligação com cofre_itens de propósito: o histórico fica mesmo se a senha for excluída.
create table if not exists public.cofre_historico (
  id      bigint generated always as identity primary key,
  item_id bigint not null,
  sistema text not null,
  acao    text not null,
  por     text not null,
  em      timestamptz not null default now()
);
create index if not exists cofre_historico_item on public.cofre_historico (item_id, em desc);
-- Ninguém lê nem grava direto (sem regras = tudo bloqueado).
alter table public.cofre_itens     enable row level security;
alter table public.cofre_pessoas   enable row level security;
alter table public.cofre_historico enable row level security;
revoke all on public.cofre_itens, public.cofre_pessoas, public.cofre_historico from public, anon, authenticated;

-- ---------- 3. Funções internas (o navegador não consegue chamar) ----------
create or replace function public.cofre_chave()
returns text language plpgsql stable security definer set search_path = '' as $$
declare k text;
begin
  select decrypted_secret into k from vault.decrypted_secrets where name = 'cofre_chave';
  if k is null then raise exception 'A chave do cofre não foi encontrada.'; end if;
  return k;
end $$;

create or replace function public.cofre_exigir_acesso()
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null or not public.tem_acesso('cofre') then raise exception 'COFRE_SEM_ACESSO'; end if;
end $$;

create or replace function public.cofre_pode_editar(p_item bigint)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.cofre_itens i where i.id = p_item and (i.criado_por = auth.uid() or public.eh_admin()));
$$;
create or replace function public.cofre_pode_ver(p_item bigint)
returns boolean language sql stable security definer set search_path = '' as $$
  select public.cofre_pode_editar(p_item)
      or exists (select 1 from public.cofre_pessoas p where p.item_id = p_item and p.user_id = auth.uid());
$$;

create or replace function public.cofre_registrar(p_item bigint, p_sistema text, p_acao text)
returns void language sql security definer set search_path = '' as $$
  insert into public.cofre_historico (item_id, sistema, acao, por)
  values (p_item, p_sistema, p_acao, coalesce(auth.jwt() ->> 'email', 'sistema'));
$$;

-- ---------- 4. Funções usadas pela tela ----------
-- Quem tem a ferramenta liberada (para marcar quem vê cada senha)
create or replace function public.cofre_equipe()
returns table (id uuid, email text, nome text, admin boolean)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.cofre_exigir_acesso();
  return query
  select u.id, u.email::text, coalesce(c.nome, u.email::text),
         bool_or(a.ferramenta = '*')
  from auth.users u
  join public.acessos a on a.user_id = u.id and a.ferramenta in ('cofre', '*')
  left join lateral (
    select k.nome from public.colaboradores k where lower(trim(k.email)) = lower(u.email)
    order by (k.situacao = 'Desligado'), k.id limit 1
  ) c on true
  where coalesce(u.banned_until <= now(), true)
  group by u.id, u.email, c.nome
  order by 3;
end $$;

-- Lista sem as senhas: elas só saem uma por vez, em cofre_revelar
create or replace function public.cofre_listar()
returns table (id bigint, sistema text, categoria text, endereco text, usuario text, senha_em timestamptz,
               criado_por uuid, pode_editar boolean, pessoas uuid[])
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.cofre_exigir_acesso();
  return query
  select i.id, i.sistema, i.categoria, i.endereco, i.usuario, i.senha_em, i.criado_por,
         public.cofre_pode_editar(i.id),
         coalesce((select array_agg(p.user_id) from public.cofre_pessoas p where p.item_id = i.id), '{}')
  from public.cofre_itens i
  where public.cofre_pode_ver(i.id)
  order by lower(i.sistema), lower(i.usuario);
end $$;

create or replace function public.cofre_revelar(p_item bigint, p_motivo text default 'viu')
returns json language plpgsql security definer set search_path = '' as $$
declare i public.cofre_itens; k text;
begin
  perform public.cofre_exigir_acesso();
  select * into i from public.cofre_itens where id = p_item;
  if i.id is null or not public.cofre_pode_ver(p_item) then raise exception 'Senha não encontrada.'; end if;
  k := public.cofre_chave();
  perform public.cofre_registrar(i.id, i.sistema, case p_motivo when 'copiou' then 'copiou a senha' when 'editar' then 'abriu para editar' else 'viu a senha' end);
  return json_build_object('senha', extensions.pgp_sym_decrypt(i.senha_cripto, k),
    'obs', case when i.obs_cripto is not null then extensions.pgp_sym_decrypt(i.obs_cripto, k) end);
end $$;

create or replace function public.cofre_salvar(p_item bigint, p_sistema text, p_categoria text, p_endereco text,
  p_usuario text, p_senha text, p_obs text, p_pessoas uuid[])
returns bigint language plpgsql security definer set search_path = '' as $$
declare
  v_id bigint := p_item; k text; v_mudou boolean; v_antes uuid[]; v_depois uuid[];
  v_sis text := nullif(trim(p_sistema), ''); v_end text := nullif(trim(p_endereco), '');
  v_senha bytea; v_obs bytea; v_opc constant text := 'cipher-algo=aes256, compress-algo=0';
begin
  perform public.cofre_exigir_acesso();
  if v_sis is null then raise exception 'Escreva o nome do sistema.'; end if;
  if coalesce(p_senha, '') = '' then raise exception 'Escreva a senha.'; end if;
  if v_end is not null and v_end !~* '^https?://' then raise exception 'O endereço precisa começar com http:// ou https://'; end if;
  k := public.cofre_chave();
  v_senha := extensions.pgp_sym_encrypt(p_senha, k, v_opc);
  if coalesce(trim(p_obs), '') <> '' then v_obs := extensions.pgp_sym_encrypt(p_obs, k, v_opc); end if;

  if v_id is null then
    insert into public.cofre_itens (sistema, categoria, endereco, usuario, senha_cripto, obs_cripto, criado_por)
    values (v_sis, nullif(trim(p_categoria), ''), v_end, nullif(trim(p_usuario), ''), v_senha, v_obs, auth.uid())
    returning id into v_id;
    perform public.cofre_registrar(v_id, v_sis, 'cadastrou');
  else
    if not public.cofre_pode_editar(v_id) then raise exception 'Só quem cadastrou ou o administrador pode mudar esta senha.'; end if;
    select extensions.pgp_sym_decrypt(senha_cripto, k) is distinct from p_senha into v_mudou
    from public.cofre_itens where id = v_id for update;
    update public.cofre_itens set sistema = v_sis, categoria = nullif(trim(p_categoria), ''), endereco = v_end,
      usuario = nullif(trim(p_usuario), ''), obs_cripto = v_obs, atualizado_em = now(),
      senha_cripto = case when v_mudou then v_senha else senha_cripto end,
      senha_em = case when v_mudou then now() else senha_em end
    where id = v_id;
    perform public.cofre_registrar(v_id, v_sis, case when v_mudou then 'trocou a senha' else 'alterou os dados' end);
  end if;

  -- Só entra quem tem a ferramenta liberada
  select coalesce(array_agg(user_id order by user_id), '{}') into v_antes from public.cofre_pessoas where item_id = v_id;
  delete from public.cofre_pessoas where item_id = v_id and not (user_id = any(coalesce(p_pessoas, '{}')));
  insert into public.cofre_pessoas (item_id, user_id)
  select distinct v_id, a.user_id from public.acessos a
  where a.user_id = any(coalesce(p_pessoas, '{}')) and a.ferramenta in ('cofre', '*')
  on conflict do nothing;
  select coalesce(array_agg(user_id order by user_id), '{}') into v_depois from public.cofre_pessoas where item_id = v_id;
  if p_item is not null and v_antes <> v_depois then perform public.cofre_registrar(v_id, v_sis, 'mudou quem pode ver'); end if;
  return v_id;
end $$;

create or replace function public.cofre_excluir(p_item bigint)
returns void language plpgsql security definer set search_path = '' as $$
declare v_sis text;
begin
  perform public.cofre_exigir_acesso();
  if not public.cofre_pode_editar(p_item) then raise exception 'Só quem cadastrou ou o administrador pode excluir esta senha.'; end if;
  delete from public.cofre_itens where id = p_item returning sistema into v_sis;
  perform public.cofre_registrar(p_item, v_sis, 'excluiu');
end $$;

-- Histórico de uma senha (quem pode editar) ou geral (administrador, p_item nulo)
create or replace function public.cofre_ver_historico(p_item bigint default null)
returns table (sistema text, acao text, por text, em timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.cofre_exigir_acesso();
  if not (public.eh_admin() or (p_item is not null and public.cofre_pode_editar(p_item))) then
    raise exception 'Você não pode ver este histórico.';
  end if;
  return query select h.sistema, h.acao, h.por, h.em from public.cofre_historico h
  where p_item is null or h.item_id = p_item order by h.em desc, h.id desc limit 100;
end $$;

-- ---------- 5. Permissões ----------
revoke all on function public.cofre_chave(), public.cofre_exigir_acesso(), public.cofre_pode_editar(bigint),
  public.cofre_pode_ver(bigint), public.cofre_registrar(bigint, text, text) from public, anon, authenticated;
revoke all on function public.cofre_equipe(), public.cofre_listar(), public.cofre_revelar(bigint, text),
  public.cofre_salvar(bigint, text, text, text, text, text, text, uuid[]), public.cofre_excluir(bigint), public.cofre_ver_historico(bigint) from public, anon;
grant execute on function public.cofre_equipe(), public.cofre_listar(), public.cofre_revelar(bigint, text),
  public.cofre_salvar(bigint, text, text, text, text, text, text, uuid[]), public.cofre_excluir(bigint), public.cofre_ver_historico(bigint) to authenticated;

commit;

-- Confere: deve mostrar chave_criada = 1
select count(*) as chave_criada from vault.secrets where name = 'cofre_chave';
