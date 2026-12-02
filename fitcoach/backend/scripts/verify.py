"""Prepara o ambiente e executa todas as verificações do backend.

Uso, dentro da pasta backend:  python scripts/verify.py

Cria o ambiente virtual .venv, instala as dependências, gera e aplica as
migrações, carrega o catálogo e roda os testes. Usa sempre o SQLite local,
mesmo que o .env aponte para outro banco. A saída completa fica em
verificacao.log.
"""

import os
import subprocess
import sys
import venv
from pathlib import Path

BACKEND = Path(__file__).resolve().parents[1]
VENV = BACKEND / ".venv"
LOG = BACKEND / "verificacao.log"
LOCAL_APPS = ["accounts", "exercises", "profiles", "workouts", "progress"]
MINIMUM_PYTHON = (3, 12)


def venv_python() -> str:
    folder, name = ("Scripts", "python.exe") if os.name == "nt" else ("bin", "python")
    return str(VENV / folder / name)


def clean_environment() -> dict:
    env = dict(os.environ)
    # Vazio tem prioridade sobre o .env: nada é alterado em bancos externos.
    env["DATABASE_URL"] = ""
    env["CACHE_URL"] = ""
    env["DJANGO_SETTINGS_MODULE"] = "config.settings.dev"
    env["PYTHONIOENCODING"] = "utf-8"
    return env


def run(title: str, arguments: list[str], log) -> bool:
    header = f"\n=== {title} ===\n$ python {' '.join(arguments)}\n"
    print(header, end="", flush=True)
    log.write(header)
    process = subprocess.Popen(
        [venv_python(), *arguments],
        cwd=BACKEND,
        env=clean_environment(),
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    for line in process.stdout:
        print(line, end="", flush=True)
        log.write(line)
    ok = process.wait() == 0
    result = f"--- {title}: {'OK' if ok else 'FALHOU'} ---\n"
    print(result, end="", flush=True)
    log.write(result)
    return ok


def main() -> int:
    if sys.version_info < MINIMUM_PYTHON:
        print("É necessário Python 3.12 ou mais recente.")
        return 1
    if not Path(venv_python()).exists():
        print("Criando o ambiente virtual .venv ...")
        venv.create(VENV, with_pip=True)

    # (título, argumentos, interrompe se falhar)
    steps = [
        ("Instalar dependências", ["-m", "pip", "install", "-r", "requirements/dev.txt"], True),
        ("Gerar migrações", ["manage.py", "makemigrations", *LOCAL_APPS], True),
        ("Conferir configuração", ["manage.py", "check"], True),
        ("Aplicar migrações", ["manage.py", "migrate", "--noinput"], True),
        ("Carregar catálogo", ["manage.py", "load_catalog"], True),
        ("Testes", ["-m", "pytest", "--ds=config.settings.test"], False),
        ("Análise de código", ["-m", "ruff", "check", "."], False),
    ]
    failures = []
    with LOG.open("w", encoding="utf-8") as log:
        for title, arguments, required in steps:
            if not run(title, arguments, log):
                failures.append(title)
                if required:
                    break
        summary = (
            f"\nRESULTADO: falhas em: {', '.join(failures)}\n"
            if failures
            else "\nRESULTADO: todas as etapas passaram.\n"
        )
        print(summary, end="")
        log.write(summary)
    print(f"Registro completo: {LOG}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
