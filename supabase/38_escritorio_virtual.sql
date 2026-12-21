-- =====================================================================
-- Escritório virtual (ferramenta "escritorio-virtual")
-- JÁ APLICADO no Supabase em 20/12/2026 (migrations ev_escritorio_virtual_base,
-- ev_escritorio_hub e ev_arte_admin). Fica aqui como registro, como os outros
-- scripts. Só cria tabelas novas com prefixo ev_; não altera tabelas existentes
-- (só insere linhas em "acessos" para as contas do escritório).
--
-- Dados iniciais feitos à parte: siglas e cores das operações (ev_operacoes),
-- áreas por supervisora (ev_areas), as 12 pausas do Intelix (ev_pausas),
-- coordenador e supervisoras em ev_usuarios e uma linha de ev_presenca por
-- colaborador ativo.
-- =====================================================================

-- ---------- 1. Tabelas ----------
create table if not exists public.ev_operacoes (
  operacao_id bigint primary key references public.hc_operacoes(id) on delete cascade,
  sigla text not null,
  cor text not null default '#64748b',
  supervisor_id bigint references public.colaboradores(id) on delete set null,
  ver_coordenacao boolean not null default false,   -- atendente vê toda a coordenação
  ordem int not null default 0
);
create table if not exists public.ev_areas (            -- uma área demarcada por supervisora
  supervisor_id bigint primary key references public.colaboradores(id) on delete cascade,
  cor text not null,
  zona int not null unique                              -- 0..3 na planta
);
create table if not exists public.ev_pausas (
  id bigint generated always as identity primary key,
  nome text not null unique,
  destino text not null,                                -- cafe, refeitorio, banheiro, feedback, treinamento, ti, mesa
  icone text,
  limite_min int,
  ordem int not null default 0
);
create table if not exists public.ev_usuarios (
  user_id uuid primary key references auth.users(id) on delete cascade,
  colaborador_id bigint unique references public.colaboradores(id) on delete cascade,
  papel text not null check (papel in ('atendente','supervisora','coordenador'))
);
create table if not exists public.ev_presenca (
  colaborador_id bigint primary key references public.colaboradores(id) on delete cascade,
  status text not null default 'Offline',
  desde timestamptz not null default now(),
  atualizado_por text
);
create table if not exists public.ev_bonecos (
  colaborador_id bigint primary key references public.colaboradores(id) on delete cascade,
  corpo int not null default 1 check (corpo between 1 and 7),
  cabelo int not null default 1 check (cabelo between 1 and 26),
  cor_cabelo int not null default 1 check (cor_cabelo between 1 and 7)
);
create table if not exists public.ev_avisos (
  id bigint generated always as identity primary key,
  operacao_id bigint not null references public.hc_operacoes(id) on delete cascade,
  tipo text not null check (tipo in ('aviso','destaque')),
  texto text not null check (length(texto) <= 500),
  autor text not null,
  criado_em timestamptz not null default now()
);
create table if not exists public.ev_mensagens (
  id bigint generated always as identity primary key,
  de_colaborador bigint references public.colaboradores(id) on delete set null,
  de_user uuid not null default auth.uid(),
  para_colaborador bigint references public.colaboradores(id) on delete cascade,
  tipo text not null check (tipo in ('ajuda','pausa','chat')),
  texto text not null check (length(texto) <= 1000),
  criado_em timestamptz not null default now(),
  lido_em timestamptz
);
create index if not exists ev_mensagens_para_colaborador_criado_em_idx on public.ev_mensagens (para_colaborador, criado_em desc);
-- Imagens (LimeZu/Comshadow): a licença não deixa publicar os arquivos, por isso
-- ficam aqui (base64) e só quem entrou no escritório lê. Nunca pôr no repositório.
create table if not exists public.ev_arte (
  nome  text primary key,
  mime  text not null default 'image/png',
  dados text not null,
  atualizado_em timestamptz not null default now()
);

