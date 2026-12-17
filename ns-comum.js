// NS das operações: configuração e cálculos usados pela aba NS, pelo Meu Dia e pela Apuração de Bônus.
// Os números vêm da tabela ns_consolidados (gravada todo dia pela tarefa que lê os e-mails "Consolidado").

// Ordem definida pelo Wag. "email" = operação no banco; "secao" = parte do e-mail (Araraquara tem SAC e AGENDAMENTO).
const NS_OPERACOES = [
  { id: "araraquara-sac",    nome: "Unimed Araraquara SAC",    email: "araraquara",        secao: "SAC",         meta: 80 },
  { id: "nordeste-paulista", nome: "Unimed Nordeste Paulista", email: "nordeste-paulista", meta: 80 },
  { id: "jaboticabal",       nome: "Unimed Jaboticabal",       email: "jaboticabal",       meta: 80 },
  { id: "araraquara-ag",     nome: "Unimed Araraquara AG",     email: "araraquara",        secao: "AGENDAMENTO", meta: 75 },
  { id: "centro-rondonia",   nome: "Unimed Centro Rondônia",   email: "centro-rondonia",   meta: 80 },
  { id: "limeira",           nome: "Unimed Limeira",           email: "limeira",           meta: 80 },
  { id: "jundiai",           nome: "Unimed Jundiaí",           email: "jundiai",           meta: 80 },
  { id: "salto-itu",         nome: "Unimed Salto/Itu",         email: "salto-itu",         meta: 80 },
  { id: "oeste-saude",       nome: "Oeste Saúde",              email: "oeste-saude",       meta: null },
];
const NS_FAIXA_AMARELA = 10; // até 10 pontos abaixo da meta = amarelo; mais que isso = vermelho

const nsNum = (v) => {
  if (v === null || v === undefined) return NaN;
  const s = String(v).replace("%", "").trim();
  // "3.534" (milhar) x "73.39" (decimal): os e-mails usam ponto decimal com 2 casas nos percentuais.
  return /^\d{1,3}(\.\d{3})+$/.test(s) ? Number(s.replace(/\./g, "")) : Number(s.replace(",", "."));
};
const nsPct = (n, casas = 1) => isNaN(n) ? "—" : n.toLocaleString("pt-BR", { minimumFractionDigits: casas, maximumFractionDigits: casas }) + "%";
const nsDataBR = (iso) => { const [a, m, d] = iso.split("-"); return `${d}/${m}/${a}`; };

