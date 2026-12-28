-- =====================================================================
-- Meu Dia: atendentes novos em desenvolvimento (quadro de acompanhamento)
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada. Não apaga nenhum dado.
-- Não tem ligação com Colaboradores e HC: o nome é digitado no quadro.
-- Cada usuário vê e mexe SOMENTE nos próprios dados.
-- =====================================================================
begin;

-- Quem está sendo acompanhado. concluido_em preenchido = já atende sozinho.
create table if not exists public.md_novos (
  id           bigint generated always as identity primary key,
  user_id      uuid not null default auth.uid() references auth.users(id) on delete cascade,
  nome         text not null,
  operacao     text not null default '',
  inicio       date not null default (now() at time zone 'America/Sao_Paulo')::date,
  etapa        text not null default 'treinamento' check (etapa in ('treinamento','escuta','apoio')),
  rever_em     date,
  concluido_em timestamptz,
  criado_em    timestamptz not null default now(),
  unique (id, user_id)
);

-- Observações e mudanças de etapa, com data.
create table if not exists public.md_novos_obs (
  id        bigint generated always as identity primary key,
  novo_id   bigint not null,
  user_id   uuid not null default auth.uid() references auth.users(id) on delete cascade,
  tipo      text not null default 'obs' check (tipo in ('obs','etapa')),
  texto     text not null,
  criado_em timestamptz not null default now(),
  -- a observação só pode ser de um atendente do mesmo usuário
  foreign key (novo_id, user_id) references public.md_novos (id, user_id) on delete cascade
);

do $$
declare t text;
begin
  foreach t in array array['md_novos','md_novos_obs'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists "só o dono" on public.%I', t);
    execute format('create policy "só o dono" on public.%I for all to authenticated
                    using (user_id = auth.uid()) with check (user_id = auth.uid())', t);
    execute format('revoke all on public.%I from public, anon', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
  end loop;
end $$;

create index if not exists md_novos_user     on public.md_novos (user_id, concluido_em);
create index if not exists md_novos_obs_novo on public.md_novos_obs (novo_id, criado_em);

commit;

-- Confere: deve aparecer 0 na primeira vez.
select count(*) as atendentes_em_acompanhamento from public.md_novos;
