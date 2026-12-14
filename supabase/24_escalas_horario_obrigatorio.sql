-- =====================================================================
-- Escalas: horário OBRIGATÓRIO (antes chamado de "fixo")
-- Qualquer usuário das Escalas pode criar horários de fim de semana.
-- Só o administrador (acesso total) pode marcar ou desmarcar um horário como
-- obrigatório, e só ele pode apagar um horário obrigatório.
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada. Precisa dos scripts 17 e 23.
-- =====================================================================

create or replace function public.esc_horarios_fds_regras()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    if old.fixo and not public.eh_admin() then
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

drop trigger if exists esc_horarios_fds_regras on public.esc_horarios_fds;
create trigger esc_horarios_fds_regras
  before insert or update or delete on public.esc_horarios_fds
  for each row execute function public.esc_horarios_fds_regras();

-- A tela pergunta se quem está usando é administrador (para mostrar a caixa "Obrigatório").
grant execute on function public.eh_admin() to authenticated;

-- Confere
select to_char(entrada, 'HH24:MI') || ' às ' || to_char(saida, 'HH24:MI') as horario,
       case when fixo then 'obrigatório' else '' end as tipo
from public.esc_horarios_fds order by entrada;
