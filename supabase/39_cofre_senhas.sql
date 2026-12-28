-- =====================================================================
-- Cofre de senhas: sistemas de cada operação e os acessos dos atendentes
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada (a chave não é trocada).
-- Precisa dos scripts 01 (acessos), 12 (Colaboradores), 17 (Usuários) e
-- 40 (supervisor com várias operações).
--
-- Como é organizado: operação > sistema > acesso (usuário e senha) > atendente.
--
-- Como protege:
--   1. Senha e observação ficam criptografadas (AES-256). A chave fica no
--      Vault do Supabase, separada da tabela, e nunca vai para o navegador.
--   2. As tabelas não podem ser lidas direto: só pelas funções daqui.
--   3. Precisa ter a ferramenta "cofre" liberada. O administrador vê tudo;
--      supervisor e coordenador veem só as operações do próprio perfil.
--      Atendente não vê nada, mesmo se a ferramenta for liberada: o login
--      deles no Escritório virtual é o número do Intelix, fácil de adivinhar.
--   4. Ver, copiar e mudar senha fica no histórico.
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
create table if not exists public.cofre_sistemas (
  id          bigint generated always as identity primary key,
  operacao_id bigint not null references public.hc_operacoes(id),
  nome        text not null,
  endereco    text,
  criado_em   timestamptz not null default now()
);
create unique index if not exists cofre_sistemas_nome on public.cofre_sistemas (operacao_id, lower(nome));

create table if not exists public.cofre_acessos (
  id             bigint generated always as identity primary key,
  sistema_id     bigint not null references public.cofre_sistemas(id) on delete cascade,
  colaborador_id bigint references public.colaboradores(id) on delete set null,  -- vazio = sem atendente
  usuario        text,
  senha_cripto   bytea not null,
  obs_cripto     bytea,
  senha_em       timestamptz not null default now(),
  criado_em      timestamptz not null default now()
);
create index if not exists cofre_acessos_sistema on public.cofre_acessos (sistema_id);
create index if not exists cofre_acessos_colaborador on public.cofre_acessos (colaborador_id);

-- Sem ligação com as outras tabelas de propósito: o histórico fica mesmo se o acesso for excluído.
create table if not exists public.cofre_historico (
  id          bigint generated always as identity primary key,
  operacao_id bigint not null,
  acesso_id   bigint,
  alvo        text not null,
  acao        text not null,
  por         text not null,
  em          timestamptz not null default now()
);
create index if not exists cofre_historico_operacao on public.cofre_historico (operacao_id, em desc);
create index if not exists cofre_historico_acesso on public.cofre_historico (acesso_id, em desc);

-- Ninguém lê nem grava direto (sem regras = tudo bloqueado).
alter table public.cofre_sistemas  enable row level security;
alter table public.cofre_acessos   enable row level security;
alter table public.cofre_historico enable row level security;
revoke all on public.cofre_sistemas, public.cofre_acessos, public.cofre_historico from public, anon, authenticated;

-- ---------- 3. Funções internas (o navegador não consegue chamar) ----------
create or replace function public.cofre_chave()
returns text language plpgsql stable security definer set search_path = '' as $$
declare k text;
begin
  select decrypted_secret into k from vault.decrypted_secrets where name = 'cofre_chave';
  if k is null then raise exception 'A chave do cofre não foi encontrada.'; end if;
  return k;
end $$;

create or replace function public.cofre_cifrar(p_texto text)
returns bytea language sql volatile security definer set search_path = '' as $$
  select extensions.pgp_sym_encrypt(p_texto, public.cofre_chave(), 'cipher-algo=aes256, compress-algo=0');
$$;

-- Operações que quem está usando pode ver e mexer
create or replace function public.cofre_operacoes()
returns bigint[] language plpgsql stable security definer set search_path = '' as $$
declare v bigint[];
begin
  if auth.uid() is null or not public.tem_acesso('cofre') then return '{}'; end if;
  if public.eh_admin() then
    select coalesce(array_agg(o.id), '{}') into v from public.hc_operacoes o;
    return v;
  end if;
  select public.colab_operacoes(c.cargo, c.operacao_id, c.sup_ops) into v
  from public.colaboradores c join auth.users u on lower(trim(c.email)) = lower(u.email)
  where u.id = auth.uid() and c.situacao = 'Ativo' and c.cargo in ('Supervisor', 'Coordenador')
  order by c.id limit 1;
  return coalesce(v, '{}');
end $$;

