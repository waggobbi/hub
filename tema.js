// Aparência do Hub: modo claro, modo escuro e Modo ED (cores da Estrutura Dinâmica).
// Vale para a página inicial e todas as ferramentas. A escolha fica salva neste navegador.
// O Modo ED é o modo claro com as cores da empresa por cima: <html data-tema="claro" data-marca="ed">.
// Aqui também entra o rodapé com o nome do dono em todas as páginas.
(function () {
  var CHAVE = "central-tema";
  var RODAPE = "Wagner Gobbi";
  var raiz = document.documentElement;
  var SVG = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">';
  var MODOS = [
    { id: "claro", nome: "Modo claro", icone: SVG + '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/></svg>' },
    { id: "escuro", nome: "Modo escuro", icone: SVG + '<path d="M20 14.5A8 8 0 0 1 9.5 4 8 8 0 1 0 20 14.5z"/></svg>' },
    { id: "ed", nome: "Modo ED · Estrutura Dinâmica", icone: '<span class="selo-ed" aria-hidden="true">ED</span>' },
    { id: "vidro-rosa", nome: "Vidro rosa", icone: '<span class="selo-vd" style="background:linear-gradient(135deg,#ff4f98,#8a3fe0)" aria-hidden="true"></span>' },
    { id: "vidro-grafite", nome: "Vidro grafite", icone: '<span class="selo-vd" style="background:linear-gradient(135deg,#d9b97a,#1b1c1e)" aria-hidden="true"></span>' },
    { id: "vidro-perola", nome: "Vidro pérola", icone: '<span class="selo-vd" style="background:linear-gradient(135deg,#c9b6ff,#ffc0dc,#b6dcff)" aria-hidden="true"></span>' },
  ];

  // Vidro fosco: cartões translúcidos sobre fundo colorido. Cada paleta usa a base do claro ou do escuro.
  var VIDROS = { "vidro-rosa": ["escuro", "rosa"], "vidro-grafite": ["escuro", "grafite"], "vidro-perola": ["claro", "perola"] };

  function lerModo() {
    try {
      var v = localStorage.getItem(CHAVE);
      return v === "escuro" || v === "ed" || VIDROS[v] ? v : "claro";
    } catch (e) { return "claro"; }
  }
  function aplicar(modo) {
    var vd = VIDROS[modo];
    raiz.setAttribute("data-tema", vd ? vd[0] : modo === "escuro" ? "escuro" : "claro");
    if (vd) raiz.setAttribute("data-vidro", vd[1]); else raiz.removeAttribute("data-vidro");
    if (modo === "ed") raiz.setAttribute("data-marca", "ed"); else raiz.removeAttribute("data-marca");
    var caixa = document.getElementById("botao-tema");
    if (caixa) {
      caixa.querySelectorAll("button").forEach(function (b) {
        var on = b.getAttribute("data-modo") === modo;
        b.classList.toggle("on", on);
        b.setAttribute("aria-pressed", on ? "true" : "false");
      });
    }
  }
  function escolher(modo) {
    try { localStorage.setItem(CHAVE, modo); } catch (e) {}
    raiz.classList.add("hub-trocando");
    aplicar(modo);
    setTimeout(function () { raiz.classList.remove("hub-trocando"); }, 450);
  }

  // Aplica já, antes de a página aparecer, para não piscar.
  aplicar(lerModo());

  document.addEventListener("DOMContentLoaded", function () {
    // Seletor de aparência (canto de baixo, à esquerda): mostra o modo atual e abre os três ao passar o mouse ou tocar.
    var caixa = document.createElement("div");
    caixa.id = "botao-tema";
    caixa.setAttribute("role", "group");
    caixa.setAttribute("aria-label", "Aparência");
    MODOS.forEach(function (m) {
      var b = document.createElement("button");
      b.type = "button";
      b.setAttribute("data-modo", m.id);
      b.title = m.nome;
      b.setAttribute("aria-label", m.nome);
      b.innerHTML = m.icone;
      b.addEventListener("click", function (e) {
        e.stopPropagation();
        if (b.classList.contains("on") && !caixa.classList.contains("aberto")) { caixa.classList.add("aberto"); return; }
        caixa.classList.remove("aberto");
        if (!b.classList.contains("on")) escolher(m.id);
      });
      caixa.appendChild(b);
    });
    document.addEventListener("click", function () { caixa.classList.remove("aberto"); });
    document.body.appendChild(caixa);

    // Rodapé com o nome, em todas as páginas.
    if (!document.querySelector(".hub-rodape")) {
      var r = document.createElement("footer");
      r.className = "hub-rodape";
      r.innerHTML = '<span class="hub-rodape-nome"></span>';
      r.firstChild.textContent = RODAPE;
      document.body.appendChild(r);
    }

    aplicar(lerModo());
  });

  // Se mudar a aparência em outra aba, acompanha.
  window.addEventListener("storage", function (e) { if (e.key === CHAVE) aplicar(lerModo()); });
})();
