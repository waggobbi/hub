-- =====================================================================
-- Celular dos atendentes, para mandar o card da escala pelo WhatsApp
-- O número fica numa tabela separada do cadastro, porque o cadastro é lido
-- por várias ferramentas e o celular é dado pessoal.
-- Quem vê e altera: o administrador (todos) e supervisor/coordenador com
-- Escalas ou Colaboradores e HC liberado (só as operações do próprio perfil).
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada. Precisa dos scripts 12, 17 e 40.
-- =====================================================================
begin;

create table if not exists public.colab_celulares (
  colaborador_id bigint primary key references public.colaboradores(id) on delete cascade,
  celular        text not null check (celular ~ '^[1-9][0-9]9[0-9]{8}$'),  -- DDD + 9 números, sem o 55
  por            text not null default coalesce(auth.jwt() ->> 'email', 'sistema'),
  em             timestamptz not null default now()
);
alter table public.colab_celulares enable row level security;

-- Operações de quem está usando (supervisor e coordenador ativos). O administrador não passa por aqui.
create or replace function public.celular_operacoes()
returns bigint[] language sql stable security definer set search_path = '' as $$
  select coalesce((
    select public.colab_operacoes(c.cargo, c.operacao_id, c.sup_ops)
    from public.colaboradores c join auth.users u on lower(trim(c.email)) = lower(u.email)
    where u.id = auth.uid() and c.situacao = 'Ativo' and c.cargo in ('Supervisor', 'Coordenador')
      and (public.tem_acesso('escalas') or public.tem_acesso('controle-hc') or public.tem_acesso('colaboradores'))
    order by c.id limit 1), '{}');
$$;

create or replace function public.celular_pode(p_colaborador bigint)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce(public.eh_admin(), false) or exists (
    select 1 from public.colaboradores c
    where c.id = p_colaborador and c.operacao_id = any(public.celular_operacoes()));
$$;

drop policy if exists "usar celulares" on public.colab_celulares;
create policy "usar celulares" on public.colab_celulares
  for all to authenticated
  using (public.celular_pode(colaborador_id))
  with check (public.celular_pode(colaborador_id));

-- Lista para a tela: só as pessoas que quem está usando pode ver, com ou sem celular.
create or replace function public.celulares_lista()
returns table (colaborador_id bigint, celular text)
language sql stable security definer set search_path = '' as $$
  select c.id, t.celular
  from public.colaboradores c left join public.colab_celulares t on t.colaborador_id = c.id
  where coalesce(public.eh_admin(), false) or c.operacao_id = any(public.celular_operacoes())
  order by c.id;
$$;

revoke all on public.colab_celulares from public, anon, authenticated;
grant select, insert, update, delete on public.colab_celulares to authenticated;
revoke all on function public.celular_operacoes(), public.celular_pode(bigint), public.celulares_lista() from public, anon, authenticated;
grant execute on function public.celular_pode(bigint), public.celulares_lista() to authenticated;

commit;

-- Confere: quantos celulares estão cadastrados (0 na primeira vez).
select count(*) as celulares from public.colab_celulares;
