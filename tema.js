// Modo claro / escuro do Hub.
// Vale para a página inicial e todas as ferramentas. A escolha fica salva neste navegador.
(function () {
  var CHAVE = "central-tema";
  var raiz = document.documentElement;
  var SVG = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">';
  var LUA = SVG + '<path d="M20 14.5A8 8 0 0 1 9.5 4 8 8 0 1 0 20 14.5z"/></svg>';
  var SOL = SVG + '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/></svg>';

  function lerTema() {
    try { return localStorage.getItem(CHAVE) === "escuro" ? "escuro" : "claro"; } catch (e) { return "claro"; }
  }
  function aplicar(tema) {
    raiz.setAttribute("data-tema", tema);
    var b = document.getElementById("botao-tema");
    if (b) {
      b.innerHTML = tema === "claro" ? LUA : SOL;
      b.title = tema === "claro" ? "Mudar para o modo escuro" : "Mudar para o modo claro";
      b.setAttribute("aria-label", b.title);
    }
  }

  // Aplica já, antes de a página aparecer, para não piscar.
  aplicar(lerTema());

  document.addEventListener("DOMContentLoaded", function () {
    var b = document.createElement("button");
    b.id = "botao-tema";
    b.type = "button";
    b.addEventListener("click", function () {
      var novo = raiz.getAttribute("data-tema") === "claro" ? "escuro" : "claro";
      try { localStorage.setItem(CHAVE, novo); } catch (e) {}
      aplicar(novo);
    });
    document.body.appendChild(b);
    aplicar(raiz.getAttribute("data-tema"));
  });

  // Se mudar o tema em outra aba, acompanha.
  window.addEventListener("storage", function (e) { if (e.key === CHAVE) aplicar(lerTema()); });
})();
