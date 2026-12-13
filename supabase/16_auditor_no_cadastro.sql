-- =====================================================================
-- Auditor marcado no cadastro de Colaboradores
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada.
-- Precisa dos scripts 12 (Colaboradores) e 14 (Auditoria).
--
-- O que este script faz:
--   1. Cria a opção "Auditor" no perfil do colaborador.
--   2. Cria o cargo "Jovem aprendiz" (não conta no HC das operações).
--   3. Quem está marcado como Auditor e tem login no Hub com o MESMO e-mail
--      do perfil ganha acesso à Auditoria de chamadas. Desmarcar, trocar o
--      e-mail ou desligar a pessoa tira o acesso.
-- =====================================================================

begin;

alter table public.colaboradores add column if not exists auditor boolean not null default false;

-- Cargo novo
alter table public.colaboradores drop constraint if exists colaboradores_cargo_check;
alter table public.colaboradores add constraint colaboradores_cargo_check
  check (cargo in ('Atendente', 'Agente digital', 'Backoffice', 'Supervisor', 'Coordenador', 'Analista', 'Jovem aprendiz', 'Outro'));

create or replace function public.colab_conta_hc(c public.colaboradores)
returns boolean language sql immutable as $$
  select c.operacao_id is not null and c.situacao <> 'Desligado' and c.cargo not in ('Supervisor', 'Coordenador', 'Jovem aprendiz');
$$;

-- Dá ou tira o acesso à Auditoria de quem tem login com este e-mail.
create or replace function public.aud_sincronizar_acesso(p_email text)
returns void language plpgsql security definer set search_path = public, auth as $$
declare u uuid;
begin
  if coalesce(trim(p_email), '') = '' then return; end if;
  for u in select id from auth.users where lower(email) = lower(trim(p_email)) loop
    if exists (select 1 from public.colaboradores
               where auditor and situacao <> 'Desligado' and lower(trim(email)) = lower(trim(p_email))) then
      insert into public.acessos (user_id, ferramenta) values (u, 'auditoria') on conflict do nothing;
    else
      delete from public.acessos where user_id = u and ferramenta = 'auditoria';
    end if;
  end loop;
end $$;
revoke all on function public.aud_sincronizar_acesso(text) from public, anon, authenticated;

-- Ao mudar o perfil
create or replace function public.colaboradores_acesso_auditoria()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op in ('UPDATE', 'DELETE') then perform public.aud_sincronizar_acesso(old.email); end if;
  if tg_op in ('INSERT', 'UPDATE') then perform public.aud_sincronizar_acesso(new.email); end if;
  return null;
end $$;
drop trigger if exists colaboradores_acesso_auditoria on public.colaboradores;
create trigger colaboradores_acesso_auditoria
  after insert or update of auditor, email, situacao or delete on public.colaboradores
  for each row execute function public.colaboradores_acesso_auditoria();

-- Ao criar o login depois de marcar o perfil
create or replace function public.usuarios_acesso_auditoria()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform public.aud_sincronizar_acesso(new.email);
  return null;
end $$;
drop trigger if exists usuarios_acesso_auditoria on auth.users;
create trigger usuarios_acesso_auditoria
  after insert or update of email on auth.users
  for each row execute function public.usuarios_acesso_auditoria();

-- Nome de quem auditou (para mostrar "Auditado por" com o nome do cadastro)
create or replace function public.aud_auditores()
returns table (email text, nome text)
language sql stable security definer set search_path = public as $$
  select lower(trim(c.email)), c.nome from colaboradores c
  where c.auditor and coalesce(trim(c.email), '') <> '' and public.tem_acesso('auditoria');
$$;
revoke all on function public.aud_auditores() from public, anon;
grant execute on function public.aud_auditores() to authenticated;

-- Acerta quem já estiver marcado
select public.aud_sincronizar_acesso(email) from public.colaboradores where coalesce(email, '') <> '';

commit;

-- Confere: mostra os auditores e se já têm login liberado.
select c.nome as auditor, c.email,
       case when exists (select 1 from auth.users u join public.acessos a on a.user_id = u.id and a.ferramenta in ('auditoria', '*')
                         where lower(u.email) = lower(trim(c.email))) then 'liberado' else 'falta criar o login com este e-mail' end as situacao
from public.colaboradores c where c.auditor;