-- ---------- 2. Quem sou eu e o que posso ver ----------
create or replace function public.ev_papel() returns text language sql stable security definer set search_path=public as
$$ select papel from ev_usuarios where user_id = auth.uid() and tem_acesso('escritorio-virtual') $$;
create or replace function public.ev_eu() returns bigint language sql stable security definer set search_path=public as
$$ select colaborador_id from ev_usuarios where user_id = auth.uid() and tem_acesso('escritorio-virtual') $$;
create or replace function public.ev_sup_de(c bigint) returns bigint language sql stable security definer set search_path=public as
$$ select coalesce(o.supervisor_id, x.supervisor_id) from colaboradores x left join ev_operacoes o on o.operacao_id = x.operacao_id where x.id = c $$;
create or replace function public.ev_pode_gerir(c bigint) returns boolean language sql stable security definer set search_path=public as
$$ select ev_papel() = 'coordenador' or (ev_papel() = 'supervisora' and ev_sup_de(c) = ev_eu()) $$;
create or replace function public.ev_pode_ver(c bigint) returns boolean language sql stable security definer set search_path=public as
$$ select case ev_papel()
    when 'coordenador' then true
    when 'supervisora' then true
    when 'atendente' then c = ev_eu()
      or (select x.operacao_id from colaboradores x where x.id = c) = (select x.operacao_id from colaboradores x where x.id = ev_eu())
      or coalesce((select o.ver_coordenacao from colaboradores x join ev_operacoes o on o.operacao_id = x.operacao_id where x.id = ev_eu()), false)
    else false end $$;
create or replace function public.ev_pode_publicar(op bigint) returns boolean language sql stable security definer set search_path=public as
$$ select ev_papel() = 'coordenador' or (ev_papel() = 'supervisora' and (select supervisor_id from ev_operacoes where operacao_id = op) = ev_eu()) $$;

-- Pessoas do escritório (só o necessário, sem dados sensíveis do cadastro)
create or replace function public.ev_pessoas()
returns table (id bigint, nome text, cargo text, operacao_id bigint, supervisor_id bigint, papel text)
language sql stable security definer set search_path=public as
$$ select c.id, c.nome, c.cargo, c.operacao_id, ev_sup_de(c.id), coalesce(u.papel, case when c.cargo = 'Supervisor' then 'supervisora' else 'atendente' end)
   from colaboradores c left join ev_usuarios u on u.colaborador_id = c.id
   where ev_papel() is not null and c.situacao = 'Ativo' and ev_pode_ver(c.id)
   order by c.nome $$;

-- Planta (supervisoras e áreas), destaque das Entregas do mês, recados do Mural
-- e criação das contas dos atendentes pelo login do Intelix (só administrador).
create or replace function public.ev_mapa()
returns table (supervisor_id bigint, nome text, cor text, zona int, coordenador text)
language sql stable security definer set search_path = public as $$
  select a.supervisor_id, c.nome, a.cor, a.zona,
         coalesce((select x.nome from ev_usuarios u join colaboradores x on x.id = u.colaborador_id
                   where u.papel = 'coordenador' limit 1), 'Wagner')
  from ev_areas a join colaboradores c on c.id = a.supervisor_id
  where public.ev_papel() is not null
  order by a.zona;
$$;
create or replace function public.ev_destaques()
returns table (operacao_id bigint, mes date, nome text, texto text, autor text, criado_em timestamptz)
language sql stable security definer set search_path = public as $$
  select distinct on (i.operacao_id) i.operacao_id, i.mes, i.destaque_nome, i.texto, i.autor, i.criado_em
  from ent_indicacoes i
  where public.ev_papel() is not null and i.tipo = 'destaque'
    and i.mes >= (date_trunc('month', now() at time zone 'America/Sao_Paulo') - interval '1 month')::date
  order by i.operacao_id, i.mes desc, i.versao desc;
