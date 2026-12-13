// Menu "☰ Ferramentas" do Hub: o mesmo em todas as páginas.
// Para adicionar uma ferramenta, basta incluir um item em FERRAMENTAS.
// "id" é o nome usado na tabela de acessos do Supabase.
// Em cada página, o menu aparece onde houver <span data-hub-menu></span>.
(function () {
  var FERRAMENTAS = [
    { id: "mapa-sala-07", icone: "🗺️", nome: "Mapa da sala 07", descricao: "Quem está em cada PA da sala 7", link: "ferramentas/mapa-sala-07.html" },
    { id: "controle-hc", icone: "👥", nome: "Colaboradores e HC", descricao: "Pessoas, perfis, headcount e vagas para abrir", link: "ferramentas/controle-hc.html" },
    { id: "ns", icone: "📈", nome: "NS das operações", descricao: "NS 20s, metas e tudo dos e-mails de consolidado", link: "ferramentas/ns.html" },
    { id: "escalas", icone: "📅", nome: "Escalas", descricao: "Folgas do mês, mínimo da lei e alertas", link: "ferramentas/escalas.html" },
    { id: "auditoria", icone: "🎧", nome: "Auditoria de chamadas", descricao: "Chamadas curtas na pesquisa: escuta e parecer", link: "ferramentas/auditoria.html" },
    { id: "apuracao-bonus", icone: "💰", nome: "Apuração de Bônus", descricao: "Bônus e metas de atendentes e supervisores", link: "ferramentas/apuracao-bonus.html" },
  ];

  var dentroDeFerramenta = /\/ferramentas\//.test(location.pathname);
  var base = dentroDeFerramenta ? "../" : "";
  var paginaAtual = location.pathname.split("/").pop() || "index.html";

  var css = "" +
    ".hub-titulo { display:flex; align-items:center; gap:.9rem; flex-wrap:wrap; }" +
    ".hub-menu-caixa { position:relative; display:inline-flex; }" +
    ".hub-menu-btn { cursor:pointer; background:var(--card); color:var(--txt); border:1px solid var(--linha, #334155); border-radius:8px; padding:.45rem .85rem; font-size:.9rem; font-weight:600; font-family:inherit; white-space:nowrap; }" +
    ".hub-menu-btn:hover, .hub-menu-btn[aria-expanded='true'] { border-color:var(--acc); }" +
    ".hub-menu { position:absolute; top:calc(100% + .4rem); left:0; z-index:50; background:var(--card); border:1px solid var(--linha, #334155); border-radius:12px; padding:.4rem; min-width:290px; box-shadow:0 12px 30px rgba(0,0,0,.35); display:flex; flex-direction:column; }" +
    ".hub-menu[hidden] { display:none; }" +
    ".hub-menu a { display:flex; gap:.7rem; align-items:center; padding:.6rem .7rem; border-radius:9px; color:var(--txt) !important; text-decoration:none; font-size:1rem; }" +
    ".hub-menu a:hover { background:var(--card2, rgba(148,163,184,.15)); }" +
    ".hub-menu a.atual { background:var(--card2, rgba(148,163,184,.15)); box-shadow:inset 3px 0 0 var(--acc); }" +
    ".hub-menu .icone { font-size:1.4rem; }" +
    ".hub-menu b { display:block; font-size:.92rem; }" +
    ".hub-menu small { color:var(--muted); font-size:.78rem; }" +
    ".hub-menu hr { border:0; border-top:1px solid var(--linha, #334155); margin:.3rem .2rem; width:auto; }" +
    ".hub-menu .vazio { color:var(--muted); font-size:.85rem; padding:.6rem .7rem; margin:0; }" +
    "html[data-tema='claro'] .hub-menu-btn { background:#fff; }" +
    "html[data-tema='claro'] .hub-menu { box-shadow:0 12px 30px rgba(15,23,42,.18); border-color:#e2e8f0; }" +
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
    var i = document.createElement("span"); i.className = "icone"; i.textContent = icone;
    var t = document.createElement("span");
    var b = document.createElement("b"); b.textContent = nome;
    var s = document.createElement("small"); s.textContent = descricao;
    t.append(b, s);
    a.append(i, t);
    return a;
  }

  async function ferramentasLiberadas() {
    if (liberadas) return liberadas;
    if (typeof sb === "undefined") return FERRAMENTAS;
    try {
      var r = await sb.from("acessos").select("ferramenta");
      if (r.error) return FERRAMENTAS; // tabela ainda não criada: mostra todas
      var ids = r.data.map(function (a) { return a.ferramenta; });
      liberadas = ids.indexOf("*") >= 0 ? FERRAMENTAS : FERRAMENTAS.filter(function (f) { return ids.indexOf(f.id) >= 0; });
      return liberadas;
    } catch (e) { return FERRAMENTAS; }
  }

  async function preencher(nav) {
    var lista = await ferramentasLiberadas();
    nav.innerHTML = "";
    var inicio = item(dentroDeFerramenta ? "../" : "./", "🏠", "Meu Dia", "Página inicial do Hub");
    if (!dentroDeFerramenta) inicio.className = "atual";
    nav.append(inicio, document.createElement("hr"));
    lista.forEach(function (f) { nav.append(item(base + f.link, f.icone, f.nome, f.descricao)); });
    if (!lista.length) {
      var p = document.createElement("p"); p.className = "vazio"; p.textContent = "Nenhuma ferramenta liberada ainda.";
      nav.append(p);
    }
  }

  function montar(lugar) {
    var caixa = document.createElement("span");
    caixa.className = "hub-menu-caixa";
    var btn = document.createElement("button");
    btn.type = "button";
    btn.className = "hub-menu-btn";
    btn.textContent = "☰ Ferramentas";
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

  function iniciar() { document.querySelectorAll("[data-hub-menu]").forEach(montar); }
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", iniciar);
  else iniciar();

  // Usado pela página inicial depois do login/troca de usuário.
  window.HubMenu = {
    recarregar: function () {
      liberadas = null;
      document.querySelectorAll(".hub-menu").forEach(preencher);
    },
  };
})();
