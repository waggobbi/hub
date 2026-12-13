-- =====================================================================
-- Usuários e acessos: criar logins e marcar ferramentas dentro do Hub
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada.
-- Precisa dos scripts 01 (acessos), 12 (Colaboradores) e 16 (Auditor).
--
-- O que este script faz:
--   1. Só quem tem acesso total ('*', o administrador) pode usar a tela
--      "Usuários e acessos".
--   2. Lista os logins do Hub com as ferramentas de cada um e o colaborador
--      ligado (pelo mesmo e-mail do perfil).
--   3. Grava as caixinhas de ferramentas marcadas para cada pessoa.
--      A caixinha "Auditoria" também marca/desmarca a opção Auditor no
--      perfil do colaborador, para as duas coisas ficarem iguais.
--
-- Criar, trocar senha, bloquear e excluir login ficam na função
-- "hub-usuarios" (Edge Function), porque só o servidor pode fazer isso.
-- =====================================================================

begin;

-- Quem está usando é administrador?
create or replace function public.eh_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.acessos where user_id = auth.uid() and ferramenta = '*');
$$;
revoke all on function public.eh_admin() from public, anon;
grant execute on function public.eh_admin() to authenticated;

-- Lista de logins (só administrador)
drop function if exists public.usuarios_listar();
create or replace function public.usuarios_listar()
returns table (
  id uuid, email text, criado_em timestamptz, ultimo_acesso timestamptz,
  bloqueado boolean, ferramentas text[], colaborador_id bigint, colaborador_nome text, colaborador_cargo text
)
language plpgsql stable security definer set search_path = public, auth as $$
begin
  if not public.eh_admin() then raise exception 'Só o administrador pode ver os usuários.'; end if;
  return query
  select u.id, u.email::text, u.created_at, u.last_sign_in_at,
         coalesce(u.banned_until > now(), false),
         coalesce((select array_agg(a.ferramenta order by a.ferramenta) from public.acessos a where a.user_id = u.id), '{}'),
         c.id, c.nome, c.cargo
  from auth.users u
  left join lateral (
    select c.id, c.nome, c.cargo from public.colaboradores c
    where lower(trim(c.email)) = lower(u.email)
    order by (c.situacao = 'Desligado'), c.id limit 1
  ) c on true
  order by coalesce(c.nome, u.email);
end $$;
revoke all on function public.usuarios_listar() from public, anon;
grant execute on function public.usuarios_listar() to authenticated;

-- Grava as ferramentas de um login (só administrador)
create or replace function public.usuarios_definir_acessos(p_user uuid, p_ferramentas text[])
returns void language plpgsql security definer set search_path = public, auth as $$
declare
  v_email text;
  v_lista text[] := coalesce(p_ferramentas, '{}');
  v_auditor boolean;
begin
  if not public.eh_admin() then raise exception 'Só o administrador pode mudar acessos.'; end if;
  if p_user = auth.uid() and not ('*' = any(v_lista)) then
    raise exception 'Você não pode tirar o seu próprio acesso total.';
  end if;
  select email into v_email from auth.users where id = p_user;
  if v_email is null then raise exception 'Login não encontrado.'; end if;

  delete from public.acessos where user_id = p_user and not (ferramenta = any(v_lista));
  insert into public.acessos (user_id, ferramenta)
  select p_user, f from unnest(v_lista) f where coalesce(trim(f), '') <> ''
  on conflict do nothing;

  -- Mantém a opção "Auditor" do perfil igual à caixinha da Auditoria.
  -- (O gatilho do script 16 confere e acerta o acesso de novo.)
  v_auditor := 'auditoria' = any(v_lista);
  update public.colaboradores set auditor = v_auditor
  where lower(trim(email)) = lower(v_email) and situacao <> 'Desligado' and auditor is distinct from v_auditor;
end $$;
revoke all on function public.usuarios_definir_acessos(uuid, text[]) from public, anon;
grant execute on function public.usuarios_definir_acessos(uuid, text[]) to authenticated;

-- Liga um login a um colaborador: grava o e-mail do login no perfil (só administrador)
create or replace function public.usuarios_ligar_colaborador(p_user uuid, p_colaborador bigint)
returns void language plpgsql security definer set search_path = public, auth as $$
declare v_email text;
begin
  if not public.eh_admin() then raise exception 'Só o administrador pode fazer isso.'; end if;
  select email into v_email from auth.users where id = p_user;
  if v_email is null then raise exception 'Login não encontrado.'; end if;
  -- tira o e-mail de quem estava ligado antes
  update public.colaboradores set email = null
  where lower(trim(email)) = lower(v_email) and id is distinct from p_colaborador;
  if p_colaborador is not null then
    update public.colaboradores set email = lower(v_email) where id = p_colaborador;
  end if;
end $$;
revoke all on function public.usuarios_ligar_colaborador(uuid, bigint) from public, anon;
grant execute on function public.usuarios_ligar_colaborador(uuid, bigint) to authenticated;

commit;

-- Confere: deve mostrar o seu e-mail com ferramentas = {*}
select u.email, array_agg(a.ferramenta order by a.ferramenta) as ferramentas
from auth.users u join public.acessos a on a.user_id = u.id
group by u.email order by 1;
