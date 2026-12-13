// Função "hub-usuarios" do Hub (Supabase Edge Function).
// Cria login, troca senha, bloqueia/desbloqueia e exclui login.
// Só funciona para quem tem acesso total ('*') no Hub.
// A chave secreta do Supabase fica só aqui no servidor, nunca no navegador.
//
// Como publicar: Supabase > Edge Functions > Deploy a new function > Via Editor,
// nome "hub-usuarios", colar este arquivo inteiro e clicar em Deploy.
import { withSupabase } from "npm:@supabase/server@1";

const resposta = (corpo: Record<string, unknown>) => Response.json(corpo);
const SEMPRE = "876000h"; // ~100 anos = bloqueado até desbloquear

export default {
  fetch: withSupabase({ auth: "user" }, async (req, ctx) => {
    if (req.method !== "POST") return resposta({ erro: "Use POST." });

    // Quem chamou precisa ser administrador do Hub.
    const admin = await ctx.supabase.rpc("eh_admin");
    if (admin.error || admin.data !== true) {
      return resposta({ erro: "Só o administrador do Hub pode gerenciar usuários." });
    }

    let p: Record<string, unknown>;
    try { p = await req.json(); } catch { return resposta({ erro: "Pedido inválido." }); }
    const acao = String(p.acao ?? "");
    const eu = ctx.userClaims?.id;
    const auth = ctx.supabaseAdmin.auth.admin;
    const senhaOk = (s: unknown) => typeof s === "string" && s.length >= 6;

    if (acao === "criar") {
      const email = String(p.email ?? "").trim().toLowerCase();
      if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) return resposta({ erro: "E-mail inválido." });
      if (!senhaOk(p.senha)) return resposta({ erro: "A senha precisa ter pelo menos 6 caracteres." });
      const { data, error } = await auth.createUser({ email, password: p.senha as string, email_confirm: true });
      if (error) {
        const jaExiste = /already|registered|exists/i.test(error.message);
        return resposta({ erro: jaExiste ? "Já existe um login com este e-mail." : error.message });
      }
      return resposta({ ok: true, id: data.user.id });
    }

    const id = String(p.id ?? "");
    if (!/^[0-9a-f-]{36}$/i.test(id)) return resposta({ erro: "Usuário inválido." });

    if (acao === "senha") {
      if (!senhaOk(p.senha)) return resposta({ erro: "A senha precisa ter pelo menos 6 caracteres." });
      const { error } = await auth.updateUserById(id, { password: p.senha as string });
      return resposta(error ? { erro: error.message } : { ok: true });
    }

    if (acao === "bloquear") {
      if (id === eu) return resposta({ erro: "Você não pode bloquear o seu próprio login." });
      const { error } = await auth.updateUserById(id, { ban_duration: p.bloquear ? SEMPRE : "none" });
      return resposta(error ? { erro: error.message } : { ok: true });
    }

    if (acao === "excluir") {
      if (id === eu) return resposta({ erro: "Você não pode excluir o seu próprio login." });
      const { error } = await auth.deleteUser(id);
      return resposta(error ? { erro: error.message } : { ok: true });
    }

    return resposta({ erro: "Ação desconhecida." });
  }),
};
