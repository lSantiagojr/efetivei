import tempfile
import unittest
from pathlib import Path

from web_sw_assets import check, generate


class WebAssetsTest(unittest.TestCase):
    def test_generation_and_missing_file(self):
        with tempfile.TemporaryDirectory() as directory:
            build = Path(directory)
            worker = build / "sw.js"
            worker.write_text(
                "/* WEB_VERSION_START */ null /* WEB_VERSION_END */\n"
                "/* WEB_ASSETS_START */ [] /* WEB_ASSETS_END */",
                encoding="utf-8",
            )
            for name in ("index.html", "flutter_bootstrap.js", "main.dart.js", "manifest.json"):
                (build / name).write_text(name, encoding="utf-8")
            asset = build / "assets/assets/catalogo/new.json"
            asset.parent.mkdir(parents=True)
            asset.write_text("[]", encoding="utf-8")
            self.assertEqual(generate(build), 5)
            original = worker.read_text(encoding="utf-8")
            self.assertIn("assets/assets/catalogo/new.json", original)
            self.assertIn('"optional": true', original)
            self.assertEqual(generate(build), 5)
            self.assertEqual(worker.read_text(encoding="utf-8"), original)
            asset.unlink()
            with self.assertRaisesRegex(ValueError, "new.json"):
                check(build)


if __name__ == "__main__":
    unittest.main()
