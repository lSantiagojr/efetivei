"""Confere a configuração pública do login Google sem abrir uma sessão."""
import argparse
import json
import re
import sys
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.parse import parse_qs, urlencode, urlsplit
from urllib.request import HTTPRedirectHandler, Request, build_opener

ORIGIN = "https://cbqlnafthptncdppbjmf.supabase.co"
RETURNS = ("br.com.efetivei.app://login", "http://127.0.0.1:8749/")


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def google_redirect(location):
    target = urlsplit(location)
    query = parse_qs(target.query)
    return (target.scheme == "https" and target.netloc == "accounts.google.com"
            and query.get("redirect_uri") == [ORIGIN + "/auth/v1/callback"]
            and bool(query.get("client_id")))


def check(config):
    if (config.get("SUPABASE_URL") != ORIGIN or
            not re.fullmatch(r"sb_publishable_[\w-]+", config.get("SUPABASE_PUBLISHABLE_KEY", ""))):
        raise ValueError("Configuração pública inválida")
    client = build_opener(NoRedirect())
    headers = {"apikey": config["SUPABASE_PUBLISHABLE_KEY"]}
    with client.open(Request(ORIGIN + "/auth/v1/settings", headers=headers), timeout=12) as result:
        enabled = json.load(result)["external"]["google"] is True
    flag = str(config.get("AUTH_GOOGLE", False)).lower() == "true"
    print("Google no Supabase:", "ativo" if enabled else "desativado")
    print("Botão no arquivo de build:", "ativo" if flag else "desativado")
    if not enabled:
        return 1
    success = True
    for destination in RETURNS:
        query = urlencode(dict(provider="google", redirect_to=destination))
        valid = False
        try:
            with client.open(Request(ORIGIN + "/auth/v1/authorize?" + query, headers=headers), timeout=12):
                pass
        except HTTPError as exc:
            with exc:
                if exc.code == 400 and b"missing OAuth secret" in exc.read(4096):
                    print("O Google está ativo, mas falta o segredo OAuth no Supabase.")
                    return 1
                valid = exc.code in (302, 303, 307) and google_redirect(exc.headers.get("Location", ""))
        print(destination, "inicia OAuth" if valid else "início falhou")
        success = success and valid
    print("Confirme o retorno final e a sessão em cada aplicativo.")
    return 0 if success and flag else 1


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("config", type=Path)
    try:
        sys.exit(check(json.loads(parser.parse_args().config.read_text(encoding="utf-8-sig"))))
    except (OSError, URLError, ValueError, KeyError, TypeError, AttributeError):
        sys.exit("Não foi possível verificar o serviço. Confira rede e configuração pública.")