create or replace function public.cofre_exigir(p_operacao bigint)
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if p_operacao is null or not (p_operacao = any(public.cofre_operacoes())) then
    raise exception 'Você não tem acesso a esta operação no cofre.';
  end if;
end $$;

create or replace function public.cofre_registrar(p_operacao bigint, p_acesso bigint, p_alvo text, p_acao text)
returns void language sql security definer set search_path = '' as $$
  insert into public.cofre_historico (operacao_id, acesso_id, alvo, acao, por)
  values (p_operacao, p_acesso, p_alvo, p_acao, coalesce(auth.jwt() ->> 'email', 'sistema'));
$$;

-- "Intelix, usuário 454 (Fulana)"
create or replace function public.cofre_alvo(p_acesso bigint)
returns text language sql stable security definer set search_path = '' as $$
  select s.nome || coalesce(', usuário ' || a.usuario, '') || coalesce(' (' || c.nome || ')', '')
  from public.cofre_acessos a join public.cofre_sistemas s on s.id = a.sistema_id
  left join public.colaboradores c on c.id = a.colaborador_id where a.id = p_acesso;
$$;

-- ---------- 4. Funções usadas pela tela ----------
-- Tudo o que a tela mostra, menos as senhas: elas só saem uma por vez, em cofre_revelar
create or replace function public.cofre_dados()
returns json language plpgsql stable security definer set search_path = '' as $$
declare ops bigint[] := public.cofre_operacoes();
begin
  if cardinality(ops) = 0 then raise exception 'COFRE_SEM_ACESSO'; end if;
  return json_build_object(
    'admin', public.eh_admin(),
    'operacoes', (select coalesce(json_agg(json_build_object('id', o.id, 'nome', o.nome) order by o.ordem, o.id), '[]')
                  from public.hc_operacoes o where o.id = any(ops)),
    'sistemas', (select coalesce(json_agg(json_build_object('id', s.id, 'operacao_id', s.operacao_id, 'nome', s.nome, 'endereco', s.endereco) order by lower(s.nome)), '[]')
                 from public.cofre_sistemas s where s.operacao_id = any(ops)),
    'acessos', (select coalesce(json_agg(json_build_object('id', a.id, 'sistema_id', a.sistema_id, 'colaborador_id', a.colaborador_id,
                         'usuario', a.usuario, 'tem_obs', a.obs_cripto is not null, 'senha_em', a.senha_em) order by a.id), '[]')
                from public.cofre_acessos a join public.cofre_sistemas s on s.id = a.sistema_id where s.operacao_id = any(ops)),
    -- ops: a operação da pessoa e as que ela atende como apoio ou compartilhada
    'pessoas', (select coalesce(json_agg(json_build_object('id', c.id, 'nome', c.nome, 'desligado', c.situacao = 'Desligado', 'ops',
                         array_remove(array[c.operacao_id] || c.apoio_ops || c.semana_ops, null)) order by c.nome), '[]')
                from public.colaboradores c
                where (c.situacao <> 'Desligado' and c.cargo not in ('Supervisor', 'Coordenador'))
                   or exists (select 1 from public.cofre_acessos a join public.cofre_sistemas s on s.id = a.sistema_id
                              where a.colaborador_id = c.id and s.operacao_id = any(ops))));
end $$;

create or replace function public.cofre_revelar(p_acesso bigint, p_motivo text default 'viu')
returns json language plpgsql security definer set search_path = '' as $$
declare a public.cofre_acessos; v_op bigint; k text;
begin
  select * into a from public.cofre_acessos where id = p_acesso;
  select operacao_id into v_op from public.cofre_sistemas where id = a.sistema_id;
  perform public.cofre_exigir(v_op);
  k := public.cofre_chave();
  perform public.cofre_registrar(v_op, a.id, public.cofre_alvo(a.id),
    case p_motivo when 'copiou' then 'copiou a senha' when 'editar' then 'abriu para editar' else 'viu a senha' end);
  return json_build_object('senha', extensions.pgp_sym_decrypt(a.senha_cripto, k),
    'obs', case when a.obs_cripto is not null then extensions.pgp_sym_decrypt(a.obs_cripto, k) end);
end $$;

