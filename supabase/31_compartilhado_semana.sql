-- =====================================================================
-- Compartilhado de segunda a sexta
-- Alguns colaboradores (ex.: noturno e madrugada) atendem várias operações
-- ao mesmo tempo durante a semana. Não são os mesmos do Grupo de Apoio do
-- fim de semana, então a marcação é separada: semana_ops = operações que a
-- pessoa atende de segunda a sexta (vazio = só a própria operação).
-- Rodar uma vez no Supabase: SQL Editor > New query > colar tudo > Run.
-- Pode ser rodado de novo sem estragar nada. Precisa do script 27.
-- =====================================================================

alter table public.colaboradores add column if not exists semana_ops bigint[] not null default '{}';

-- Linha do tempo: registra as mudanças do Grupo de Apoio (fim de semana) e do compartilhado de segunda a sexta.
create or replace function public.colaboradores_apoio_log()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  quem text := coalesce(auth.jwt() ->> 'email', 'sistema');
  nomes text;
begin
  if coalesce(current_setting('hub.sem_log', true), '') = '1' then return new; end if;
  if (new.apoio, new.apoio_ops) is distinct from (old.apoio, old.apoio_ops) then
    insert into colab_historico (colaborador_id, descricao, por)
    values (new.id,
            case when new.apoio then 'Grupo de Apoio: ' || coalesce((select string_agg(o.nome, ', ' order by o.ordem, o.id)
                                                                      from hc_operacoes o where o.id = any(new.apoio_ops)), 'nenhuma operação')
                 else 'Saiu do Grupo de Apoio' end,
            quem);
  end if;
  if new.semana_ops is distinct from old.semana_ops then
    select string_agg(o.nome, ', ' order by o.ordem, o.id) into nomes from hc_operacoes o where o.id = any(new.semana_ops);
    insert into colab_historico (colaborador_id, descricao, por)
    values (new.id, case when cardinality(new.semana_ops) > 0 then 'Compartilhado de segunda a sexta: ' || coalesce(nomes, '')
                         else 'Deixou de ser compartilhado de segunda a sexta' end, quem);
  end if;
  return new;
end;
$$;

-- Conferência: deve mostrar a coluna nova.
select column_name, data_type, column_default from information_schema.columns
 where table_schema = 'public' and table_name = 'colaboradores' and column_name = 'semana_ops';
