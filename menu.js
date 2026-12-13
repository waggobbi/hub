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
    // Só para o administrador (acesso total). Não aparece nas caixinhas de acesso.
    { id: "usuarios", icone: "🔐", nome: "Usuários e acessos", descricao: "Criar logins e escolher as ferramentas de cada um", link: "ferramentas/usuarios.html", soAdmin: true },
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
    ".hub-menu .senha-link { all:unset; cursor:pointer; color:var(--muted); font-size:.82rem; padding:.45rem .7rem; border-radius:9px; }" +
    ".hub-menu .senha-link:hover { color:var(--txt); background:var(--card2, rgba(148,163,184,.15)); }" +
    ".hub-senha { border:0; border-radius:14px; background:var(--card); color:var(--txt); padding:1.25rem; width:min(94vw,360px); }" +
    ".hub-senha::backdrop { background:rgba(0,0,0,.55); }" +
    ".hub-senha h2 { margin:0 0 .4rem; font-size:1.1rem; } .hub-senha p { margin:0 0 .8rem; color:var(--muted); font-size:.85rem; }" +
    ".hub-senha input { width:100%; box-sizing:border-box; padding:.55rem .7rem; border-radius:8px; border:1px solid var(--linha, #334155); background:var(--bg); color:var(--txt); font-size:.95rem; margin-bottom:.5rem; font-family:inherit; }" +
    ".hub-senha .linha { display:flex; gap:.5rem; justify-content:flex-end; margin-top:.6rem; }" +
    ".hub-senha button { cursor:pointer; border-radius:8px; padding:.5rem 1rem; font-family:inherit; font-size:.9rem; border:1px solid var(--linha, #334155); background:transparent; color:var(--txt); }" +
    ".hub-senha button.ok { background:var(--acc); border-color:var(--acc); color:#fff; font-weight:600; }" +
    ".hub-senha .msg { min-height:1.1em; font-size:.85rem; color:#f87171; } .hub-senha .msg.bom { color:var(--verde, #16a34a); }" +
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
    if (typeof sb === "undefined") return FERRAMENTAS.filter(function (f) { return !f.soAdmin; });
    try {
      var r = await sb.from("acessos").select("ferramenta");
      if (r.error) return FERRAMENTAS.filter(function (f) { return !f.soAdmin; }); // tabela ainda não criada
      var ids = r.data.map(function (a) { return a.ferramenta; });
      liberadas = ids.indexOf("*") >= 0 ? FERRAMENTAS : FERRAMENTAS.filter(function (f) { return !f.soAdmin && ids.indexOf(f.id) >= 0; });
      return liberadas;
    } catch (e) { return FERRAMENTAS.filter(function (f) { return !f.soAdmin; }); }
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
    if (typeof sb !== "undefined") {
      nav.append(document.createElement("hr"));
      var bs = document.createElement("button");
      bs.type = "button"; bs.className = "senha-link"; bs.textContent = "🔑 Trocar minha senha";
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
    ferramentas: FERRAMENTAS,
    recarregar: function () {
      liberadas = null;
      document.querySelectorAll(".hub-menu").forEach(preencher);
    },
  };
})();
