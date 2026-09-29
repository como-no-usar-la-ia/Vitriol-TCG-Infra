#!/usr/bin/env python3
"""sync-agential-kit.py — Despliega el kit agencial del umbrella a cada repo git.

Kit compartido = hooks (enforcement real: pre-write.sh bloquea escritura de
código sin scope-guard) + skills (flujo scope-guard → pre-validate →
test-sample → contract-check → integration-gate). Viven UNA sola vez en la
raíz del umbrella; cada repo recibe:
  .claude/settings.json  → registra los hooks del kit (paths del HOST) + permisos base
  .claude/skills         → symlink al skills/ del umbrella (cero duplicación)
  .claude/settings.local.json NO se toca (permisos personales del agente/usuario).

Contexto per-repo (K0.1): manifest/architecture ya NO se generan desde la raíz
(el manifest del umbrella está deprecado como fuente; se elimina en K6). Este
script solo scaffold-ea placeholders si al repo le faltan:
  .claude/manifest.yaml    → mapa del repo (structure, commands, contracts, ...)
  .claude/architecture.md  → abstracciones del repo
El dueño de cada repo los completa con el flujo discover-project (K2), que
verifica cada sección contra el código real.

Idempotente: re-ejecutar regenera settings.json y recrea el symlink; los
placeholders existentes o ya completados por el dueño NUNCA se pisan.

El env del kit (routing ZAI/GLM) se lee en runtime del settings.json del
umbrella: el token no vive en este script.

Corre igual desde el host (/home/desarrollador/...) o desde el contenedor Hermes
(/workspace/...): detecta por dónde ve el kit.
"""

import json
import os
import shutil
import sys
from pathlib import Path

# Raíz del umbrella: path del HOST (donde corre Claude Code) y del contenedor
HOST_ROOT = Path("/home/desarrollador/workspace/desarrollosPersonales/ProyectoMagicTCG")
CONTAINER_ROOT = Path("/workspace/desarrollosPersonales/ProyectoMagicTCG")

if (CONTAINER_ROOT / ".claude" / "hooks").is_dir():
    # Corriendo en el contenedor: FS compartido, pero settings debe llevar
    # el path del HOST (Claude Code corre en la Notebook).
    REAL_ROOT = CONTAINER_ROOT
    SETTINGS_KIT_PATH = HOST_ROOT / ".claude"
elif (HOST_ROOT / ".claude" / "hooks").is_dir():
    REAL_ROOT = HOST_ROOT
    SETTINGS_KIT_PATH = HOST_ROOT / ".claude"
else:
    print(f"ERROR: kit no encontrado en {HOST_ROOT} ni {CONTAINER_ROOT}", file=sys.stderr)
    sys.exit(1)

# Repos git del umbrella (enumerados empíricamente; docs/feedback queda fuera:
# repo personal externo, remote github.com/usuario-ejemplo/FeebackMTCG)
REPOS = [
    "ci-templates",
    "frontend",
    "infra",
    "microservices/auth",
    "microservices/bff",
    "microservices/catalog",
    "microservices/ingest",
    "microservices/library",
    "microservices/ocr",
    "microservices/rules",
    "microservices/search",
    "microservices/social",
    "microservices/vector",
    "mobile",
    "packages/events",
    "packages/mtcg-common",
    "packages/mtcg-common-security",
    "packages/mtcg-common-tests",
    "packages/mtcg-nats-common",
]

# Permisos base comunes (solo lectura/análisis/ejecución de tests; sin destructivos)
BASE_PERMS = [
    "Bash(git:*)",
    "Bash(grep:*)",
    "Bash(tree:*)",
    "Bash(wc:*)",
    "Bash(find:*)",
    "Bash(ls:*)",
    "Bash(echo:*)",
    "Bash(sort:*)",
    "Bash(sed:*)",
    "Bash(awk:*)",
    "Bash(cat:*)",
    "Bash(head:*)",
    "Bash(tail:*)",
    "Bash(source:*)",
    "Bash(cd:*)",
    "Bash(pwd:*)",
    "Bash(python3:*)",
    "Bash(python:*)",
    "Bash(pip install:*)",
    "Bash(pip show:*)",
]


# Placeholders per-repo (K0.1): solo comentarios; el dueño completa con discover-project
SEED_MANIFEST = """\
# .claude/manifest.yaml — mapa del repo para el workflow agencial (kit per-repo, K0.1).
#
# PLACEHOLDER generado por sync-agential-kit.py (K3b): completalo con el flujo
# discover-project (skill del kit, K2), que llena cada sección verificando contra
# el código real de ESTE repo. Semántica per-repo: contracts solo del propio repo
# (decisión K0.2 del board).
#
# Secciones esperadas:
#   project:      name, lang, monorepo, code_extensions
#   structure:    compose_dir, migrations_dir, services_dir, scripts_dir, ...
#   commands:     start, test_all, test_unit, lint, migrations_apply, validate, ...
#   dependencies: manager, venv_activation, install_cmd, note
#   commits:      flags, format, types, max_subject_length, grouping_hint
#   repos:        paths git que integran el repo
#   testing:      mock_policy, mock_allowed, mock_forbidden, counts, note
#   contracts:    produces / references (solo contratos que ESTE repo publica)
#   boundaries:   forbidden_actions, cross_repo
#
# Borrá este encabezado al completar el manifest real.
"""

