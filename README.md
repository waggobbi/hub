# Hub

Painel pessoal com login (Supabase) publicado no GitHub Pages.

- `index.html`: tela de login e painel. Para adicionar uma ferramenta, inclua um item na lista `FERRAMENTAS`.
- A chave no código é a *publishable* do Supabase, feita para ficar pública. Nunca coloque aqui a chave secret/service_role.
- `config.js`: endereço e chave do Supabase, usados por todas as páginas.
- `ferramentas/`: uma página por ferramenta. Cada ferramenta tem um `id` (ex.: `mapa-sala-07`).
- Acesso por ferramenta: tabela `acessos` no Supabase (uma linha por usuário + ferramenta; `*` = todas). O painel mostra só o que está liberado e as regras do banco (RLS) bloqueiam o resto.
- `supabase/`: scripts SQL para rodar no SQL Editor do Supabase, em ordem.

## Ferramentas

- `mapa-sala-07`: Mapa da sala 07 (SQL 01 e 02).
- `controle-hc`: Colaboradores e HC (SQL 03 e 12): contrato, ativos, vagas em aberto e vagas que falta abrir no RH. Clicar no nome abre o perfil (cargo, operação, supervisor, presencial/home office, situação ativo/afastado/desligado, horários e pausas com conferência das 7h12, linha do tempo). Pessoas ficam na tabela `colaboradores` (nunca apagadas ao desligar); `hc_pessoas` guarda só as vagas. Escalas lê as pessoas daqui. O perfil mostra o histórico de meta (tabela `colab_metas`, SQL 13), gravado pela Apuração de Bônus ao fechar o mês. `ferramentas/colaboradores.html` só redireciona para cá.
- `ns`: NS das operações, lido todo dia dos e-mails "Consolidado <Operação>" por uma tarefa agendada do Claude (SQL 07). `ns-comum.js` tem a lista de operações, metas e cores (usado também pelo Meu Dia e pela Apuração de Bônus). `scripts/ns_enviar.py` confere os números e grava pela função `ns_gravar`, que só aceita o cabeçalho `x-hub-robo` (código guardado no banco e nas configurações do ambiente do Claude, nunca aqui).
- `escalas`: Escalas: folgas do mês por pessoa (pessoas vêm de Colaboradores, operações do Controle de HC), padrão de folga (fixa + sáb/dom alternado), mínimo de folgas do mês (2 × dias ÷ 7, arredonda para cima) com explicação ao passar o mouse e alertas (folgas abaixo do mínimo, semana com menos de 2 folgas, mais de 6 dias seguidos, 4 domingos seguidos). Dias marcados com T (trabalho), F, FR, FE ou BH (banco de horas, não conta como folga); dia em branco = ainda não conferido. SQL 08; o 09 importa as folgas de dez/26 e jan/27 da planilha antiga , o 11 libera o T e importa os dias de trabalho, e o 12 libera o BH. Aba Final de semana e feriados (SQL 22 e 23): quadro por operação com uma lista única de horários para todas as operações (`esc_horarios_fds`; os marcados como obrigatório, horários mínimos para rodar 24h, aparecem sozinhos em todas as operações todos os dias; só o administrador marca obrigatório, SQL 24), 1 pessoa por horário (`esc_fds_linhas`), balões de arrastar com quem tem T no dia; operação tem cluster (SOLUS/TOTVS) e atendente do Grupo de Apoio (`colaboradores.apoio`, `apoio_cluster`) aparece em todas as operações do cluster. Aviso de interjornada (menos de 11h entre jornadas) com ciência obrigatória (folga ou entrar mais tarde) gravada em `esc_interjornada` (só inclui, nunca apaga). Aba Exportar: card individual por atendente (horário, calendário do mês, fins de semana trabalhados) e imagem da escala mensal por operação, nas cores da Estrutura Dinâmica; visualizar, baixar ou .zip dos selecionados.
