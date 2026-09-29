#!/usr/bin/env python3
"""Tests de sync-agential-kit.py — scaffold per-repo de manifest/architecture (VIT-30 / K3b).

Sin dependencias externas: unittest + tmpdirs. Correr con:
    python3 scripts/test_sync_agential_kit.py

Los tests parchean REAL_ROOT/REPOS del módulo para operar sobre un repo de
prueba en un tmpdir: nunca tocan los repos reales del umbrella.
"""

import importlib.util
import json
import shutil
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / "sync-agential-kit.py"

# Token ZAI: nunca debe volver al código fuente (se lee en runtime de los
# settings del umbrella). Si reaparece acá, la fuente está contaminada.
TOKEN_ZAI = "__REDACTADO_ENV_ANTHROPIC_AUTH_TOKEN_PREFIJO__"


def load_module():
    spec = importlib.util.spec_from_file_location("sync_agential_kit", SCRIPT)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


class SyncAgentialKitTest(unittest.TestCase):
    def setUp(self):
        self.mod = load_module()
        self._old = (self.mod.REAL_ROOT, self.mod.REPOS)
        self.tmp = Path(tempfile.mkdtemp(prefix="vit30-sync-kit-"))
        self.repo = self.tmp / "repo-prueba"
        (self.repo / ".git").mkdir(parents=True)
        (self.repo / ".claude").mkdir()
        self.mod.REAL_ROOT = self.tmp
        self.mod.REPOS = ["repo-prueba"]

    def tearDown(self):
        self.mod.REAL_ROOT, self.mod.REPOS = self._old
        shutil.rmtree(self.tmp)

    def path(self, name: str) -> Path:
        return self.repo / ".claude" / name

    def test_scaffoldea_manifest_y_architecture_faltantes(self):
        self.assertEqual(self.mod.main(), 0)
        for name in ("manifest.yaml", "architecture.md"):
            self.assertTrue(self.path(name).exists(), f"falta scaffold de {name}")
            self.assertTrue(self.path(name).read_text().strip(), f"{name} vacío")

    def test_rerun_no_pisa_contenido_existente(self):
        self.mod.main()
        manifest = self.path("manifest.yaml")
        architecture = self.path("architecture.md")
        contenido_dueño = "# Editado por el dueño del repo\nproject:\n  name: repo-prueba\n"
        manifest.write_text(contenido_dueño)
        arch_dueño = architecture.read_text() + "\n## Nota del dueño\n"
        architecture.write_text(arch_dueño)
        mtime_manifest = manifest.stat().st_mtime_ns
        mtime_arch = architecture.stat().st_mtime_ns

        self.mod.main()

        self.assertEqual(manifest.read_text(), contenido_dueño)
        self.assertEqual(architecture.read_text(), arch_dueño)
        self.assertEqual(manifest.stat().st_mtime_ns, mtime_manifest)
        self.assertEqual(architecture.stat().st_mtime_ns, mtime_arch)

    def test_archivo_vacio_se_scaffoldea(self):
        self.mod.main()
        self.path("manifest.yaml").write_text("")
        self.mod.main()
        self.assertTrue(self.path("manifest.yaml").read_text().strip())

    def test_settings_json_se_regenera_en_cada_corrida(self):
        self.mod.main()
        settings_path = self.path("settings.json")
        settings_path.write_text("{}\n")
        self.mod.main()
        settings = json.loads(settings_path.read_text())
        self.assertIn("hooks", settings)
        self.assertTrue(self.path("skills").is_symlink())

    def test_settings_local_json_no_se_toca(self):
        local = self.path("settings.local.json")
        local.write_text('{"permisos": "personales"}\n')
        self.mod.main()
        self.assertEqual(local.read_text(), '{"permisos": "personales"}\n')

    def test_scaffold_es_solo_comentarios_marcado_con_discover_project(self):
        self.mod.main()
        for name in ("manifest.yaml", "architecture.md"):
            text = self.path(name).read_text()
            self.assertIn("discover-project", text, f"{name} no marca el flujo a seguir")
            for line in text.splitlines():
                if line.strip():
                    self.assertTrue(
                        line.lstrip().startswith("#"),
                        f"{name}: línea de contenido en scaffold: {line}",
                    )

    def test_docs_feedback_excluido_del_despliegue(self):
        self.assertNotIn("docs/feedback", self.mod.REPOS)

    def test_token_no_hardcodeado_en_fuente(self):
        self.assertNotIn(TOKEN_ZAI, SCRIPT.read_text())


if __name__ == "__main__":
    unittest.main()
