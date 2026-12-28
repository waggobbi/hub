// Menu lateral do Hub: fixo à esquerda em todas as páginas, recolhível,
// com as ferramentas agrupadas por assunto (cada grupo abre um submenu).
// Para adicionar uma ferramenta, basta incluir um item em FERRAMENTAS (com o grupo).
// "id" é o nome usado na tabela de acessos do Supabase.
// Onde houver <span data-hub-menu></span> (no topo) aparece o botão que abre o menu no celular.
(function () {
  // Ícones de traço fino (no lugar dos emojis).
  function svg(d) { return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + d + "</svg>"; }
  var I = {
    casa: svg('<path d="M3 10.5 12 3l9 7.5"/><path d="M5 9.5V21h14V9.5"/><path d="M10 21v-6h4v6"/>'),
    mapa: svg('<path d="M9 4 3 6v14l6-2 6 2 6-2V4l-6 2-6-2z"/><path d="M9 4v14M15 6v14"/>'),
    pessoas: svg('<circle cx="9" cy="8" r="3.5"/><path d="M2.5 20c.8-3.5 3.4-5.5 6.5-5.5s5.7 2 6.5 5.5"/><path d="M16 4.6a3.5 3.5 0 0 1 0 6.8M18 14.8c1.8.7 3 2.5 3.5 5.2"/>'),
    grafico: svg('<path d="M3 20h18"/><path d="m4 15 5-5 4 3 7-7"/><path d="M15 6h5v5"/>'),
    calendario: svg('<rect x="3" y="5" width="18" height="16" rx="2"/><path d="M3 10h18M8 3v4M16 3v4"/>'),
    fone: svg('<path d="M4 14v-2a8 8 0 0 1 16 0v2"/><rect x="3" y="14" width="4" height="6" rx="1.5"/><rect x="17" y="14" width="4" height="6" rx="1.5"/>'),
    moedas: svg('<ellipse cx="12" cy="6" rx="7" ry="3"/><path d="M5 6v6c0 1.7 3.1 3 7 3s7-1.3 7-3V6"/><path d="M5 12v6c0 1.7 3.1 3 7 3s7-1.3 7-3v-6"/>'),
    cadeado: svg('<rect x="4" y="11" width="16" height="10" rx="2"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/>'),
    chave: svg('<circle cx="8" cy="15" r="4"/><path d="m11 12 9-9M17 6l3 3M15 8l2 2"/>'),
    menu: svg('<path d="M4 7h16M4 12h16M4 17h10"/>'),
    painel: svg('<rect x="3" y="4" width="18" height="16" rx="2.5"/><path d="M9 4v16"/><path d="m15.5 10-2 2 2 2"/>'),
    sair: svg('<path d="M15 4h3a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2h-3"/><path d="M10 16l-4-4 4-4M6 12h10"/>'),
    seta: svg('<path d="m9 6 6 6-6 6"/>'),
    engrenagem: svg('<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"/>'),
    fechar: svg('<path d="M6 6l12 12M18 6 6 18"/>'),
    singulares: svg('<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>'),
    ajuste: svg('<path d="M4 6h10M18 6h2M4 12h4M12 12h8M4 18h12M20 18h0"/><circle cx="16" cy="6" r="2"/><circle cx="10" cy="12" r="2"/><circle cx="18" cy="18" r="2"/>'),
    linha: svg('<path d="M3 12h18"/><circle cx="7" cy="12" r="2"/><circle cx="14" cy="12" r="2"/><path d="M17 8v8M10 6v3M10 15v3"/>'),
    entregas: svg('<rect x="3" y="5" width="18" height="14" rx="2"/><path d="m3 7 9 6 9-6"/>'),
    escritorio: svg('<rect x="3" y="4" width="18" height="16" rx="2"/><path d="M3 10h18M9 10v10"/><rect x="12" y="13" width="5" height="3" rx=".5"/>'),
    mural: svg('<path d="M4 10v4a1 1 0 0 0 1 1h2l5 4V5L7 9H5a1 1 0 0 0-1 1z"/><path d="M16 8.5a5 5 0 0 1 0 7M18.8 6a8.5 8.5 0 0 1 0 12"/>'),
  };
  // Ordem do menu lateral: por grupo (GRUPOS) e, dentro do grupo, nesta ordem.
  var FERRAMENTAS = [
    { grupo: "Operação", id: "mapa-sala-07", icone: I.mapa, nome: "Mapa da sala 07", descricao: "Quem está em cada PA da sala 7", link: "ferramentas/mapa-sala-07.html" },
    { grupo: "Operação", id: "escritorio-virtual", icone: I.escritorio, nome: "Escritório virtual", descricao: "Planta ao vivo: quem está na mesa, em pausa e onde", link: "ferramentas/escritorio-virtual.html" },
    { grupo: "Operação", id: "pausas", icone: I.linha, nome: "Linha do tempo de pausas", descricao: "Ao vivo: quem está em pausa, almoço e quem estourou", link: "ferramentas/linha-pausas.html" },
    { grupo: "Operação", id: "escalas", icone: I.calendario, nome: "Escalas", descricao: "Folgas do mês, mínimo da lei e alertas", link: "ferramentas/escalas.html" },
    { grupo: "Operação", id: "ajuste-escala", icone: I.ajuste, nome: "Ajuste de escala", descricao: "Pausas do dia a dia e escala ideal pelo volume de chamadas", link: "ferramentas/ajuste-escala.html" },
    { grupo: "Resultados", id: "ns", icone: I.grafico, nome: "NS das operações", descricao: "NS 20s, metas e tudo dos e-mails de consolidado", link: "ferramentas/ns.html" },
    { grupo: "Resultados", id: "singulares", icone: I.singulares, nome: "Singulares", descricao: "Chamadas das singulares por horário, mês a mês", link: "ferramentas/singulares.html" },
    { grupo: "Resultados", id: "entregas-mes", icone: I.entregas, nome: "Entregas do mês", descricao: "Destaque e resumo de cada operação, enviados pelas supervisoras", link: "ferramentas/entregas-mes.html" },
    { grupo: "Resultados", id: "auditoria", icone: I.fone, nome: "Auditoria de chamadas", descricao: "Chamadas curtas na pesquisa: escuta e parecer", link: "ferramentas/auditoria.html" },
    { grupo: "Resultados", id: "apuracao-bonus", icone: I.moedas, nome: "Apuração de Bônus", descricao: "Bônus e metas de atendentes e supervisores", link: "ferramentas/apuracao-bonus.html" },
    { grupo: "Pessoas", id: "controle-hc", icone: I.pessoas, nome: "Colaboradores e HC", descricao: "Pessoas, perfis, headcount e vagas para abrir", link: "ferramentas/controle-hc.html" },
    // Para todos que têm login: não precisa de caixinha de acesso.
    { grupo: "Pessoas", id: "mural", icone: I.mural, nome: "Mural de recados", descricao: "Avisos da coordenação, com \"li e entendi\"", link: "ferramentas/mural.html", todos: true },
    // Só para o administrador (acesso total). Não aparece nas caixinhas de acesso.
    { grupo: "Administração", id: "cofre", icone: I.chave, nome: "Cofre de senhas", descricao: "Sistemas de cada operação e os acessos dos atendentes", link: "ferramentas/cofre.html" },
    { grupo: "Administração", id: "usuarios", icone: I.cadeado, nome: "Usuários e acessos", descricao: "Criar logins e escolher as ferramentas de cada um", link: "ferramentas/usuarios.html", soAdmin: true },
  ];
  // Grupos do menu lateral, na ordem em que aparecem. Cada um abre um submenu.
  var GRUPOS = [
    { nome: "Operação", icone: I.fone },
    { nome: "Resultados", icone: I.grafico },
    { nome: "Pessoas", icone: I.pessoas },
    { nome: "Administração", icone: I.engrenagem },
  ];
  var CHAVE_RECOLHIDO = "hub-menu-recolhido";
  var CHAVE_GRUPOS = "hub-menu-grupos";
  var raiz = document.documentElement;
  // Já marca a página antes de aparecer, para o menu não "pular".
  raiz.classList.add("hub-com-lateral");
  try { if (localStorage.getItem(CHAVE_RECOLHIDO) === "1") raiz.classList.add("hub-recolhido"); } catch (e) {}

  var dentroDeFerramenta = /\/ferramentas\//.test(location.pathname);
  var base = dentroDeFerramenta ? "../" : "";
  var paginaAtual = location.pathname.split("/").pop() || "index.html";

  var css = "" +
    ".hub-senha { border:0; border-radius:16px; background:var(--card); color:var(--txt); padding:1.4rem; width:min(94vw,360px); }" +
    ".hub-senha h2 { margin:0 0 .4rem; font-size:1.1rem; font-weight:600; } .hub-senha p { margin:0 0 .8rem; color:var(--muted); font-size:.85rem; }" +
    ".hub-senha input { width:100%; box-sizing:border-box; padding:.6rem .75rem; border-radius:10px; border:1px solid var(--linha); background:var(--campo, var(--bg)); color:var(--txt); font-size:.95rem; margin-bottom:.5rem; font-family:inherit; }" +
    ".hub-senha .linha { display:flex; gap:.5rem; justify-content:flex-end; margin-top:.6rem; }" +
    ".hub-senha button { cursor:pointer; border-radius:10px; padding:.5rem 1rem; font-family:inherit; font-size:.9rem; border:1px solid var(--linha); background:transparent; color:var(--txt); }" +
    ".hub-senha button.ok { background:var(--botao, var(--acc)); border-color:var(--botao, var(--acc)); color:var(--botao-txt, #fff); font-weight:500; }" +
    ".hub-senha .msg { min-height:1.1em; font-size:.85rem; color:var(--rosa, #f87171); } .hub-senha .msg.bom { color:var(--verde, #16a34a); }" +
    ".hub-ponto { min-width:1.15rem; height:1.15rem; padding:0 .3rem; border-radius:999px; background:var(--topo-destaque, var(--acc)); color:#17181a; font-size:.68rem; font-weight:700; display:inline-flex; align-items:center; justify-content:center; animation:hub-pulso 2.4s ease-in-out infinite; }" +
    "@keyframes hub-pulso { 0%,100% { box-shadow:0 0 0 0 rgba(200,169,106,.55); } 60% { box-shadow:0 0 0 6px rgba(200,169,106,0); } }" +
    ".hub-recados-faixa { display:flex; gap:1rem; align-items:center; background:var(--card); border:1px solid var(--borda, var(--linha)); border-radius:14px; box-shadow:var(--sombra), inset 3px 0 0 var(--acc); padding:.8rem 1.1rem; margin-bottom:1rem; }" +
    ".hub-recados-faixa .ic { flex:none; color:var(--acc); display:flex; } .hub-recados-faixa .ic svg { width:1.4rem; height:1.4rem; }" +
    ".hub-recados-faixa .tx { flex:1; min-width:0; font-size:.9rem; } .hub-recados-faixa .tx b { font-weight:600; }" +
    ".hub-recados-faixa .tx span { display:block; color:var(--muted); font-size:.82rem; white-space:nowrap; overflow:hidden; text-overflow:ellipsis; }" +
    ".hub-recados-faixa a { flex:none; color:var(--txt); text-decoration:none; font-size:.85rem; font-weight:500; border:1px solid var(--linha); border-radius:10px; padding:.4rem .9rem; transition:border-color .18s ease, color .18s ease; }" +
    ".hub-recados-faixa a:hover { border-color:var(--acc); color:var(--acc); }" +
    ".hub-recado-dlg { border:0; border-radius:16px; background:var(--card); color:var(--txt); padding:1.6rem 1.6rem 1.3rem; width:min(94vw,520px); }" +
    ".hub-recado-dlg .rot { font-size:.7rem; letter-spacing:.16em; text-transform:uppercase; color:var(--acc); font-weight:600; display:flex; align-items:center; gap:.45rem; }" +
    ".hub-recado-dlg .rot svg { width:1rem; height:1rem; }" +
    ".hub-recado-dlg h2 { margin:.6rem 0 .3rem; font-size:1.3rem; font-weight:500; letter-spacing:-.01em; }" +
    ".hub-recado-dlg .meta { color:var(--muted); font-size:.8rem; margin:0 0 1rem; }" +
    ".hub-recado-dlg .corpo { white-space:pre-wrap; line-height:1.6; font-size:.95rem; max-height:50vh; overflow-y:auto; }" +
    ".hub-recado-dlg .linha { display:flex; gap:.5rem; justify-content:flex-end; margin-top:1.4rem; }" +
    ".hub-recado-dlg button { cursor:pointer; border-radius:10px; padding:.55rem 1.1rem; font-family:inherit; font-size:.9rem; border:1px solid var(--linha); background:transparent; color:var(--txt); }" +
    ".hub-recado-dlg button.ok { background:var(--botao, var(--acc)); border-color:var(--botao, var(--acc)); color:var(--botao-txt, #fff); font-weight:500; }" +
    "@media (prefers-reduced-motion: reduce) { .hub-ponto { animation:none; } }";


  // ---------- Menu lateral (fixo à esquerda, recolhível, grupos com submenus) ----------
  var cssLateral = `
html.hub-com-lateral { --hl-w:16.5rem; }
html.hub-com-lateral.hub-recolhido { --hl-w:4.6rem; }
html.hub-com-lateral body { padding-left:var(--hl-w); transition:padding-left .28s cubic-bezier(.2,.7,.2,1); }
html:not(.hub-com-lateral) .hub-lateral { display:none; }
.hub-lateral { position:fixed; top:0; left:0; bottom:0; width:var(--hl-w, 16.5rem); z-index:40; display:flex; flex-direction:column;
  background:var(--topo-bg); color:var(--topo-muted); border-right:1px solid var(--topo-borda); box-sizing:border-box;
  transition:width .28s cubic-bezier(.2,.7,.2,1), transform .28s cubic-bezier(.2,.7,.2,1); font-family:inherit; }
.hub-lateral * { box-sizing:border-box; }
.hl-topo { display:flex; align-items:center; gap:.5rem; padding:1.05rem .9rem 1rem 1.1rem; min-height:4.4rem; }
.hl-marca { display:flex; align-items:center; gap:.75rem; color:var(--topo-txt) !important; text-decoration:none; min-width:0; flex:1; }
.hl-w { flex:none; width:2.3rem; height:2.3rem; border-radius:10px; display:flex; align-items:center; justify-content:center;
  background:var(--topo-destaque); color:#17181a; font-weight:700; font-size:1.05rem; letter-spacing:-.02em; }
.hl-nome { min-width:0; line-height:1.15; white-space:nowrap; }
.hl-nome b { display:block; font-weight:600; font-size:.95rem; letter-spacing:.22em; text-transform:uppercase; }
.hl-nome small { display:block; font-size:.66rem; letter-spacing:.14em; text-transform:uppercase; color:var(--topo-muted); margin-top:.2rem; }
.hl-btn { all:unset; box-sizing:border-box; cursor:pointer; flex:none; width:2.1rem; height:2.1rem; border-radius:9px; display:flex; align-items:center; justify-content:center;
  color:var(--topo-muted); transition:color .18s ease, background-color .18s ease, transform .28s ease; }
.hl-btn:hover { color:var(--topo-txt); background:rgba(255,255,255,.07); }
.hl-btn:focus-visible, .hl-item:focus-visible, .hl-sub a:focus-visible { outline:2px solid var(--topo-destaque); outline-offset:-2px; }
.hl-btn svg { width:1.15rem; height:1.15rem; }
.hl-fechar { display:none; }
.hl-nav { flex:1; overflow-y:auto; overflow-x:hidden; padding:.4rem .7rem 1rem; display:flex; flex-direction:column; gap:.15rem; scrollbar-width:thin; scrollbar-color:var(--topo-borda) transparent; }
.hl-item { all:unset; box-sizing:border-box; cursor:pointer; position:relative; display:flex; align-items:center; gap:.8rem; width:100%; padding:.62rem .75rem; border-radius:10px;
  color:var(--topo-muted) !important; text-decoration:none; font-size:.9rem; font-weight:500; white-space:nowrap; transition:background-color .18s ease, color .18s ease; }
.hl-item svg { flex:none; width:1.2rem; height:1.2rem; }
.hl-item > span { flex:1; min-width:0; overflow:hidden; text-overflow:ellipsis; }
.hl-item:hover { color:var(--topo-txt) !important; background:rgba(255,255,255,.06); }
.hl-item.atual { background:var(--topo-destaque); color:#17181a !important; font-weight:600; }
.hl-grupo.tem-atual > .hl-item { color:var(--topo-txt) !important; }
.hl-grupo.tem-atual > .hl-item svg:first-child { color:var(--topo-destaque); }
.hl-seta { flex:none; display:flex; transition:transform .25s ease; opacity:.7; }
.hl-seta svg { width:.95rem; height:.95rem; }
.hl-grupo.aberto > .hl-item .hl-seta { transform:rotate(90deg); }
.hl-sub { display:grid; grid-template-rows:0fr; transition:grid-template-rows .28s cubic-bezier(.2,.7,.2,1); }
.hl-grupo.aberto > .hl-sub { grid-template-rows:1fr; }
.hl-sub-in { overflow:hidden; min-height:0; }
.hl-sub-lista { margin:.1rem 0 .35rem 1.35rem; padding-left:.75rem; border-left:1px solid var(--topo-borda); display:flex; flex-direction:column; gap:.1rem; }
.hl-sub-tit { display:none; }
.hl-sub a { display:flex; align-items:center; gap:.5rem; padding:.48rem .7rem; border-radius:8px; color:var(--topo-muted) !important; text-decoration:none; font-size:.85rem; white-space:nowrap;
  transition:background-color .18s ease, color .18s ease; }
.hl-sub a span { flex:1; min-width:0; overflow:hidden; text-overflow:ellipsis; }
.hl-sub a:hover { color:var(--topo-txt) !important; background:rgba(255,255,255,.06); }
.hl-sub a.atual { background:var(--topo-destaque); color:#17181a !important; font-weight:600; }
.hl-novos { flex:none; font-style:normal; font-size:.66rem; font-weight:700; color:#17181a; background:var(--topo-destaque); border-radius:999px; padding:.05rem .45rem; }
.hl-sub a.atual .hl-novos { background:#17181a; color:var(--topo-destaque); }
.hl-ponto { position:absolute; top:.45rem; left:1.75rem; width:.5rem; height:.5rem; border-radius:50%; background:var(--topo-destaque); box-shadow:0 0 0 2px var(--topo-bg); }
.hl-pe { padding:.6rem .7rem 4.2rem; border-top:1px solid var(--topo-borda); display:flex; flex-direction:column; gap:.1rem; }
.hl-pe .hl-item { font-size:.82rem; padding:.5rem .75rem; }
.hl-pe .hl-item svg { width:1.05rem; height:1.05rem; }
.hl-veu { display:none; }
.hl-pe[hidden] { display:none; }

/* Recolhido: só os ícones; o submenu abre ao lado */
html.hub-recolhido .hub-lateral .hl-topo { flex-direction:column; padding:.9rem .5rem .6rem; gap:.6rem; min-height:0; }
html.hub-recolhido .hub-lateral .hl-marca { flex:none; }
html.hub-recolhido .hub-lateral :is(.hl-nome, .hl-item > span, .hl-seta) { display:none; }
html.hub-recolhido .hub-lateral .hl-recolher { transform:rotate(180deg); }
html.hub-recolhido .hub-lateral .hl-nav { overflow:visible; padding:.4rem .6rem 1rem; }
html.hub-recolhido .hub-lateral .hl-item { justify-content:center; padding:.68rem 0; }
html.hub-recolhido .hub-lateral .hl-grupo { position:relative; }
html.hub-recolhido .hub-lateral .hl-sub { position:absolute; left:calc(100% + .55rem); top:-.3rem; display:block; min-width:15rem; z-index:5;
  background:var(--topo-bg); border:1px solid var(--topo-borda); border-radius:12px; box-shadow:var(--sombra-alta); padding:.45rem;
  opacity:0; visibility:hidden; transform:translateX(-6px); transition:opacity .16s ease, transform .16s ease, visibility 0s linear .16s; }
html.hub-recolhido .hub-lateral .hl-sub::before { content:""; position:absolute; left:-.7rem; top:0; bottom:0; width:.7rem; }
html.hub-recolhido .hub-lateral .hl-grupo:is(:hover, :focus-within, .voando) > .hl-sub { opacity:1; visibility:visible; transform:none; transition:opacity .16s ease, transform .16s ease; }
html.hub-recolhido .hub-lateral .hl-sub-in { overflow:visible; }
html.hub-recolhido .hub-lateral .hl-sub-tit { display:block; padding:.4rem .7rem .45rem; font-size:.66rem; letter-spacing:.16em; text-transform:uppercase; color:var(--topo-destaque); font-weight:600; }
html.hub-recolhido .hub-lateral .hl-sub-lista { margin:0; padding:0; border:0; }
html.hub-recolhido .hub-lateral .hl-ponto { left:auto; right:.55rem; top:.4rem; }
html.hub-recolhido .hub-lateral .hl-pe { padding-left:.6rem; padding-right:.6rem; }

/* Seletor de aparência dentro do menu, embaixo */
@media (min-width:901px) {
  html.hub-com-lateral #botao-tema { left:.95rem; bottom:1rem; z-index:45; background:transparent; border-color:var(--topo-borda); box-shadow:none; }
  html.hub-com-lateral #botao-tema:is(:hover, .aberto, :focus-within) { background:var(--topo-bg); box-shadow:var(--sombra-alta); }
  html.hub-com-lateral #botao-tema button { color:var(--topo-muted); }
  html.hub-com-lateral #botao-tema button:is(:hover, .on) { color:var(--topo-txt); }
  html.hub-com-lateral #botao-tema button:hover, html.hub-com-lateral #botao-tema:is(:hover, .aberto, :focus-within) button.on { background:rgba(255,255,255,.08); }
  html.hub-com-lateral.hub-recolhido #botao-tema { left:.85rem; }
  [data-hub-menu], .hub-menu-btn { display:none !important; }
}

/* Botão do menu no topo: só no celular */
.hub-titulo { display:flex; align-items:center; gap:1rem; flex-wrap:wrap; }
.hub-menu-btn { cursor:pointer; position:relative; display:inline-flex; align-items:center; justify-content:center; background:transparent; color:var(--topo-txt, var(--txt));
  border:1px solid var(--topo-borda, var(--linha)); border-radius:10px; width:2.5rem; height:2.4rem; padding:0; font-family:inherit; }
.hub-menu-btn svg { width:1.15rem; height:1.15rem; }
.hub-menu-btn .hub-ponto { position:absolute; top:-.45rem; right:-.5rem; }
html:not(.hub-com-lateral) .hub-menu-btn { display:none; }

/* Celular e telas estreitas: o menu entra por cima da página */
@media (max-width:900px) {
  html.hub-com-lateral body { padding-left:0; }
  .hub-lateral { width:min(86vw, 17rem) !important; transform:translateX(-102%); box-shadow:none; }
  html.hub-lateral-aberta .hub-lateral { transform:none; box-shadow:var(--sombra-alta); }
  html.hub-com-lateral .hl-veu { display:block; position:fixed; inset:0; z-index:39; background:var(--veu, rgba(0,0,0,.4)); opacity:0; pointer-events:none; transition:opacity .25s ease; }
  html.hub-lateral-aberta .hl-veu { opacity:1; pointer-events:auto; }
  .hl-recolher { display:none; } .hl-fechar { display:flex; }
  .hl-pe { padding-bottom:1rem; }
  /* No celular o recolhido não vale: sempre aberto quando aparece */
  html.hub-recolhido .hub-lateral .hl-topo { flex-direction:row; padding:1.05rem .9rem 1rem 1.1rem; }
  html.hub-recolhido .hub-lateral :is(.hl-nome, .hl-item > span) { display:block; }
  html.hub-recolhido .hub-lateral .hl-seta { display:flex; }
  html.hub-recolhido .hub-lateral .hl-nav { overflow-y:auto; padding:.4rem .7rem 1rem; }
  html.hub-recolhido .hub-lateral .hl-item { justify-content:flex-start; padding:.62rem .75rem; }
  html.hub-recolhido .hub-lateral .hl-sub { position:static; display:grid; min-width:0; background:none; border:0; box-shadow:none; padding:0; opacity:1; visibility:visible; transform:none; }
  html.hub-recolhido .hub-lateral .hl-sub-in { overflow:hidden; }
  html.hub-recolhido .hub-lateral .hl-sub-tit { display:none; }
  html.hub-recolhido .hub-lateral .hl-sub-lista { margin:.1rem 0 .35rem 1.35rem; padding-left:.75rem; border-left:1px solid var(--topo-borda); }
  html.hub-recolhido .hub-lateral .hl-ponto { left:1.75rem; right:auto; top:.45rem; }
}

/* Modo ED: azul da empresa com o rosa no item aberto */
html[data-marca="ed"] .hub-lateral { background:#27245c; border-right-color:#27245c; }
html[data-marca="ed"] .hl-w { background:#d60b7b; color:#fff; }
html[data-marca="ed"] :is(.hl-item.atual, .hl-sub a.atual) { background:#d60b7b; color:#fff !important; box-shadow:inset 0 0 0 1px rgba(255,255,255,.55); }
html[data-marca="ed"] .hl-grupo.tem-atual > .hl-item svg:first-child { color:#f9a8d4; }
html[data-marca="ed"] :is(.hl-novos, .hl-ponto) { background:#d60b7b; color:#fff; }
html[data-marca="ed"] .hl-sub a.atual .hl-novos { background:#fff; color:#d60b7b; }
html[data-marca="ed"].hub-recolhido .hub-lateral .hl-sub { background:#27245c; }
html[data-marca="ed"].hub-recolhido .hub-lateral .hl-sub-tit { color:#f9a8d4; }

@media (prefers-reduced-motion: reduce) { .hub-lateral, .hl-sub, .hl-seta, html.hub-com-lateral body { transition:none !important; } }
@media print { .hub-lateral, .hl-veu, .hub-menu-btn { display:none !important; } html.hub-com-lateral body { padding-left:0 !important; } }
`;
  var estilo = document.createElement("style");
  estilo.textContent = css + cssLateral;
  document.head.appendChild(estilo);

  var liberadas = null; // guardado depois da 1ª consulta

  async function ferramentasLiberadas() {
    if (liberadas) return liberadas;
    if (typeof sb === "undefined") return FERRAMENTAS.filter(function (f) { return !f.soAdmin; });
    try {
      var r = await sb.from("acessos").select("ferramenta");
      if (r.error) return FERRAMENTAS.filter(function (f) { return !f.soAdmin; }); // tabela ainda não criada
      var ids = r.data.map(function (a) { return a.ferramenta; });
      liberadas = ids.indexOf("*") >= 0 ? FERRAMENTAS : FERRAMENTAS.filter(function (f) { return f.todos || (!f.soAdmin && ids.indexOf(f.id) >= 0); });
      return liberadas;
    } catch (e) { return FERRAMENTAS.filter(function (f) { return !f.soAdmin; }); }
  }

  function ehAtual(link) {
    var alvo = link.split("/").pop() || "index.html";
    return alvo === paginaAtual;
  }
  function gruposAbertos() {
    try { return JSON.parse(localStorage.getItem(CHAVE_GRUPOS) || "null"); } catch (e) { return null; }
  }
  function guardarGrupos(lateral) {
    var abertos = [].map.call(lateral.querySelectorAll(".hl-grupo.aberto"), function (g) { return g.getAttribute("data-grupo"); });
    try { localStorage.setItem(CHAVE_GRUPOS, JSON.stringify(abertos)); } catch (e) {}
  }

  async function preencher(nav) {
    var lista = await ferramentasLiberadas();
    var lateral = nav.closest(".hub-lateral");
    var abertos = gruposAbertos();
    nav.innerHTML = "";
    var inicio = document.createElement("a");
    inicio.className = "hl-item" + (dentroDeFerramenta ? "" : " atual");
    inicio.href = dentroDeFerramenta ? "../" : "./";
    inicio.title = "Meu Dia";
    inicio.innerHTML = I.casa + "<span>Meu Dia</span>";
    nav.append(inicio);
    GRUPOS.forEach(function (g) {
      var itens = lista.filter(function (f) { return f.grupo === g.nome; });
      if (!itens.length) return;
      var temAtual = itens.some(function (f) { return ehAtual(f.link); });
      var aberto = temAtual || (abertos ? abertos.indexOf(g.nome) >= 0 : true);
      var caixa = document.createElement("div");
      caixa.className = "hl-grupo" + (aberto ? " aberto" : "") + (temAtual ? " tem-atual" : "");
      caixa.setAttribute("data-grupo", g.nome);
      var tit = document.createElement("button");
      tit.type = "button"; tit.className = "hl-item"; tit.title = g.nome;
      tit.setAttribute("aria-expanded", aberto ? "true" : "false");
      tit.innerHTML = g.icone + "<span></span>" + '<i class="hl-seta">' + I.seta + "</i>";
      tit.querySelector("span").textContent = g.nome;
      var sub = document.createElement("div"); sub.className = "hl-sub";
      var dentro = document.createElement("div"); dentro.className = "hl-sub-in";
      var cab = document.createElement("div"); cab.className = "hl-sub-tit"; cab.textContent = g.nome;
      var ul = document.createElement("div"); ul.className = "hl-sub-lista";
      itens.forEach(function (f) {
        var a = document.createElement("a");
        a.href = base + f.link;
        a.title = f.descricao;
        if (ehAtual(f.link)) { a.className = "atual"; a.setAttribute("aria-current", "page"); }
        var t = document.createElement("span"); t.textContent = f.nome; a.append(t);
        if (f.id === "mural" && naoLidos.length) {
          var n = document.createElement("em"); n.className = "hl-novos"; n.textContent = naoLidos.length + (naoLidos.length > 1 ? " novos" : " novo");
          a.append(n);
          var p = document.createElement("i"); p.className = "hl-ponto"; tit.append(p);
        }
        ul.append(a);
      });
      dentro.append(cab, ul); sub.append(dentro); caixa.append(tit, sub);
      tit.addEventListener("click", function (e) {
        e.stopPropagation();
        if (raiz.classList.contains("hub-recolhido") && window.matchMedia("(min-width:901px)").matches) {
          // Recolhido: o submenu abre ao lado (toque ou clique).
          var ia = !caixa.classList.contains("voando");
          lateral.querySelectorAll(".hl-grupo.voando").forEach(function (x) { x.classList.remove("voando"); });
          caixa.classList.toggle("voando", ia);
          return;
        }
        var abre = !caixa.classList.contains("aberto");
        caixa.classList.toggle("aberto", abre);
        tit.setAttribute("aria-expanded", abre ? "true" : "false");
        guardarGrupos(lateral);
      });
      nav.append(caixa);
    });
    if (!lista.length) {
      var p = document.createElement("p"); p.className = "hl-item"; p.style.cursor = "default"; p.textContent = "Nenhuma ferramenta liberada ainda.";
      nav.append(p);
    }
  }

  // Cada pessoa pode trocar a própria senha (ex.: a senha provisória que recebeu).
  var dlgSenha = null;
  function abrirTrocaSenha() {
    fecharCelular();
    if (!dlgSenha) {
      dlgSenha = document.createElement("dialog");
      dlgSenha.className = "hub-senha";
      dlgSenha.innerHTML = '<form method="dialog"><h2>Trocar minha senha</h2><p>Mínimo de 6 caracteres.</p>' +
        '<input type="password" name="s1" placeholder="Nova senha" autocomplete="new-password" minlength="6" required>' +
        '<input type="password" name="s2" placeholder="Repita a nova senha" autocomplete="new-password" minlength="6" required>' +
        '<div class="msg"></div><div class="linha"><button type="button" value="x">Fechar</button><button class="ok" type="submit">Salvar</button></div></form>';
      document.body.append(dlgSenha);
      var f = dlgSenha.querySelector("form"), msg = dlgSenha.querySelector(".msg");
      dlgSenha.querySelector("button[value=x]").addEventListener("click", function () { dlgSenha.close(); });
      f.addEventListener("submit", async function (e) {
        e.preventDefault();
        msg.className = "msg"; msg.textContent = "";
        if (f.s1.value !== f.s2.value) { msg.textContent = "As duas senhas não estão iguais."; return; }
        var r = await sb.auth.updateUser({ password: f.s1.value });
        if (r.error) { msg.textContent = /different|same/i.test(r.error.message) ? "A nova senha precisa ser diferente da atual." : "Não deu certo: " + r.error.message; return; }
        msg.className = "msg bom"; msg.textContent = "Senha trocada!";
        f.reset();
        setTimeout(function () { dlgSenha.close(); }, 1200);
      });
    }
    dlgSenha.querySelector(".msg").textContent = "";
    dlgSenha.showModal();
  }

  // ---------- Mural de recados: aviso de recados não lidos em todas as páginas ----------
  var naoLidos = [];
  var esc = function (x) { return String(x == null ? "" : x).replace(/[&<>"']/g, function (c) { return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]; }); };
  function marcarBotao(btn) {
    var p = btn.querySelector(".hub-ponto");
    if (!naoLidos.length) { if (p) p.remove(); btn.removeAttribute("title"); return; }
    if (!p) { p = document.createElement("span"); p.className = "hub-ponto"; btn.append(p); }
    p.textContent = naoLidos.length;
    btn.title = naoLidos.length + (naoLidos.length > 1 ? " recados novos no mural" : " recado novo no mural");
  }
  function desenharAvisos() {
    document.querySelectorAll(".hub-menu-btn").forEach(marcarBotao);
    document.querySelectorAll(".hl-nav").forEach(preencher);
    document.querySelectorAll("[data-hub-recados]").forEach(function (lugar) {
      if (!naoLidos.length) { lugar.innerHTML = ""; return; }
      var tit = naoLidos.slice(0, 3).map(function (r) { return r.titulo; }).join(" · ");
      lugar.innerHTML = '<div class="hub-recados-faixa"><span class="ic">' + I.mural + '</span><div class="tx"><b>' +
        (naoLidos.length > 1 ? naoLidos.length + " recados novos" : "1 recado novo") + ' no mural</b><span>' + esc(tit) + '</span></div>' +
        '<a href="' + base + 'ferramentas/mural.html">Ler</a></div>';
    });
  }
  var dlgRecado = null;
  function abrirImportante() {
    if (/mural\.html$/.test(location.pathname)) return; // no mural a pessoa já está lendo
    var vistos = [];
    try { vistos = JSON.parse(sessionStorage.getItem("hub-recados-vistos") || "[]"); } catch (e) {}
    var r = naoLidos.find(function (x) { return x.importante && vistos.indexOf(x.id) < 0; });
    if (!r) return;
    vistos.push(r.id);
    try { sessionStorage.setItem("hub-recados-vistos", JSON.stringify(vistos)); } catch (e) {}
    if (!dlgRecado) { dlgRecado = document.createElement("dialog"); dlgRecado.className = "hub-recado-dlg"; document.body.append(dlgRecado); }
    var quando = new Date(r.criado_em).toLocaleDateString("pt-BR", { day: "2-digit", month: "2-digit" });
    dlgRecado.innerHTML = '<div class="rot">' + I.mural + 'Recado importante</div><h2>' + esc(r.titulo) + '</h2>' +
      '<p class="meta">Publicado em ' + quando + '</p><div class="corpo">' + esc(r.texto) + '</div>' +
      '<div class="linha"><button type="button" class="depois">Ler depois</button><button type="button" class="ok">Li e entendi</button></div>';
    dlgRecado.querySelector(".depois").onclick = function () { dlgRecado.close(); };
    dlgRecado.querySelector(".ok").onclick = async function () {
      this.disabled = true;
      var res = await sb.from("recados_leituras").insert({ recado_id: r.id });
      if (!res.error || /duplicate/i.test(res.error.message)) {
        naoLidos = naoLidos.filter(function (x) { return x.id !== r.id; });
        desenharAvisos();
      }
      dlgRecado.close();
      setTimeout(abrirImportante, 400);
    };
    dlgRecado.showModal();
  }
  async function verificarRecados() {
    if (typeof sb === "undefined") return;
    try {
      var s = await sb.auth.getSession();
      var eu = s.data.session && s.data.session.user;
      if (!eu) { naoLidos = []; desenharAvisos(); return; }
      var res = await Promise.all([
        sb.from("recados").select("id,titulo,texto,importante,fixado,criado_por,criado_em").order("criado_em", { ascending: false }),
        sb.from("recados_leituras").select("recado_id").eq("user_id", eu.id),
      ]);
      if (res[0].error || res[1].error) return; // mural ainda não criado no banco
      var lidos = res[1].data.map(function (l) { return l.recado_id; });
      naoLidos = res[0].data.filter(function (r) { return r.criado_por !== eu.id && lidos.indexOf(r.id) < 0; });
      desenharAvisos();
      abrirImportante();
    } catch (e) {}
  }

  // ---------- Montagem do menu lateral ----------
  var lateral = null;
  function abrirCelular(sim) {
    raiz.classList.toggle("hub-lateral-aberta", !!sim);
    document.querySelectorAll(".hub-menu-btn").forEach(function (b) { b.setAttribute("aria-expanded", sim ? "true" : "false"); });
  }
  function fecharCelular() { abrirCelular(false); }

  function recolher(sim) {
    raiz.classList.toggle("hub-recolhido", sim);
    try { localStorage.setItem(CHAVE_RECOLHIDO, sim ? "1" : "0"); } catch (e) {}
    var b = lateral && lateral.querySelector(".hl-recolher");
    if (b) { b.title = sim ? "Abrir menu" : "Recolher menu"; b.setAttribute("aria-label", b.title); }
    if (lateral) lateral.querySelectorAll(".hl-grupo.voando").forEach(function (x) { x.classList.remove("voando"); });
  }

  async function sair() {
    var botaoDaPagina = document.getElementById("sair");
    fecharCelular();
    if (botaoDaPagina && !dentroDeFerramenta) { botaoDaPagina.click(); return; }
    try { if (typeof sb !== "undefined") await sb.auth.signOut(); } catch (e) {}
    location.href = base || "./";
  }

  function criarLateral() {
    lateral = document.createElement("aside");
    lateral.className = "hub-lateral";
    lateral.setAttribute("aria-label", "Menu do Hub");
    lateral.innerHTML =
      '<div class="hl-topo">' +
        '<a class="hl-marca" href="' + (dentroDeFerramenta ? "../" : "./") + '" title="Meu Dia"><span class="hl-w">W</span><span class="hl-nome"><b>Hub</b><small>Wagner Gobbi</small></span></a>' +
        '<button type="button" class="hl-btn hl-recolher">' + I.painel + '</button>' +
        '<button type="button" class="hl-btn hl-fechar" title="Fechar menu" aria-label="Fechar menu">' + I.fechar + '</button>' +
      '</div>' +
      '<nav class="hl-nav" aria-label="Ferramentas"></nav>' +
      '<div class="hl-pe">' +
        '<button type="button" class="hl-item hl-senha" title="Trocar minha senha">' + I.chave + '<span>Trocar minha senha</span></button>' +
        '<button type="button" class="hl-item hl-sair" title="Sair">' + I.sair + '<span>Sair</span></button>' +
      '</div>';
    var veu = document.createElement("div");
    veu.className = "hl-veu";
    veu.addEventListener("click", fecharCelular);
    document.body.prepend(lateral);
    lateral.after(veu);

    lateral.querySelector(".hl-recolher").addEventListener("click", function () { recolher(!raiz.classList.contains("hub-recolhido")); });
    lateral.querySelector(".hl-fechar").addEventListener("click", fecharCelular);
    lateral.querySelector(".hl-senha").addEventListener("click", abrirTrocaSenha);
    lateral.querySelector(".hl-sair").addEventListener("click", sair);
    if (typeof sb === "undefined") lateral.querySelector(".hl-pe").hidden = true;
    recolher(raiz.classList.contains("hub-recolhido"));
    document.addEventListener("click", function (e) {
      if (!e.target.closest(".hl-grupo")) lateral.querySelectorAll(".hl-grupo.voando").forEach(function (x) { x.classList.remove("voando"); });
    });
    document.addEventListener("keydown", function (e) {
      if (e.key !== "Escape") return;
      fecharCelular();
      lateral.querySelectorAll(".hl-grupo.voando").forEach(function (x) { x.classList.remove("voando"); });
    });
    // No celular, escolher uma ferramenta fecha o menu.
    lateral.addEventListener("click", function (e) { if (e.target.closest("a")) fecharCelular(); });
    preencher(lateral.querySelector(".hl-nav"));
  }

  // Na página inicial o menu só aparece depois do login.
  function acompanharLogin() {
    var login = document.getElementById("login");
    function ver() { raiz.classList.toggle("hub-com-lateral", !(login && !login.classList.contains("hidden"))); if (login && !login.classList.contains("hidden")) fecharCelular(); }
    ver();
    if (login) new MutationObserver(ver).observe(login, { attributes: true, attributeFilter: ["class"] });
  }

  // No topo de cada página fica só um botão (aparece no celular) que abre o menu lateral.
  function montar(lugar) {
    var btn = document.createElement("button");
    btn.type = "button";
    btn.className = "hub-menu-btn";
    btn.setAttribute("aria-label", "Abrir menu");
    btn.setAttribute("aria-expanded", "false");
    btn.innerHTML = I.menu;
    if (naoLidos.length) marcarBotao(btn);
    btn.addEventListener("click", function (e) { e.stopPropagation(); abrirCelular(true); });
    lugar.replaceWith(btn);
  }

  function iniciar() {
    criarLateral();
    acompanharLogin();
    document.querySelectorAll("[data-hub-menu]").forEach(montar);
    verificarRecados();
  }
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", iniciar);
  else iniciar();

  // Usado pela página inicial depois do login/troca de usuário.
  window.HubMenu = {
    ferramentas: FERRAMENTAS,
    recarregar: function () {
      liberadas = null;
      document.querySelectorAll(".hl-nav").forEach(preencher);
      verificarRecados();
    },
    // O mural chama isto depois de "Li e entendi", para tirar o aviso na hora.
    recados: verificarRecados,
  };
})();

// App instalável: registra o service worker (vale para todas as páginas que usam o menu).
if ("serviceWorker" in navigator && window.isSecureContext) {
  window.addEventListener("load", function () {
    navigator.serviceWorker.register("/sw.js").catch(function () {});
  });
}
