// Menu "☰ Ferramentas" do Hub: o mesmo em todas as páginas.
// Para adicionar uma ferramenta, basta incluir um item em FERRAMENTAS.
// "id" é o nome usado na tabela de acessos do Supabase.
// Em cada página, o menu aparece onde houver <span data-hub-menu></span>.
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
    singulares: svg('<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>'),
    ajuste: svg('<path d="M4 6h10M18 6h2M4 12h4M12 12h8M4 18h12M20 18h0"/><circle cx="16" cy="6" r="2"/><circle cx="10" cy="12" r="2"/><circle cx="18" cy="18" r="2"/>'),
    linha: svg('<path d="M3 12h18"/><circle cx="7" cy="12" r="2"/><circle cx="14" cy="12" r="2"/><path d="M17 8v8M10 6v3M10 15v3"/>'),
    mural: svg('<path d="M4 10v4a1 1 0 0 0 1 1h2l5 4V5L7 9H5a1 1 0 0 0-1 1z"/><path d="M16 8.5a5 5 0 0 1 0 7M18.8 6a8.5 8.5 0 0 1 0 12"/>'),
  };
  var FERRAMENTAS = [
    { id: "mapa-sala-07", icone: I.mapa, nome: "Mapa da sala 07", descricao: "Quem está em cada PA da sala 7", link: "ferramentas/mapa-sala-07.html" },
    { id: "controle-hc", icone: I.pessoas, nome: "Colaboradores e HC", descricao: "Pessoas, perfis, headcount e vagas para abrir", link: "ferramentas/controle-hc.html" },
    { id: "ns", icone: I.grafico, nome: "NS das operações", descricao: "NS 20s, metas e tudo dos e-mails de consolidado", link: "ferramentas/ns.html" },
    { id: "escalas", icone: I.calendario, nome: "Escalas", descricao: "Folgas do mês, mínimo da lei e alertas", link: "ferramentas/escalas.html" },
    { id: "ajuste-escala", icone: I.ajuste, nome: "Ajuste de escala", descricao: "Pausas do dia a dia e escala ideal pelo volume de chamadas", link: "ferramentas/ajuste-escala.html" },
    { id: "pausas", icone: I.linha, nome: "Linha do tempo de pausas", descricao: "Ao vivo: quem está em pausa, almoço e quem estourou", link: "ferramentas/linha-pausas.html" },
    { id: "auditoria", icone: I.fone, nome: "Auditoria de chamadas", descricao: "Chamadas curtas na pesquisa: escuta e parecer", link: "ferramentas/auditoria.html" },
    { id: "singulares", icone: I.singulares, nome: "Singulares", descricao: "Chamadas das singulares por horário, mês a mês", link: "ferramentas/singulares.html" },
    { id: "apuracao-bonus", icone: I.moedas, nome: "Apuração de Bônus", descricao: "Bônus e metas de atendentes e supervisores", link: "ferramentas/apuracao-bonus.html" },
    // Para todos que têm login: não precisa de caixinha de acesso.
    { id: "mural", icone: I.mural, nome: "Mural de recados", descricao: "Avisos da coordenação, com \"li e entendi\"", link: "ferramentas/mural.html", todos: true },
    // Só para o administrador (acesso total). Não aparece nas caixinhas de acesso.
    { id: "usuarios", icone: I.cadeado, nome: "Usuários e acessos", descricao: "Criar logins e escolher as ferramentas de cada um", link: "ferramentas/usuarios.html", soAdmin: true },
  ];

  var dentroDeFerramenta = /\/ferramentas\//.test(location.pathname);
  var base = dentroDeFerramenta ? "../" : "";
  var paginaAtual = location.pathname.split("/").pop() || "index.html";

  var css = "" +
    ".hub-titulo { display:flex; align-items:center; gap:1.1rem; flex-wrap:wrap; }" +
    ".hub-menu-caixa { position:relative; display:inline-flex; }" +
    ".hub-menu-btn { cursor:pointer; display:inline-flex; align-items:center; gap:.5rem; background:transparent; color:var(--topo-txt, var(--txt)); border:1px solid var(--topo-borda, var(--linha)); border-radius:10px; padding:.45rem .85rem; font-size:.85rem; font-weight:500; font-family:inherit; white-space:nowrap; transition:border-color .18s ease, color .18s ease; }" +
    ".hub-menu-btn svg { width:1.05rem; height:1.05rem; }" +
    ".hub-menu-btn:hover, .hub-menu-btn[aria-expanded='true'] { border-color:var(--topo-destaque, var(--acc)); color:var(--topo-destaque, var(--acc)); }" +
    ".hub-menu { position:absolute; top:calc(100% + .5rem); left:0; z-index:50; background:var(--card); color:var(--txt); border:1px solid var(--borda, var(--linha)); border-radius:14px; padding:.45rem; min-width:300px; box-shadow:var(--sombra-alta, 0 12px 30px rgba(0,0,0,.35)); display:flex; flex-direction:column; }" +
    ".hub-menu[hidden] { display:none; }" +
    ".hub-menu a { display:flex; gap:.8rem; align-items:center; padding:.6rem .7rem; border-radius:10px; color:var(--txt) !important; text-decoration:none; font-size:1rem; transition:background .15s ease; }" +
    ".hub-menu a:hover { background:var(--card2); }" +
    ".hub-menu a:hover .icone { color:var(--acc); border-color:var(--acc); }" +
    ".hub-menu a.atual { background:var(--card2); }" +
    ".hub-menu a.atual .icone { color:var(--acc); }" +
    ".hub-menu .icone { flex:none; width:2.1rem; height:2.1rem; border-radius:9px; border:1px solid var(--borda, var(--linha)); display:flex; align-items:center; justify-content:center; color:var(--muted); transition:color .15s ease, border-color .15s ease; }" +
    ".hub-menu .icone svg { width:1.1rem; height:1.1rem; }" +
    ".hub-menu b { display:block; font-size:.9rem; font-weight:600; }" +
    ".hub-menu small { color:var(--muted); font-size:.76rem; }" +
    ".hub-menu hr { border:0; border-top:1px solid var(--borda, var(--linha)); margin:.35rem .2rem; width:auto; }" +
    ".hub-menu .senha-link { all:unset; cursor:pointer; display:flex; align-items:center; gap:.6rem; color:var(--muted); font-size:.82rem; padding:.5rem .7rem; border-radius:10px; transition:background .15s ease, color .15s ease; }" +
    ".hub-menu .senha-link svg { width:1rem; height:1rem; }" +
    ".hub-menu .senha-link:hover { color:var(--txt); background:var(--card2); }" +
    ".hub-senha { border:0; border-radius:16px; background:var(--card); color:var(--txt); padding:1.4rem; width:min(94vw,360px); }" +
    ".hub-senha h2 { margin:0 0 .4rem; font-size:1.1rem; font-weight:600; } .hub-senha p { margin:0 0 .8rem; color:var(--muted); font-size:.85rem; }" +
    ".hub-senha input { width:100%; box-sizing:border-box; padding:.6rem .75rem; border-radius:10px; border:1px solid var(--linha); background:var(--campo, var(--bg)); color:var(--txt); font-size:.95rem; margin-bottom:.5rem; font-family:inherit; }" +
    ".hub-senha .linha { display:flex; gap:.5rem; justify-content:flex-end; margin-top:.6rem; }" +
    ".hub-senha button { cursor:pointer; border-radius:10px; padding:.5rem 1rem; font-family:inherit; font-size:.9rem; border:1px solid var(--linha); background:transparent; color:var(--txt); }" +
    ".hub-senha button.ok { background:var(--botao, var(--acc)); border-color:var(--botao, var(--acc)); color:var(--botao-txt, #fff); font-weight:500; }" +
    ".hub-senha .msg { min-height:1.1em; font-size:.85rem; color:var(--rosa, #f87171); } .hub-senha .msg.bom { color:var(--verde, #16a34a); }" +
    ".hub-menu a .hub-novos { margin-left:auto; font-style:normal; font-size:.7rem; font-weight:600; color:var(--acc); border:1px solid var(--acc); border-radius:999px; padding:.05rem .5rem; white-space:nowrap; }" +
    ".hub-menu-btn .hub-ponto { min-width:1.15rem; height:1.15rem; padding:0 .3rem; border-radius:999px; background:var(--topo-destaque, var(--acc)); color:#17181a; font-size:.68rem; font-weight:700; display:inline-flex; align-items:center; justify-content:center; animation:hub-pulso 2.4s ease-in-out infinite; }" +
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
    "@media (prefers-reduced-motion: reduce) { .hub-menu-btn .hub-ponto { animation:none; } }" +
    ".hub-menu .vazio { color:var(--muted); font-size:.85rem; padding:.6rem .7rem; margin:0; }" +
    "@media print { .hub-menu-caixa { display:none !important; } }";
  var estilo = document.createElement("style");
  estilo.textContent = css;
  document.head.appendChild(estilo);

  var liberadas = null; // guardado depois da 1ª consulta

  function item(link, icone, nome, descricao) {
    var a = document.createElement("a");
    a.href = link;
    var alvo = link.split("/").pop() || "index.html";
    if (alvo === paginaAtual || (alvo === "" && paginaAtual === "index.html")) a.className = "atual";
    var i = document.createElement("span"); i.className = "icone"; i.innerHTML = icone;
    var t = document.createElement("span");
    var b = document.createElement("b"); b.textContent = nome;
    var s = document.createElement("small"); s.textContent = descricao;
    t.append(b, s);
    a.append(i, t);
    if (link.indexOf("mural.html") >= 0 && naoLidos.length) {
      var n = document.createElement("em"); n.className = "hub-novos"; n.textContent = naoLidos.length + (naoLidos.length > 1 ? " novos" : " novo");
      a.append(n);
    }
    return a;
  }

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

  async function preencher(nav) {
    var lista = await ferramentasLiberadas();
    nav.innerHTML = "";
    var inicio = item(dentroDeFerramenta ? "../" : "./", I.casa, "Meu Dia", "Página inicial do Hub");
    if (!dentroDeFerramenta) inicio.className = "atual";
    nav.append(inicio, document.createElement("hr"));
    lista.forEach(function (f) { nav.append(item(base + f.link, f.icone, f.nome, f.descricao)); });
    if (!lista.length) {
      var p = document.createElement("p"); p.className = "vazio"; p.textContent = "Nenhuma ferramenta liberada ainda.";
      nav.append(p);
    }
    if (typeof sb !== "undefined") {
      nav.append(document.createElement("hr"));
      var bs = document.createElement("button");
      bs.type = "button"; bs.className = "senha-link"; bs.innerHTML = I.chave + "<span>Trocar minha senha</span>";
      bs.addEventListener("click", abrirTrocaSenha);
      nav.append(bs);
    }
  }

  // Cada pessoa pode trocar a própria senha (ex.: a senha provisória que recebeu).
  var dlgSenha = null;
  function abrirTrocaSenha() {
    document.querySelectorAll(".hub-menu").forEach(function (n) { n.hidden = true; });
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

  function montar(lugar) {
    var caixa = document.createElement("span");
    caixa.className = "hub-menu-caixa";
    var btn = document.createElement("button");
    btn.type = "button";
    btn.className = "hub-menu-btn";
    btn.innerHTML = I.menu + "<span>Ferramentas</span>";
    if (naoLidos.length) marcarBotao(btn);
    btn.setAttribute("aria-expanded", "false");
    var nav = document.createElement("nav");
    nav.className = "hub-menu";
    nav.hidden = true;
    nav.setAttribute("aria-label", "Ferramentas");
    caixa.append(btn, nav);
    lugar.replaceWith(caixa);

    function abrir(sim) { nav.hidden = !sim; btn.setAttribute("aria-expanded", sim ? "true" : "false"); }
    btn.addEventListener("click", function (e) {
      e.stopPropagation();
      var vaiAbrir = nav.hidden;
      if (vaiAbrir) preencher(nav);
      abrir(vaiAbrir);
    });
    document.addEventListener("click", function (e) { if (!caixa.contains(e.target)) abrir(false); });
    document.addEventListener("keydown", function (e) { if (e.key === "Escape") abrir(false); });
    preencher(nav);
  }

  function iniciar() { document.querySelectorAll("[data-hub-menu]").forEach(montar); verificarRecados(); }
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", iniciar);
  else iniciar();

  // Usado pela página inicial depois do login/troca de usuário.
  window.HubMenu = {
    ferramentas: FERRAMENTAS,
    recarregar: function () {
      liberadas = null;
      document.querySelectorAll(".hub-menu").forEach(preencher);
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