// Mês dos números (YYYY-MM): o e-mail do dia 01 traz o mês anterior fechado.
function nsMesDe(reg) {
  const fim = (reg.periodo || "").match(/(\d{2})\/(\d{2})\s*$/);
  const [a, m] = reg.data_email.split("-").map(Number);
  if (!fim) { const d = new Date(a, m - 1, Number(reg.data_email.slice(8)) - 1); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}`; }
  const mf = Number(fim[2]);
  return `${mf > m ? a - 1 : a}-${String(mf).padStart(2, "0")}`;
}

function nsTabela(reg, titulo) {
  const t = (reg.dados && reg.dados.tabelas) || [];
  return titulo ? t.find((x) => x.titulo.toUpperCase() === titulo.toUpperCase()) : t[0];
}
function nsLinha(tab, ...rotulos) {
  if (!tab) return null;
  const alvo = rotulos.map((r) => r.toLowerCase());
  return tab.linhas.find((l) => alvo.includes(String(l[0]).toLowerCase())) || null;
}
function nsResumo(reg, ...rotulos) {
  const alvo = rotulos.map((r) => r.toLowerCase());
  const p = ((reg.dados && reg.dados.resumo) || []).find((x) => alvo.includes(String(x[0]).toLowerCase()));
  return p ? p[1] : null;
}

// Tudo o que as telas precisam de uma operação, a partir do registro (e-mail) dela.
function nsCalcular(op, reg) {
  if (!reg) return { op, reg: null };
  const tab = op.secao ? nsTabela(reg, op.secao) : nsTabela(reg);
  const cab = tab ? tab.cab : [];
  const l20 = nsLinha(tab, "Nível de Serviço 20s (%)");
  const lNS = nsLinha(tab, "Nível de Serviço (%)");
  const lAt = nsLinha(tab, "Chamadas Atendidas");
  const lTot = nsLinha(tab, "Total de Chamadas");
  const lAb = nsLinha(tab, "Taxa Abandono >60s (%)");
  const l20q = nsLinha(tab, "Atendidas até 20s");
  const n = cab.length;
  const serie = [];
  for (let i = 1; i < n - 1; i++) {
    serie.push({ dia: Number(cab[i]), ns: l20 ? nsNum(l20[i]) : NaN, atendidas: lAt ? nsNum(lAt[i]) : NaN, total: lTot ? nsNum(lTot[i]) : NaN });
  }
  let mes = l20 ? nsNum(l20[n - 1]) : NaN;
  if (!op.secao) { const r = nsNum(nsResumo(reg, "Nível de Serviço 20s (NS)")); if (!isNaN(r)) mes = r; }
  const ult = serie[serie.length - 1] || null;
  return {
    op, reg, mes, serie,
    dia: ult && ult.atendidas > 0 ? ult : null, // dia sem chamadas não conta
    diaSemChamadas: !!ult && !(ult.atendidas > 0),
    nsGeral: lNS ? nsNum(lNS[n - 1]) : NaN,
    abandono: lAb ? nsNum(lAb[n - 1]) : NaN,
    chamadas: lTot ? nsNum(lTot[n - 1]) : NaN,
    atendidasMes: lAt ? nsNum(lAt[n - 1]) : NaN,  // base do NS 20s: atendidas até 20s ÷ atendidas
    ate20Mes: l20q ? nsNum(l20q[n - 1]) : NaN,
    mesRef: nsMesDe(reg),
  };
}

// verde = na meta ou acima · amarelo = até 10 pontos abaixo · vermelho = mais de 10 abaixo · cinza = sem meta
function nsCor(valor, meta) {
  if (meta === null || meta === undefined || isNaN(valor)) return "cinza";
  if (valor >= meta) return "verde";
  return valor >= meta - NS_FAIXA_AMARELA ? "amarelo" : "vermelho";
}

// Últimos e-mails (até ~40 dias). Retorna { porOperacao: {email -> [regs mais novos primeiro]}, erro }
async function nsCarregar(dias = 40) {
  const d = new Date(Date.now() - dias * 864e5);
  const desde = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
  const { data, error } = await sb.from("ns_consolidados").select("*").gte("data_email", desde).order("data_email", { ascending: false });
  if (error) return { porOperacao: {}, erro: error };
  const porOperacao = {};
  for (const r of data) (porOperacao[r.operacao] = porOperacao[r.operacao] || []).push(r);
  return { porOperacao, erro: null };
}
function nsAtuais(porOperacao) {
  return NS_OPERACOES.map((op) => nsCalcular(op, (porOperacao[op.email] || [])[0]));
}

// Faixa de alerta: operações abaixo da meta no mês e no último dia. Some até o próximo e-mail se fechada.
function nsFaixaAlerta(container, atuais, linkNS) {
  const mes = atuais.filter((c) => c.reg && c.op.meta !== null && !isNaN(c.mes) && c.mes < c.op.meta);
  const dia = atuais.filter((c) => c.reg && c.op.meta !== null && c.dia && c.dia.ns < c.op.meta);
  const chave = "ns-alerta-fechado:" + atuais.map((c) => c.reg ? c.reg.data_email : "").join(",");
  container.innerHTML = "";
  if ((!mes.length && !dia.length) || localStorage.getItem(chave)) { container.classList.add("hidden"); return; }
  const item = (c, v) => `<span class="ns-al-item ns-${nsCor(v, c.op.meta)}">${c.op.nome.replace("Unimed ", "")} <b>${nsPct(v)}</b> <small>meta ${c.op.meta}%</small></span>`;
  const diaRef = dia[0] ? `${String(dia[0].dia.dia).padStart(2, "0")}/${dia[0].mesRef.slice(5)}` : "";
  container.innerHTML = `<div class="ns-al-txt"><b>NS abaixo da meta</b>
      ${mes.length ? `<div><span class="ns-al-rot">No mês:</span> ${mes.map((c) => item(c, c.mes)).join("")}</div>` : ""}
      ${dia.length ? `<div><span class="ns-al-rot">No dia ${diaRef}:</span> ${dia.map((c) => item(c, c.dia.ns)).join("")}</div>` : ""}
    </div>
    <div class="ns-al-acoes">${linkNS ? `<a href="${linkNS}">Ver NS</a>` : ""}<button type="button" title="Esconder até os próximos e-mails">✕</button></div>`;
  container.classList.remove("hidden");
  container.querySelector("button").addEventListener("click", () => { localStorage.setItem(chave, "1"); container.classList.add("hidden"); });
}

// Estilo da faixa e das cores (vale para todas as páginas que usam este arquivo).
(function () {
  const css = `
  .ns-faixa { display:flex; justify-content:space-between; gap:1rem; align-items:flex-start; background:#450a0a; color:#fecaca; border:1px solid #b91c1c; border-radius:12px; padding:.75rem 1rem; margin-bottom:1rem; font-size:.9rem; }
  .ns-faixa .ns-al-txt { display:flex; flex-direction:column; gap:.35rem; }
  .ns-faixa .ns-al-txt > div { display:flex; flex-wrap:wrap; gap:.35rem; align-items:center; }
  .ns-al-rot { font-weight:600; margin-right:.2rem; }
  .ns-al-item { display:inline-flex; gap:.3rem; align-items:baseline; padding:.1rem .5rem; border-radius:999px; font-size:.82rem; background:rgba(0,0,0,.25); }
  .ns-al-item b { color:var(--ns-c); }
  .ns-al-item small { opacity:.75; font-size:.72rem; }
  .ns-al-acoes { display:flex; gap:.6rem; align-items:center; white-space:nowrap; }
  .ns-al-acoes a { color:inherit; font-weight:600; }
  .ns-al-acoes button { background:none; border:0; color:inherit; font-size:1rem; cursor:pointer; padding:.1rem .3rem; }
  .ns-verde { --ns-c:#4ade80; --ns-bg:#0f2e1c; } .ns-amarelo { --ns-c:#facc15; --ns-bg:#3a300b; }
  .ns-vermelho { --ns-c:#f87171; --ns-bg:#450a0a; } .ns-cinza { --ns-c:#94a3b8; --ns-bg:#273449; }
  html[data-tema="claro"] .ns-faixa { background:#fef2f2; color:#991b1b; border-color:#fca5a5; }
  html[data-tema="claro"] .ns-al-item { background:#fff; }
  html[data-tema="claro"] .ns-verde { --ns-c:#15803d; --ns-bg:#dcfce7; } html[data-tema="claro"] .ns-amarelo { --ns-c:#a16207; --ns-bg:#fef9c3; }
  html[data-tema="claro"] .ns-vermelho { --ns-c:#b91c1c; --ns-bg:#fee2e2; } html[data-tema="claro"] .ns-cinza { --ns-c:#64748b; --ns-bg:#f1f5f9; }`;
  const s = document.createElement("style"); s.textContent = css; document.head.append(s);
})();