$$;
create or replace function public.ev_recados()
returns table (id bigint, titulo text, texto text, para_tipo text, para_valores text[], autor text, criado_em timestamptz, fixado boolean)
language sql stable security definer set search_path = public as $$
  select r.id, r.titulo, r.texto, r.para_tipo, r.para_valores, r.autor, r.criado_em, r.fixado
  from recados r
  left join colaboradores me on me.id = public.ev_eu()
  where public.ev_papel() is not null
    and (r.expira_em is null or r.expira_em >= public.hoje_br())
    and (r.para_tipo = 'todos'
      or (r.para_tipo = 'operacao' and (public.ev_papel() in ('coordenador','supervisora') or me.operacao_id::text = any(r.para_valores)))
      or (r.para_tipo = 'cargo' and (public.ev_papel() = 'coordenador' or me.cargo = any(r.para_valores))))
  order by r.fixado desc, r.criado_em desc
  limit 60;
$$;
create or replace function public.ev_criar_contas_atendentes()
returns table (login text, nome text, criado boolean)
language plpgsql security definer set search_path = public, auth, extensions as $$
declare r record; v_id uuid; v_email text;
begin
  if not public.eh_admin() then raise exception 'Só o administrador pode criar as contas.'; end if;
  for r in
    select c.id, c.nome, lower(trim(c.login_intelix)) lg
    from colaboradores c
    where c.situacao = 'Ativo' and coalesce(trim(c.login_intelix), '') <> ''
      and coalesce(c.cargo, '') <> 'Supervisor'
      and not exists (select 1 from ev_usuarios u where u.colaborador_id = c.id)
    order by c.nome
  loop
    v_email := r.lg || '@intelix.invalid';
    select u.id into v_id from auth.users u where u.email = v_email;
    if v_id is null then
      v_id := gen_random_uuid();
      insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
                              raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
                              confirmation_token, recovery_token, email_change_token_new, email_change)
      values ('00000000-0000-0000-0000-000000000000', v_id, 'authenticated', 'authenticated', v_email,
              crypt('ev-' || r.lg || '-intelix', gen_salt('bf')), now(),
              '{"provider":"email","providers":["email"]}'::jsonb,
              jsonb_build_object('nome', r.nome, 'escritorio', true), now(), now(), '', '', '', '');
      insert into auth.identities (id, user_id, provider_id, provider, identity_data, last_sign_in_at, created_at, updated_at)
      values (gen_random_uuid(), v_id, v_id::text, 'email',
              jsonb_build_object('sub', v_id::text, 'email', v_email, 'email_verified', true), now(), now(), now());
    end if;
    insert into ev_usuarios (user_id, colaborador_id, papel) values (v_id, r.id, 'atendente')
      on conflict (user_id) do nothing;
    insert into acessos (user_id, ferramenta) select v_id, 'escritorio-virtual'
      where not exists (select 1 from acessos a where a.user_id = v_id and a.ferramenta = 'escritorio-virtual');
    login := r.lg; nome := r.nome; criado := true; return next;
  end loop;
end $$;

-- ---------- 3. Segurança (RLS) ----------
alter table public.ev_operacoes enable row level security;
alter table public.ev_areas enable row level security;
alter table public.ev_pausas enable row level security;
alter table public.ev_usuarios enable row level security;
alter table public.ev_presenca enable row level security;
alter table public.ev_bonecos enable row level security;
alter table public.ev_avisos enable row level security;
alter table public.ev_mensagens enable row level security;
alter table public.ev_arte enable row level security;

