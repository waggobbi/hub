-- =====================================================================
-- Grupo de Apoio por operação
-- Antes: quem era do Grupo de Apoio cobria TODAS as operações do cluster.
-- Agora: cada pessoa do apoio tem a lista das operações que ajuda (apoio_ops).
-- Quem já é do apoio começa com todas as operações do cluster marcadas.
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada. Precisa do script 22.
-- =====================================================================

alter table public.colaboradores add column if not exists apoio_ops bigint[] not null default '{}';

-- Quem já está no apoio e ainda não tem a lista: todas as operações do cluster.
select set_config('hub.sem_log', '1', true);
update public.colaboradores c
   set apoio_ops = coalesce((select array_agg(o.id order by o.ordem, o.id) from public.hc_operacoes o where o.cluster = c.apoio_cluster), '{}')
 where c.apoio and c.apoio_cluster is not null and cardinality(c.apoio_ops) = 0;

-- Linha do tempo: registra quando a pessoa entra, sai ou muda as operações do apoio.
create or replace function public.colaboradores_apoio_log()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if coalesce(current_setting('hub.sem_log', true), '') = '1' then return new; end if;
  if (new.apoio, new.apoio_ops) is distinct from (old.apoio, old.apoio_ops) then
    insert into colab_historico (colaborador_id, descricao, por)
    values (new.id,
            case when new.apoio then 'Grupo de Apoio: ' || coalesce((select string_agg(o.nome, ', ' order by o.ordem, o.id)
                                                                      from hc_operacoes o where o.id = any(new.apoio_ops)), 'nenhuma operação')
                 else 'Saiu do Grupo de Apoio' end,
            coalesce(auth.jwt() ->> 'email', 'sistema'));
  end if;
  return new;
end;
$$;

-- Confere
select c.nome, string_agg(o.nome, ', ' order by o.ordem) as operacoes_do_apoio
from public.colaboradores c left join public.hc_operacoes o on o.id = any(c.apoio_ops)
where c.apoio group by c.nome order by c.nome;
