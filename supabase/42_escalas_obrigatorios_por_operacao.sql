-- =====================================================================
-- Escalas: horários OBRIGATÓRIOS por operação (sábado, domingo e feriado)
-- Antes, "obrigatório" valia para todas as operações e todos os dias
-- (coluna esc_horarios_fds.fixo, que deixa de ser usada pela tela).
-- Agora cada operação tem os seus, separados por sábado, domingo e feriado.
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada. Precisa dos scripts 17, 22 e 24.
-- =====================================================================
begin;

-- Uma linha = "este horário é obrigatório nesta operação, neste tipo de dia".
create table if not exists public.esc_obrigatorios (
  operacao_id bigint not null references public.hc_operacoes(id) on delete cascade,
  horario_id  bigint not null references public.esc_horarios_fds(id) on delete cascade,
  tipo        text   not null check (tipo in ('sab', 'dom', 'feriado')),
  por         text   not null default coalesce(auth.jwt() ->> 'email', 'sistema'),
  em          timestamptz not null default now(),
  primary key (operacao_id, horario_id, tipo)
);
create index if not exists esc_obrigatorios_horario on public.esc_obrigatorios (horario_id);

alter table public.esc_obrigatorios enable row level security;
drop policy if exists "ver obrigatórios" on public.esc_obrigatorios;
create policy "ver obrigatórios" on public.esc_obrigatorios
  for select to authenticated using (public.tem_acesso('escalas'));
-- Só o administrador marca e desmarca.
drop policy if exists "marcar obrigatórios" on public.esc_obrigatorios;
create policy "marcar obrigatórios" on public.esc_obrigatorios
  for insert to authenticated with check (public.eh_admin());
drop policy if exists "desmarcar obrigatórios" on public.esc_obrigatorios;
create policy "desmarcar obrigatórios" on public.esc_obrigatorios
  for delete to authenticated using (public.eh_admin());
grant select, insert, delete on public.esc_obrigatorios to authenticated;

-- Apagar do cadastro um horário que é obrigatório em alguma operação: só o administrador.
create or replace function public.esc_horarios_fds_regras()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    if (old.fixo or exists (select 1 from esc_obrigatorios o where o.horario_id = old.id)) and not public.eh_admin() then
      raise exception 'Só o administrador pode apagar um horário obrigatório.';
    end if;
    return old;
  end if;
  if tg_op = 'INSERT' and new.fixo and not public.eh_admin() then
    raise exception 'Só o administrador pode marcar um horário como obrigatório.';
  end if;
  if tg_op = 'UPDATE' and new.fixo is distinct from old.fixo and not public.eh_admin() then
    raise exception 'Só o administrador pode marcar ou desmarcar um horário como obrigatório.';
  end if;
  return new;
end;
$$;

commit;

-- Confere: deve aparecer 1 linha, com o total de obrigatórios marcados (0 na primeira vez).
select 'horários obrigatórios marcados' as item, count(*) from public.esc_obrigatorios;