-- Configurações: todos do escritório leem, só o coordenador altera
drop policy if exists ev_ops_ler on public.ev_operacoes;
create policy ev_ops_ler on public.ev_operacoes for select to authenticated using (ev_papel() is not null);
drop policy if exists ev_ops_gravar on public.ev_operacoes;
create policy ev_ops_gravar on public.ev_operacoes for all to authenticated using (ev_papel() = 'coordenador') with check (ev_papel() = 'coordenador');
drop policy if exists ev_areas_ler on public.ev_areas;
create policy ev_areas_ler on public.ev_areas for select to authenticated using (ev_papel() is not null);
drop policy if exists ev_areas_gravar on public.ev_areas;
create policy ev_areas_gravar on public.ev_areas for all to authenticated using (ev_papel() = 'coordenador') with check (ev_papel() = 'coordenador');
drop policy if exists ev_pausas_ler on public.ev_pausas;
create policy ev_pausas_ler on public.ev_pausas for select to authenticated using (ev_papel() is not null);
drop policy if exists ev_pausas_gravar on public.ev_pausas;
create policy ev_pausas_gravar on public.ev_pausas for all to authenticated using (ev_papel() = 'coordenador') with check (ev_papel() = 'coordenador');
drop policy if exists ev_usuarios_ler on public.ev_usuarios;
create policy ev_usuarios_ler on public.ev_usuarios for select to authenticated using (user_id = auth.uid() or ev_papel() = 'coordenador');
drop policy if exists ev_usuarios_gravar on public.ev_usuarios;
create policy ev_usuarios_gravar on public.ev_usuarios for all to authenticated using (ev_papel() = 'coordenador') with check (ev_papel() = 'coordenador');

-- Presença: vê conforme a visibilidade; muda a própria, a supervisora muda a da equipe, o coordenador muda todas
drop policy if exists ev_pres_ler on public.ev_presenca;
create policy ev_pres_ler on public.ev_presenca for select to authenticated using (ev_pode_ver(colaborador_id));
drop policy if exists ev_pres_inserir on public.ev_presenca;
create policy ev_pres_inserir on public.ev_presenca for insert to authenticated with check (colaborador_id = ev_eu() or ev_pode_gerir(colaborador_id));
drop policy if exists ev_pres_alterar on public.ev_presenca;
create policy ev_pres_alterar on public.ev_presenca for update to authenticated using (colaborador_id = ev_eu() or ev_pode_gerir(colaborador_id)) with check (colaborador_id = ev_eu() or ev_pode_gerir(colaborador_id));

-- Bonecos: todos veem, cada um muda o seu
drop policy if exists ev_bon_ler on public.ev_bonecos;
create policy ev_bon_ler on public.ev_bonecos for select to authenticated using (ev_papel() is not null);
drop policy if exists ev_bon_gravar on public.ev_bonecos;
create policy ev_bon_gravar on public.ev_bonecos for insert to authenticated with check (colaborador_id = ev_eu());
drop policy if exists ev_bon_alterar on public.ev_bonecos;
create policy ev_bon_alterar on public.ev_bonecos for update to authenticated using (colaborador_id = ev_eu()) with check (colaborador_id = ev_eu());

-- Avisos: todos do escritório leem; supervisora da operação e coordenador publicam e removem
drop policy if exists ev_av_ler on public.ev_avisos;
create policy ev_av_ler on public.ev_avisos for select to authenticated using (ev_papel() is not null);
drop policy if exists ev_av_inserir on public.ev_avisos;
create policy ev_av_inserir on public.ev_avisos for insert to authenticated with check (ev_pode_publicar(operacao_id));
drop policy if exists ev_av_apagar on public.ev_avisos;
create policy ev_av_apagar on public.ev_avisos for delete to authenticated using (ev_pode_publicar(operacao_id));

-- Mensagens: envia em nome próprio; lê o que mandou ou recebeu; coordenador lê tudo
drop policy if exists ev_msg_ler on public.ev_mensagens;
create policy ev_msg_ler on public.ev_mensagens for select to authenticated using (de_user = auth.uid() or para_colaborador = ev_eu() or ev_papel() = 'coordenador');
drop policy if exists ev_msg_enviar on public.ev_mensagens;
create policy ev_msg_enviar on public.ev_mensagens for insert to authenticated with check (ev_papel() is not null and de_user = auth.uid() and (de_colaborador is null or de_colaborador = ev_eu()) and (tipo <> 'pausa' or ev_pode_gerir(para_colaborador)));
drop policy if exists ev_msg_ler_marcar on public.ev_mensagens;
create policy ev_msg_ler_marcar on public.ev_mensagens for update to authenticated using (para_colaborador = ev_eu()) with check (para_colaborador = ev_eu());

