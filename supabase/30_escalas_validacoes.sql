-- =====================================================================
-- Escalas: Pendências (quadro de avisos do administrador)
-- Guarda os avisos que o administrador "validou" mesmo sem correção:
-- eles saem da lista de pendências. Desfazer = apagar a linha.
-- Só o administrador vê e mexe (função eh_admin, script 17).
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada.
-- =====================================================================

create table if not exists public.esc_validacoes (
  chave  text primary key,                 -- identifica o aviso (tipo, pessoa/operação e dia)
  texto  text,                             -- como o aviso aparecia quando foi validado
  por    text not null default coalesce(auth.jwt() ->> 'email', 'sistema'),
  em     timestamptz not null default now()
);
alter table public.esc_validacoes enable row level security;

drop policy if exists "admin vê validações" on public.esc_validacoes;
create policy "admin vê validações" on public.esc_validacoes
  for select to authenticated using (public.eh_admin());
drop policy if exists "admin valida" on public.esc_validacoes;
create policy "admin valida" on public.esc_validacoes
  for insert to authenticated with check (public.eh_admin());
drop policy if exists "admin desfaz validação" on public.esc_validacoes;
create policy "admin desfaz validação" on public.esc_validacoes
  for delete to authenticated using (public.eh_admin());

-- Conferência: deve mostrar a tabela (vazia).
select count(*) as validacoes from public.esc_validacoes;
