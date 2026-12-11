"""Un client MCP minimal (HTTP « streamable »), pour les tests de bout en bout de md Viewer.

Chaque client ouvre sa propre session (`Mcp-Session-Id`) et se présente sous son nom
(`clientInfo`) : les révisions du document le signent, ce qui permet de tester plusieurs
assistants à la fois.
"""
import json
import urllib.error
import urllib.request


class EchecOutil(Exception):
    """Un outil a répondu par une erreur alors qu'on attendait un succès."""


class ClientMCP:
    def __init__(self, url, jeton, nom="essais-mcp", version="1.0", entetes=None):
        self.url, self.jeton, self.nom, self.entetes = url, jeton, nom, entetes or {}
        self.session, self.n = None, 0
        self.init = self.rpc("initialize", {"protocolVersion": "2025-06-18", "capabilities": {},
                                            "clientInfo": {"name": nom, "version": version}})
        self.rpc("notifications/initialized", notif=True)

    def rpc(self, methode, params=None, notif=False, delai=120):
        self.n += 1
        corps = {"jsonrpc": "2.0", "method": methode, "params": params or {}}
        if not notif:
            corps["id"] = self.n
        h = {"Content-Type": "application/json", "Accept": "application/json, text/event-stream",
             "Authorization": "Bearer " + self.jeton, "User-Agent": self.nom}
        h.update(self.entetes)
        if self.session:
            h["Mcp-Session-Id"] = self.session
        req = urllib.request.Request(self.url, data=json.dumps(corps).encode(), headers=h)
        r = urllib.request.urlopen(req, timeout=delai)
        self.session = r.headers.get("Mcp-Session-Id") or self.session
        t = r.read().decode()
        if notif or not t.strip():
            return None
        if t.lstrip().startswith(("event", "data")):
            t = [l[5:] for l in t.splitlines() if l.startswith("data:")][-1]
        return json.loads(t)

    def outils(self):
        return [o["name"] for o in self.rpc("tools/list")["result"]["tools"]]

    def appel(self, nom, args=None, delai=120):
        """(erreur, texte) : l'outil tel qu'il a répondu."""
        r = self.rpc("tools/call", {"name": nom, "arguments": args or {}}, delai=delai)
        if "error" in r:
            return True, json.dumps(r["error"], ensure_ascii=False)
        res = r["result"]
        return res.get("isError", False), "\n".join(c.get("text", "") for c in res.get("content", []))

    def ok(self, nom, args=None, delai=120):
        """Le JSON rendu par l'outil ; EchecOutil s'il répond par une erreur."""
        erreur, texte = self.appel(nom, args, delai)
        if erreur:
            raise EchecOutil(f"{nom} : {texte[:400]}")
        try:
            return json.loads(texte)
        except json.JSONDecodeError:
            return {"texte": texte}

    def refus(self, nom, args=None):
        """Le message d'un refus attendu ; EchecOutil si l'outil a réussi."""
        erreur, texte = self.appel(nom, args)
        if not erreur:
            raise EchecOutil(f"{nom} aurait dû être refusé : {texte[:300]}")
        return texte
