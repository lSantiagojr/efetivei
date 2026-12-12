import io
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from tempfile import TemporaryDirectory

from check_architecture import check, main

UI = "lib/features/study/ui/home.dart"


class ArchitectureTest(unittest.TestCase):
    def test_platform(self):
        self.assertFalse(list(check("lib/core/platform/files_native.dart", "import 'dart:io';")))
        for library in ("io", "ffi", "html", "js_interop"):
            self.assertTrue(list(check(UI, f"import 'dart:{library}';")))
        self.assertFalse(list(check(UI, "// import 'dart:io';")))

    def test_violations(self):
        for snippet in (
            "import 'package:drift/drift.dart';",
            'import "../../../core/db/app.dart";',
            "db.insert(row);", "studyRepository.saveItem(item);",
            "Supabase.instance.client;", "Colors.red", "Color(0xff000000)",
            "GoogleFonts.lato()", "fontFamily: 'Arial'",
            'fontFamilyFallback: const ["Arial"]',
        ):
            with self.subTest(snippet=snippet):
                issues = list(check(UI, "\n" + snippet))
                self.assertEqual(len(issues), 1)
                self.assertIn(":2:", issues[0])

    def test_valid_ui(self):
        source = """
        // Colors.red
        /* db.delete(x); */
        final help = 'Use Color(0) or db.insert()';
        final color = Theme.of(context).colorScheme.primary;
        studyRepository.watchAll();
        actions.saveItem(item);
        """
        self.assertFalse(list(check(UI, source)))

    def test_theme(self):
        self.assertFalse(list(check("lib/app/theme/light.dart", "Colors.blue")))

    def test_clock(self):
        issues = check("lib/features/x/domain/x.dart", "Random(); DateTime.now();")
        self.assertEqual(len(list(issues)), 2)

    def test_separate_tables(self):
        source = """
        class A extends Table { void f() {} TextColumn get id => text()(); }
        class B extends Table with SyncColumns {}
        class C extends Table {
          get id => x; get createdAt => x; get updatedAt => x; get deletedAt => x;
        }
        """
        issues = list(check("lib/core/db/tables.dart", source))
        self.assertEqual(len(issues), 1)
        self.assertIn("createdAt, updatedAt, deletedAt", issues[0])

    def test_exit_codes(self):
        with TemporaryDirectory() as temp, redirect_stdout(io.StringIO()):
            root = Path(temp)
            folder = root / "lib"
            folder.mkdir()
            (folder / "x.g.dart").write_text("Colors.red")
            self.assertEqual(main(root), 2)
            file = folder / "main.dart"
            file.write_text("void main() {}")
            self.assertEqual(main(root), 0)
            file.write_text("final x = Colors.blue;")
            self.assertEqual(main(root), 1)


if __name__ == "__main__":
    unittest.main()
