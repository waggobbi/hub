#!/usr/bin/env python3
"""Grava no Supabase a agenda do Outlook do Wag (para o quadro "Agenda de hoje" do Meu Dia).

Usado pela tarefa agendada do Claude. O Claude busca os eventos dos próximos 7 dias
com o conector Microsoft 365 (outlook_calendar_search) e copia, para um arquivo JSON,
a lista de eventos COMO O CONECTOR DEVOLVE (só os campos abaixo bastam; o resto é
ignorado). Depois roda:

    python3 scripts/agenda_enviar.py /tmp/agenda.json             # confere e grava
    python3 scripts/agenda_enviar.py --conferir /tmp/agenda.json  # só mostra o que iria

Formato do JSON:
{
  "de": "2026-12-14",        # primeiro dia buscado (hoje, horário de Brasília)
  "ate": "2026-12-20",       # último dia buscado
  "eventos": [
    {"id": "...", "subject": "Daily",
     "start": {"dateTime": "2026-12-14T11:30:00.0000000", "timeZone": "UTC"},
     "end":   {"dateTime": "2026-12-14T11:45:00.0000000", "timeZone": "UTC"},
     "location": "Reuniões do Microsoft Teams", "isAllDay": false, "isCancelled": false,
     "showAs": "busy", "calendarOwnerResponse": "organizer", "webLink": "https://outlook..."}
  ]
}

Privacidade: só horário, título, local, situação e o link do Outlook vão para o banco.
Participantes, descrição e links/senhas de reunião NUNCA são enviados, mesmo que
estejam no arquivo.

O "código do robô" (cabeçalho x-hub-robo) é colocado no pedido pelas configurações do
ambiente do Claude, fora deste repositório (o mesmo do NS).
"""
import datetime as dt
import json
import os
import re
import sys
import urllib.error
import urllib.request
from zoneinfo import ZoneInfo

URL = "https://tqxjviarizmmdxuectqr.supabase.co/rest/v1/rpc/agenda_gravar"
CHAVE_PUBLICA = "sb_publishable_Fc9DnM2mfVCgVvEne6FVfw_ua4E22Lx"
BRASILIA = ZoneInfo("America/Sao_Paulo")
# Nomes de fuso do Windows que o Outlook às vezes usa.
FUSOS_WINDOWS = {"E. South America Standard Time": "America/Sao_Paulo",
                 "SA Eastern Standard Time": "America/Sao_Paulo", "UTC": "UTC"}


def fuso(nome):
    nome = (nome or "UTC").strip()
    try:
        return ZoneInfo(FUSOS_WINDOWS.get(nome, nome))
    except Exception:
        raise ValueError(f"fuso desconhecido: {nome!r}")


def momento(campo):
    """{'dateTime': '2026-12-14T11:30:00.0000000', 'timeZone': 'UTC'} -> datetime com fuso."""
    s = re.sub(r"(\.\d{6})\d+$", r"\1", campo["dateTime"].strip())
    return dt.datetime.fromisoformat(s).replace(tzinfo=fuso(campo.get("timeZone")))


def local_curto(s):
    s = (s or "").strip()
    if re.search(r"microsoft teams|teams meeting|reuni[aã]o do teams", s, re.I):
        return "Teams"
    return s[:200]


def situacao(ev):
    if (ev.get("showAs") or "").lower() == "free":
        return "livre"
    if (ev.get("showAs") or "").lower() == "tentative" or \
       (ev.get("calendarOwnerResponse") or "").lower() in ("notresponded", "tentativelyaccepted"):
        return "a-confirmar"
    return "ocupado"


def converter(d):
    de = dt.date.fromisoformat(d["de"])
    ate = dt.date.fromisoformat(d["ate"])
    saida, pulados = [], []
    for ev in d.get("eventos") or []:
        titulo = (ev.get("subject") or "(sem título)").strip()[:300]
        if ev.get("isCancelled") or (ev.get("calendarOwnerResponse") or "").lower() == "declined":
            pulados.append(f"{titulo} (cancelado/recusado)")
            continue
        base = {"titulo": titulo, "local": local_curto(ev.get("location")),
                "situacao": situacao(ev), "link": (ev.get("webLink") or "")[:1000]}
        if ev.get("isAllDay"):
            # Dia inteiro: vale a data escrita, sem converter fuso. Pode durar vários dias.
            ini = dt.date.fromisoformat(ev["start"]["dateTime"][:10])
            fim = dt.date.fromisoformat(ev["end"]["dateTime"][:10])  # dia seguinte ao último
            dia = ini
            while dia < max(fim, ini + dt.timedelta(days=1)):
                if de <= dia <= ate:
                    saida.append({**base, "id": f"{ev['id']}#{dia}", "dia": str(dia),
                                  "inicio": "", "fim": ""})
                dia += dt.timedelta(days=1)
            continue
        ini = momento(ev["start"]).astimezone(BRASILIA)
        fim = momento(ev["end"]).astimezone(BRASILIA)
        if not (de <= ini.date() <= ate):
            continue
        saida.append({**base, "id": ev["id"], "dia": str(ini.date()),
                      "inicio": ini.isoformat(), "fim": fim.isoformat()})
    saida.sort(key=lambda e: (e["dia"], e["inicio"] or "", e["titulo"]))
    return saida, pulados


def enviar(corpo):
    req = urllib.request.Request(
        URL, data=json.dumps({"p": corpo}).encode(), method="POST",
        headers={"apikey": CHAVE_PUBLICA, "Content-Type": "application/json"})
    if os.environ.get("HUB_ROBO"):  # só para teste manual; o normal é o ambiente injetar o cabeçalho
        req.add_header("x-hub-robo", os.environ["HUB_ROBO"])
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return True, r.read().decode()
    except urllib.error.HTTPError as e:
        return False, f"HTTP {e.code}: {e.read().decode()[:300]}"


def main(args):
    so_conferir = "--conferir" in args
    arquivos = [a for a in args if not a.startswith("--")]
    if len(arquivos) != 1:
        print(__doc__)
        return 2
    with open(arquivos[0], encoding="utf-8") as f:
        d = json.load(f)
    eventos, pulados = converter(d)
    for e in eventos:
        hora = "dia inteiro" if not e["inicio"] else f"{e['inicio'][11:16]}–{e['fim'][11:16]}"
        print(f"{e['dia']} {hora:>12}  {e['titulo']}" + (f"  · {e['local']}" if e["local"] else "") +
              ("" if e["situacao"] == "ocupado" else f"  [{e['situacao']}]"))
    for p in pulados:
        print("pulado:", p)
    if so_conferir:
        return 0
    resumo = f"{len(eventos)} compromissos de {d['de']} a {d['ate']}"
    ok, msg = enviar({"de": d["de"], "ate": d["ate"], "eventos": eventos, "resumo": resumo})
    print(("GRAVADO: " if ok else "ERRO: ") + msg)
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
