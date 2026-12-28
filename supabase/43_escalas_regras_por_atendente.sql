-- =====================================================================
-- Escalas: regra de horário por atendente no fim de semana
-- "Sempre que estiver escalado no sábado, trabalha em X; no domingo, em Y."
-- Quando o atendente ganha T num sábado ou domingo (de hoje em diante), o banco
-- já coloca a pessoa no horário da regra, no quadro da operação dela.
-- Não mexe em quadro fechado, em quem já tem horário no dia nem em horário ocupado.
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada. Precisa dos scripts 12, 22, 25 e 28.
-- =====================================================================
begin;

create table if not exists public.esc_regras_fds (
  pessoa_id bigint primary key references public.colaboradores(id) on delete cascade,
  sab       bigint references public.esc_horarios_fds(id) on delete set null,
  dom       bigint references public.esc_horarios_fds(id) on delete set null,
  por       text not null default coalesce(auth.jwt() ->> 'email', 'sistema'),
  em        timestamptz not null default now()
);
alter table public.esc_regras_fds enable row level security;
drop policy if exists "usar regras fds" on public.esc_regras_fds;
create policy "usar regras fds" on public.esc_regras_fds
  for all to authenticated
  using (public.tem_acesso('escalas'))
  with check (public.tem_acesso('escalas'));
grant select, insert, update, delete on public.esc_regras_fds to authenticated;

-- Coloca uma pessoa no horário da regra num dia. Devolve true se colocou.
-- O que foi colocado assim fica com atualizado_por = 'regra' até alguém mexer à mão.
create or replace function public.esc_encaixar_regra(p_pessoa bigint, p_dia date)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  v_horario bigint;
  v_op bigint;
begin
  select case extract(dow from p_dia) when 6 then r.sab when 0 then r.dom end, c.operacao_id
    into v_horario, v_op
    from esc_regras_fds r join colaboradores c on c.id = r.pessoa_id
   where r.pessoa_id = p_pessoa and c.situacao is distinct from 'Desligado';
  if v_horario is null or v_op is null then return false; end if;
  if not exists (select 1 from esc_dias where pessoa_id = p_pessoa and dia = p_dia and tipo = 'T') then return false; end if;
  if exists (select 1 from esc_fds_linhas where pessoa_id = p_pessoa and dia = p_dia) then return false; end if;
  if exists (select 1 from esc_fechamentos where tipo = 'fds' and operacao_id = v_op and referencia = esc_inicio_bloco(p_dia)) then return false; end if;
  insert into esc_fds_linhas as l (operacao_id, dia, horario_id, pessoa_id, atualizado_por)
  values (v_op, p_dia, v_horario, p_pessoa, 'regra')
  on conflict (operacao_id, dia, horario_id) do update
    set pessoa_id = excluded.pessoa_id, apoio_fora = '{}', pausa1 = null, almoco = null, pausa2 = null,
        atualizado_por = 'regra', atualizado_em = now()
    where l.pessoa_id is null;   -- horário ocupado: a pessoa fica nos disponíveis
  return found;
end;
$$;
revoke all on function public.esc_encaixar_regra(bigint, date) from public, anon, authenticated;

-- Marcou T: encaixa. Tirou o T: sai do quadro, se foi a regra que colocou e ninguém mexeu depois.
create or replace function public.esc_dias_regra()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  -- Dias que já passaram ficam como foram.
  if tg_op <> 'INSERT' and old.tipo = 'T' and (tg_op = 'DELETE' or new.tipo <> 'T')
     and old.dia >= (now() at time zone 'America/Sao_Paulo')::date then
    delete from esc_fds_linhas l
     where l.pessoa_id = old.pessoa_id and l.dia = old.dia and l.atualizado_por = 'regra'
       and not exists (select 1 from esc_fechamentos f
                        where f.tipo = 'fds' and f.operacao_id = l.operacao_id and f.referencia = esc_inicio_bloco(l.dia));
  end if;
  if tg_op <> 'DELETE' and new.tipo = 'T' and (tg_op = 'INSERT' or old.tipo <> 'T')
     and extract(dow from new.dia) in (0, 6) and new.dia >= (now() at time zone 'America/Sao_Paulo')::date then
    perform esc_encaixar_regra(new.pessoa_id, new.dia);
  end if;
  return null;
end;
$$;
revoke all on function public.esc_dias_regra() from public, anon, authenticated;
drop trigger if exists esc_dias_regra on public.esc_dias;
create trigger esc_dias_regra
  after insert or update or delete on public.esc_dias
  for each row execute function public.esc_dias_regra();

-- Aplica as regras em quem já está com T e ainda sem horário. Devolve quantos lugares preencheu.
create or replace function public.esc_aplicar_regras(p_ini date, p_fim date, p_pessoas bigint[] default null)
returns integer language plpgsql security definer set search_path = public as $$
declare
  r record;
  n integer := 0;
begin
  if not public.tem_acesso('escalas') then raise exception 'Sem acesso às Escalas.'; end if;
  for r in select d.pessoa_id, d.dia from esc_dias d join esc_regras_fds g on g.pessoa_id = d.pessoa_id
            join colaboradores c on c.id = d.pessoa_id
            where d.tipo = 'T' and d.dia between p_ini and p_fim and extract(dow from d.dia) in (0, 6)
              and (p_pessoas is null or d.pessoa_id = any (p_pessoas))
            order by d.dia, c.nome loop
    if esc_encaixar_regra(r.pessoa_id, r.dia) then n := n + 1; end if;
  end loop;
  return n;
end;
$$;
revoke all on function public.esc_aplicar_regras(date, date, bigint[]) from public, anon;
grant execute on function public.esc_aplicar_regras(date, date, bigint[]) to authenticated;

commit;

-- Confere: 1 linha, com o total de atendentes com regra (0 na primeira vez).
select 'atendentes com regra de fim de semana' as item, count(*) from public.esc_regras_fds;