SEED_ARCHITECTURE = """\
# .claude/architecture.md — abstracciones del repo (kit per-repo, K0.1).
#
# PLACEHOLDER generado por sync-agential-kit.py (K3b): completalo con el flujo
# discover-project (skill del kit, K2).
#
# Debe documentar las abstracciones que el código de ESTE repo ofrece a una
# sesión nueva: módulos clave y su rol, patrones de extensión, decisiones no
# obvias y anti-patrones a evitar. Objetivo: que cualquier agente reutilice
# estas abstracciones en vez de reinventarlas o duplicarlas.
#
# Borrá este encabezado al completar el documento real.
"""


def load_kit_env() -> dict:
    """Lee el env del kit (routing ZAI/GLM) del settings.json del umbrella.

    Única fuente del token: el settings del umbrella. Así una rotación de
    credenciales no exige tocar este script (K3b).
    """
    settings_path = SETTINGS_KIT_PATH / "settings.json"
    try:
        return json.loads(settings_path.read_text()).get("env", {})
    except (OSError, ValueError) as exc:
        print(
            f"WARNING: no pude leer env de {settings_path} ({exc}); "
            "los settings de los repos saldrán sin env",
            file=sys.stderr,
        )
        return {}


def hook_entry(script: str) -> dict:
    return {
        "type": "command",
        "command": str(SETTINGS_KIT_PATH / "hooks" / script),
    }


def build_settings() -> dict:
    return {
        "env": load_kit_env(),
        "permissions": {"allow": BASE_PERMS},
        "hooks": {
            "SessionStart": [
                {
                    "matcher": "startup|resume|compact",
                    "hooks": [hook_entry("session-start.sh")],
                }
            ],
            "UserPromptSubmit": [
                {"hooks": [hook_entry("reset-scope-guard.sh")]}
            ],
            "PreToolUse": [
                {"matcher": "Write|Edit", "hooks": [hook_entry("pre-write.sh")]}
            ],
            "PostToolUse": [
                {"matcher": "Write|Edit", "hooks": [hook_entry("post-write-reminder.sh")]}
            ],
        },
    }


def scaffold_placeholder(path: Path, seed: str) -> bool:
    """Escribe el placeholder solo si el archivo falta o está vacío.

    Idempotencia (K3b): un placeholder o manifest/architecture ya completado
    por el dueño nunca se pisa ni se reescribe (ni siquiera con igual contenido).
    """
    if path.exists() and path.read_text().strip():
        return False
    path.write_text(seed)
    return True


def main() -> int:
    print(f"Kit raíz (FS local):  {REAL_ROOT / '.claude'}")
    print(f"Path en settings (host): {SETTINGS_KIT_PATH}")
    print()
    ok = skip = 0
    for repo in REPOS:
        repo_dir = REAL_ROOT / repo
        if not (repo_dir / ".git").exists():
            print(f"SKIP  {repo} (no es repo git o no existe)")
            skip += 1
            continue

        claude_dir = repo_dir / ".claude"
        claude_dir.mkdir(exist_ok=True)

        # 1. settings.json (semanilla controlada: regenerado de cero cada corrida)
        settings_path = claude_dir / "settings.json"
        settings_path.write_text(json.dumps(build_settings(), indent=2) + "\n")

        # 2. skills → symlink al kit del umbrella (path visible desde el host)
        skills_link = claude_dir / "skills"
        if skills_link.is_symlink():
            skills_link.unlink()
        elif skills_link.is_dir():
            shutil.rmtree(skills_link)
        elif skills_link.exists():
            skills_link.unlink()
        os.symlink(str(SETTINGS_KIT_PATH / "skills"), str(skills_link))

        # 3. manifest/architecture per-repo (K0.1): scaffold solo si falta o está vacío
        scaffolds = [
            name
            for name, seed in (
                ("manifest.yaml", SEED_MANIFEST),
                ("architecture.md", SEED_ARCHITECTURE),
            )
            if scaffold_placeholder(claude_dir / name, seed)
        ]

        detalle = "settings.json + skills→symlink"
        if scaffolds:
            detalle += f" + scaffold {', '.join(scaffolds)}"
        print(f"OK    {repo} ({detalle})")
        ok += 1

    print()
    print(f"Listo: {ok} repos con kit, {skip} skips.")
    print("Nota: .claude/ queda untracked en cada repo hasta que su dueño lo commitee.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