-- Card do atendente: todos os acessos da pessoa nas operações de quem pediu, já com as senhas
create or replace function public.cofre_card(p_colaborador bigint)
returns json language plpgsql security definer set search_path = '' as $$
declare ops bigint[] := public.cofre_operacoes(); k text; v json; r record;
begin
  if cardinality(ops) = 0 then raise exception 'COFRE_SEM_ACESSO'; end if;
  k := public.cofre_chave();
  select json_agg(json_build_object('operacao', o.nome, 'sistema', s.nome, 'endereco', s.endereco, 'usuario', a.usuario,
           'senha', extensions.pgp_sym_decrypt(a.senha_cripto, k)) order by o.ordem, o.id, lower(s.nome), a.id) into v
  from public.cofre_acessos a join public.cofre_sistemas s on s.id = a.sistema_id join public.hc_operacoes o on o.id = s.operacao_id
  where a.colaborador_id = p_colaborador and s.operacao_id = any(ops);
  if v is null then raise exception 'Este atendente ainda não tem acessos.'; end if;
  for r in select a.id, s.operacao_id from public.cofre_acessos a join public.cofre_sistemas s on s.id = a.sistema_id
           where a.colaborador_id = p_colaborador and s.operacao_id = any(ops) loop
    perform public.cofre_registrar(r.operacao_id, r.id, public.cofre_alvo(r.id), 'gerou o card');
  end loop;
  return v;
end $$;

