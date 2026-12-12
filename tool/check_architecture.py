"""Verificação estática de padrões no Dart escrito à mão."""
import re
import sys
from pathlib import Path

TOKEN = re.compile(
    r"""//[^\n]*|/\*.*?\*/|r?'''.*?'''|""" +
    r'''r?""".*?"""|r?"(?:\\.|[^"\\])*"|r?'(?:\\.|[^'\\])*' ''',
    re.S | re.X,
)


def mask(match):
    value = re.sub(r"[^\n]", " ", match[0])
    return value if match[0].startswith("/") else '"' + value[1:]


def check(path, source):
    code = TOKEN.sub(mask, source)

    def report(pos, message):
        line = source.count("\n", 0, pos) + 1
        return f"{path}:{line}: {message}"

    def scan(pattern, message):
        for match in re.finditer(pattern, code):
            yield report(match.start(), message)

    for directive in re.finditer(r'\b(?:import|export)\s+(?=")', code):
        if re.search(r"/platform/[^/]+_(native|web)\.dart$", path):
            continue
        if re.match(r"""['"]dart:(io|ffi|html|js|js_interop|ui_web)['"]""", source[directive.end():]):
            yield report(directive.start(), "Isole APIs de plataforma em adaptadores com importação condicional.")

    if not path.startswith("lib/app/theme/") and path != "lib/app/theme.dart":
        yield from scan(
            r"\b(?:Colors|CupertinoColors|GoogleFonts)\s*\.|"
            r"\b(?:MaterialColor|Color)(?:\.\w+)?\s*\(|"
            r'\bfontFamily(?:Fallback)?\s*:\s*(?:const\s*)?\[?\s*"',
            "Use o tema para cores e fontes.",
        )

    if "/ui/" in path or path.startswith("lib/app/"):
        for match in re.finditer(r'\b(?:import|export)\s+(?=")', code):
            uri = re.match(r"""['"]([^'"]+)""", source[match.end():])
            if uri and re.search(
                r"^package:(?:drift|supabase_flutter|supabase|sqflite)/|"
                r"(?:^|/)core/db/", uri[1]
            ):
                yield report(match.start(), "A interface não deve importar o banco.")
        yield from scan(
            r"\b(?:Supabase\.instance|(?:db|database|dao|supabase)\s*\.)|"
            r"\b\w*(?:Repository|Repo|repository|repo)\s*\.\s*"
            r"(?:save|insert|update|delete|upsert|create|remove)\w*\s*\(",
            "Use ações para gravar e repositórios para consultar.",
        )

    if "/domain/" in path or path.startswith("lib/core/actions/"):
        yield from scan(r"\b(?:DateTime\.now|Random)\s*\(", "Injete relógio e aleatoriedade.")

    for table in re.finditer(r"\bclass\s+\w+\s+extends\s+(?:\w+\.)?Table\b([^{]*)\{", code):
        if re.search(r"\bwith\b[^{}]*\bSyncColumns\b", table[1]):
            continue
        depth = 1
        end = table.end()
        while depth and end < len(code):
            depth += (code[end] == "{") - (code[end] == "}")
            end += 1
        body = code[table.end():end]
        missing = [name for name in ("id", "createdAt", "updatedAt", "deletedAt")
                   if not re.search(rf"\bget\s+{name}\b", body)]
        if missing:
            yield report(table.start(), "Colunas ausentes: " + ", ".join(missing))


def main(root):
    count = errors = 0
    for file in sorted((root / "lib").rglob("*.dart")):
        if file.name.endswith((".g.dart", ".freezed.dart")):
            continue
        count += 1
        path = file.relative_to(root).as_posix()
        for issue in check(path, file.read_text(encoding="utf-8")):
            print(issue)
            errors += 1
    print(f"{count} arquivos Dart verificados, {errors} ocorrências.")
    if not count:
        print("Sem código para validar.")
        return 2
    return int(errors > 0)


if __name__ == "__main__":
    sys.exit(main(Path(__file__).resolve().parents[1]))
