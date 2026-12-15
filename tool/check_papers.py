"""Confere assets/catalogo/provas.json: provas reais completas e sem ids repetidos.

Uso: python -B tool/check_papers.py [gabaritos.json]
Com o arquivo de gabaritos, compara cada resposta com a oficial ("NULA" = anulada).
"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CATALOG = ROOT / "assets" / "catalogo"
LETTERS = "ABCDE"


def load(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))


def check_text(label, value, errors):
    if isinstance(value, str) and "�" in value:
        errors.append(f"{label}: caractere de substituição (U+FFFD).")


def check_alternatives(label, alternatives, errors, required):
    if not alternatives and not required:
        return
    if list(alternatives) != list(LETTERS):
        errors.append(f"{label}: alternativas devem ser A a E, achei {list(alternatives)}.")
        return
    values = [str(alternatives[k]).strip() for k in LETTERS]
    if any(not v for v in values):
        errors.append(f"{label}: alternativa vazia.")
    if len(set(values)) != 5:
        errors.append(f"{label}: alternativas repetidas.")


def check_figure(label, figure, errors):
    if figure and not (ROOT / figure).is_file():
        errors.append(f"{label}: figura inexistente ({figure}).")


def check(gabaritos=None):
    errors = []
    papers = load(CATALOG / "provas.json")
    questions = {}
    for q in papers["questoes"]:
        if q["id"] in questions:
            errors.append(f"id repetido em provas.json: {q['id']}.")
        questions[q["id"]] = q

    for other in ("piloto.json", "autorais.json"):
        for q in load(CATALOG / other)["questoes"]:
            if q["id"] in questions:
                errors.append(f"id de provas.json também está em {other}: {q['id']}.")

    items_total = annulled = 0
    used = set()
    for paper in papers["provas"]:
        cadernos = paper["id"].split("-", 1)[1]
        official = gabaritos[cadernos]["respostas"] if gabaritos and cadernos in gabaritos else None
        numbers = [item["numero"] for item in paper["itens"]]
        if numbers != list(range(1, 61)):
            errors.append(f"{paper['id']}: números devem ser 1..60 em ordem.")
        for item in paper["itens"]:
            n = item["numero"]
            label = f"{paper['id']} #{n}"
            items_total += 1
            if item.get("anulada"):
                annulled += 1
                check_alternatives(label, item.get("alternativas", {}), errors, required=False)
                if not str(item.get("enunciado", "")).strip():
                    errors.append(f"{label}: anulada sem enunciado.")
                for key in ("enunciado", "texto"):
                    check_text(label, item.get(key), errors)
                check_figure(label, item.get("figura"), errors)
                if official and official[n - 1] != "NULA":
                    errors.append(f"{label}: anulada aqui, mas o gabarito oficial é {official[n - 1]}.")
                continue
            q = questions.get(item.get("questao"))
            if q is None:
                errors.append(f"{label}: questão {item.get('questao')} não existe.")
                continue
            if q["id"] in used:
                errors.append(f"{label}: questão usada duas vezes.")
            used.add(q["id"])
            check_alternatives(label, q["alternativas"], errors, required=True)
            if not str(q["enunciado"]).strip():
                errors.append(f"{label}: enunciado vazio.")
            if q["gabarito"] not in LETTERS:
                errors.append(f"{label}: gabarito inválido ({q['gabarito']}).")
            if official and official[n - 1] != q["gabarito"]:
                errors.append(f"{label}: gabarito {q['gabarito']} difere do oficial {official[n - 1]}.")
            if not any(f["caderno"] == cadernos and f["numero"] == n for f in q["fontes"]):
                errors.append(f"{label}: fontes não apontam para o caderno e número.")
            check_figure(label, q.get("figura"), errors)
            for key in ("enunciado", "texto"):
                check_text(label, q.get(key), errors)
            for letter, value in q["alternativas"].items():
                check_text(f"{label} {letter}", value, errors)
    for q_id in questions:
        if q_id not in used:
            errors.append(f"questão {q_id} não está em nenhuma prova.")
    return errors, items_total, annulled


def main(argv):
    gabaritos = load(argv[1]) if len(argv) > 1 else None
    errors, items, annulled = check(gabaritos)
    for error in errors:
        print(error)
    print(f"{items} itens, {annulled} anulados, {len(errors)} erros.")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