-- Sistema novo (em uma ou mais operações) ou alterado (p_sistema preenchido)
create or replace function public.cofre_salvar_sistema(p_sistema bigint, p_operacoes bigint[], p_nome text, p_endereco text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_op bigint; v_nome text := nullif(trim(p_nome), ''); v_end text := nullif(trim(p_endereco), '');
begin
  if v_nome is null then raise exception 'Escreva o nome do sistema.'; end if;
  if v_end is not null and v_end !~* '^https?://' then raise exception 'O endereço precisa começar com http:// ou https://'; end if;
  if p_sistema is not null then
    select operacao_id into v_op from public.cofre_sistemas where id = p_sistema;
    perform public.cofre_exigir(v_op);
    update public.cofre_sistemas set nome = v_nome, endereco = v_end where id = p_sistema;
    perform public.cofre_registrar(v_op, null, v_nome, 'alterou o sistema');
    return;
  end if;
  if coalesce(cardinality(p_operacoes), 0) = 0 then raise exception 'Escolha pelo menos uma operação.'; end if;
  for v_op in select distinct unnest(p_operacoes) loop
    perform public.cofre_exigir(v_op);
    insert into public.cofre_sistemas (operacao_id, nome, endereco) values (v_op, v_nome, v_end);
    perform public.cofre_registrar(v_op, null, v_nome, 'cadastrou o sistema');
  end loop;
exception when unique_violation then
  raise exception 'Já existe um sistema com este nome na operação.';
end $$;

create or replace function public.cofre_excluir_sistema(p_sistema bigint)
returns void language plpgsql security definer set search_path = '' as $$
declare s public.cofre_sistemas; n int;
begin
  select * into s from public.cofre_sistemas where id = p_sistema;
  perform public.cofre_exigir(s.operacao_id);
  select count(*) into n from public.cofre_acessos where sistema_id = p_sistema;
  delete from public.cofre_sistemas where id = p_sistema;
  perform public.cofre_registrar(s.operacao_id, null, s.nome, 'excluiu o sistema com ' || n || ' acesso(s)');
end $$;

-- Acessos novos: um ou vários de uma vez. Se um der erro, nenhum é gravado.
-- p_lista = [{"colaborador_id": 1, "usuario": "...", "senha": "...", "obs": "..."}]
create or replace function public.cofre_novos_acessos(p_sistema bigint, p_lista jsonb)
returns int language plpgsql security definer set search_path = '' as $$
declare v_op bigint; r record; v_id bigint; n int := 0;
begin
  select operacao_id into v_op from public.cofre_sistemas where id = p_sistema;
  perform public.cofre_exigir(v_op);
  for r in select * from jsonb_to_recordset(p_lista) as x(colaborador_id bigint, usuario text, senha text, obs text) loop
    if coalesce(r.senha, '') = '' then raise exception 'Escreva a senha.'; end if;
    if r.colaborador_id is not null and not exists (select 1 from public.colaboradores c where c.id = r.colaborador_id and c.situacao <> 'Desligado') then
      raise exception 'Atendente não encontrado.';
    end if;
    insert into public.cofre_acessos (sistema_id, colaborador_id, usuario, senha_cripto, obs_cripto)
    values (p_sistema, r.colaborador_id, nullif(trim(r.usuario), ''), public.cofre_cifrar(r.senha),
            case when coalesce(trim(r.obs), '') <> '' then public.cofre_cifrar(r.obs) end)
    returning id into v_id;
    perform public.cofre_registrar(v_op, v_id, public.cofre_alvo(v_id), 'cadastrou');
    n := n + 1;
  end loop;
  return n;
end $$;

create or replace function public.cofre_editar_acesso(p_acesso bigint, p_colaborador bigint, p_usuario text, p_senha text, p_obs text)
returns void language plpgsql security definer set search_path = '' as $$
declare a public.cofre_acessos; v_op bigint; v_senha boolean; v_pessoa boolean;
begin
  select * into a from public.cofre_acessos where id = p_acesso for update;
  select operacao_id into v_op from public.cofre_sistemas where id = a.sistema_id;
  perform public.cofre_exigir(v_op);
  if coalesce(p_senha, '') = '' then raise exception 'Escreva a senha.'; end if;
  v_senha := extensions.pgp_sym_decrypt(a.senha_cripto, public.cofre_chave()) is distinct from p_senha;
  v_pessoa := a.colaborador_id is distinct from p_colaborador;
  if v_pessoa and p_colaborador is not null and not exists (select 1 from public.colaboradores c where c.id = p_colaborador and c.situacao <> 'Desligado') then
    raise exception 'Atendente não encontrado.';
  end if;
  update public.cofre_acessos set colaborador_id = p_colaborador, usuario = nullif(trim(p_usuario), ''),
    obs_cripto = case when coalesce(trim(p_obs), '') <> '' then public.cofre_cifrar(p_obs) end,
    senha_cripto = case when v_senha then public.cofre_cifrar(p_senha) else senha_cripto end,
    senha_em = case when v_senha then now() else senha_em end
  where id = p_acesso;
  perform public.cofre_registrar(v_op, p_acesso, public.cofre_alvo(p_acesso),
    case when v_senha and v_pessoa then 'trocou a senha e o atendente' when v_senha then 'trocou a senha' when v_pessoa then 'trocou o atendente' else 'alterou os dados' end);
end $$;

create or replace function public.cofre_excluir_acesso(p_acesso bigint)
returns void language plpgsql security definer set search_path = '' as $$
declare v_op bigint; v_alvo text;
begin
  select s.operacao_id into v_op from public.cofre_acessos a join public.cofre_sistemas s on s.id = a.sistema_id where a.id = p_acesso;
  perform public.cofre_exigir(v_op);
  v_alvo := public.cofre_alvo(p_acesso);
  delete from public.cofre_acessos where id = p_acesso;
  perform public.cofre_registrar(v_op, p_acesso, v_alvo, 'excluiu');
end $$;

-- Histórico da operação, ou de um acesso só (p_acesso preenchido)
create or replace function public.cofre_ver_historico(p_operacao bigint, p_acesso bigint default null)
returns table (alvo text, acao text, por text, em timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.cofre_exigir(p_operacao);
  return query
  select h.alvo, h.acao, coalesce(c.nome, h.por), h.em from public.cofre_historico h
  left join lateral (select x.nome from public.colaboradores x where lower(trim(x.email)) = lower(h.por) order by x.id limit 1) c on true
  where h.operacao_id = p_operacao and (p_acesso is null or h.acesso_id = p_acesso)
  order by h.em desc, h.id desc limit 100;
end $$;

-- ---------- 5. Permissões ----------
revoke all on function public.cofre_chave(), public.cofre_cifrar(text), public.cofre_operacoes(), public.cofre_exigir(bigint),
  public.cofre_registrar(bigint, bigint, text, text), public.cofre_alvo(bigint) from public, anon, authenticated;
revoke all on function public.cofre_dados(), public.cofre_revelar(bigint, text), public.cofre_card(bigint), public.cofre_salvar_sistema(bigint, bigint[], text, text),
  public.cofre_excluir_sistema(bigint), public.cofre_novos_acessos(bigint, jsonb), public.cofre_editar_acesso(bigint, bigint, text, text, text),
  public.cofre_excluir_acesso(bigint), public.cofre_ver_historico(bigint, bigint) from public, anon;
grant execute on function public.cofre_dados(), public.cofre_revelar(bigint, text), public.cofre_card(bigint), public.cofre_salvar_sistema(bigint, bigint[], text, text),
  public.cofre_excluir_sistema(bigint), public.cofre_novos_acessos(bigint, jsonb), public.cofre_editar_acesso(bigint, bigint, text, text, text),
  public.cofre_excluir_acesso(bigint), public.cofre_ver_historico(bigint, bigint) to authenticated;

commit;

-- Confere: deve mostrar chave_criada = 1
select count(*) as chave_criada from vault.secrets where name = 'cofre_chave';