-- Imagens: quem entrou no escritório lê; só o administrador envia (botão "Enviar imagens")
drop policy if exists ev_arte_ler on public.ev_arte;
create policy ev_arte_ler on public.ev_arte for select to authenticated using (ev_papel() is not null);
drop policy if exists ev_arte_gravar on public.ev_arte;
create policy ev_arte_gravar on public.ev_arte for all to authenticated using (eh_admin()) with check (eh_admin());
revoke all on public.ev_arte from anon, public;
grant select, insert, update on public.ev_arte to authenticated;

-- Funções só para quem fez login
revoke all on function public.ev_papel(), public.ev_eu(), public.ev_sup_de(bigint), public.ev_pode_gerir(bigint), public.ev_pode_ver(bigint),
  public.ev_pode_publicar(bigint), public.ev_pessoas(), public.ev_mapa(), public.ev_destaques(), public.ev_recados(), public.ev_criar_contas_atendentes() from public, anon;
grant execute on function public.ev_papel(), public.ev_eu(), public.ev_sup_de(bigint), public.ev_pode_gerir(bigint), public.ev_pode_ver(bigint),
  public.ev_pode_publicar(bigint), public.ev_pessoas(), public.ev_mapa(), public.ev_destaques(), public.ev_recados(), public.ev_criar_contas_atendentes() to authenticated;

-- ---------- 4. Tempo real ----------
-- (rodar só uma vez; dá erro se a tabela já estiver na publicação)
-- alter publication supabase_realtime add table public.ev_presenca, public.ev_mensagens, public.ev_avisos, public.ev_bonecos;

-- ---------- 5. Contas dos atendentes (rodar logado como administrador) ----------
-- select * from public.ev_criar_contas_atendentes();

-- ---------- 6. Chat por operação (migration ev_chat_operacao, 21/12) ----------
-- Cada operação tem seu chat: atendentes da operação, a supervisora dela e a coordenação.
create table if not exists public.ev_chat (
  id bigint generated always as identity primary key,
  operacao_id bigint not null references public.hc_operacoes(id) on delete cascade,
  de_colaborador bigint references public.colaboradores(id) on delete set null,
  de_user uuid not null default auth.uid(),
  autor text not null,
  texto text not null check (length(texto) between 1 and 1000),
  criado_em timestamptz not null default now()
);
create index if not exists ev_chat_op_criado on public.ev_chat (operacao_id, criado_em desc);
create or replace function public.ev_no_chat(op bigint) returns boolean
language sql stable security definer set search_path = public as $$
  select case public.ev_papel()
    when 'coordenador' then true
    when 'supervisora' then (select supervisor_id from ev_operacoes where operacao_id = op) = public.ev_eu()
    when 'atendente' then (select operacao_id from colaboradores where id = public.ev_eu()) = op
    else false end;
$$;
revoke all on function public.ev_no_chat(bigint) from public, anon;
grant execute on function public.ev_no_chat(bigint) to authenticated;
alter table public.ev_chat enable row level security;
drop policy if exists ev_chat_ler on public.ev_chat;
create policy ev_chat_ler on public.ev_chat for select to authenticated using (public.ev_no_chat(operacao_id));
drop policy if exists ev_chat_enviar on public.ev_chat;
create policy ev_chat_enviar on public.ev_chat for insert to authenticated
  with check (public.ev_no_chat(operacao_id) and de_user = auth.uid() and (de_colaborador is null or de_colaborador = public.ev_eu()));
drop policy if exists ev_chat_apagar on public.ev_chat;
create policy ev_chat_apagar on public.ev_chat for delete to authenticated
  using (de_user = auth.uid() or public.ev_papel() = 'coordenador' or (public.ev_papel() = 'supervisora' and public.ev_no_chat(operacao_id)));
revoke all on public.ev_chat from anon, public;
grant select, insert, delete on public.ev_chat to authenticated;
-- alter publication supabase_realtime add table public.ev_chat;  (já feito)
