#!/usr/bin/env python3
"""Cria as pastas android/ e ios/ e aplica as configurações do FitCoach.

Uso, dentro de mobile/:  python3 tool/setup_platforms.py
Pode ser executado mais de uma vez sem duplicar configurações.
"""

import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APP_NAME = "FitCoach"
INTERNET = '<uses-permission android:name="android.permission.INTERNET"/>'


def set_attribute(xml: str, tag: str, name: str, value: str) -> str:
    """Define um atributo na primeira ocorrência da tag de abertura."""
    match = re.search(rf"<{tag}\b[^>]*?(?=/?>)", xml)
    if match is None:
        raise ValueError(f"Tag <{tag}> não encontrada.")
    block = match.group(0)
    existing = re.compile(rf'{re.escape(name)}="[^"]*"')
    if existing.search(block):
        updated = existing.sub(f'{name}="{value}"', block)
    else:
        updated = block.replace(f"<{tag}", f'<{tag}\n        {name}="{value}"', 1)
    return xml[: match.start()] + updated + xml[match.end() :]


def add_permission(xml: str) -> str:
    if "android.permission.INTERNET" in xml:
        return xml
    updated, count = re.subn(r"(<manifest\b[^>]*>)", rf"\1\n    {INTERNET}", xml, count=1)
    if count != 1:
        raise ValueError("Tag <manifest> não encontrada.")
    return updated


def patch_main_manifest(xml: str) -> str:
    xml = add_permission(xml)
    xml = set_attribute(xml, "application", "android:label", APP_NAME)
    # Sem backup automático: tokens e dados de saúde ficam só no aparelho.
    return set_attribute(xml, "application", "android:allowBackup", "false")


def patch_debug_manifest(xml: str) -> str:
    """HTTP sem criptografia somente em desenvolvimento."""
    if "<application" not in xml:
        end = xml.rfind("</manifest>")
        if end < 0:
            raise ValueError("Fim de <manifest> não encontrado.")
        xml = f'{xml[:end]}    <application android:usesCleartextTraffic="true"/>\n{xml[end:]}'
        return xml
    return set_attribute(xml, "application", "android:usesCleartextTraffic", "true")


def patch_info_plist(plist: str) -> str:
    plist, count = re.subn(
        r"(<key>CFBundleDisplayName</key>\s*<string>)[^<]*(</string>)",
        rf"\g<1>{APP_NAME}\g<2>",
        plist,
    )
    additions = ""
    if count == 0:
        additions += f"\t<key>CFBundleDisplayName</key>\n\t<string>{APP_NAME}</string>\n"
    if "NSAppTransportSecurity" not in plist:
        # Libera apenas endereços da rede local, para testar no aparelho.
        additions += (
            "\t<key>NSAppTransportSecurity</key>\n\t<dict>\n"
            "\t\t<key>NSAllowsLocalNetworking</key>\n\t\t<true/>\n\t</dict>\n"
        )
    if not additions:
        return plist
    end = plist.rfind("</dict>")
    if end < 0:
        raise ValueError("Info.plist sem dicionário.")
    return plist[:end] + additions + plist[end:]


def patch_file(path: Path, patch) -> None:
    if not path.exists():
        raise FileNotFoundError(f"Arquivo esperado não existe: {path}")
    path.write_text(patch(path.read_text(encoding="utf-8")), encoding="utf-8")
    print(f"configurado: {path.relative_to(ROOT)}")


def main() -> int:
    flutter = shutil.which("flutter")
    if flutter is None:
        print("Flutter não encontrado no PATH. Instale o Flutter 3.50 ou mais novo.")
        return 1
    had_test = (ROOT / "test" / "widget_test.dart").exists()
    subprocess.run(
        [
            flutter,
            "create",
            "--platforms=android,ios",
            "--org",
            "br.com.fitcoach",
            "--project-name",
            "fitcoach",
            ".",
        ],
        cwd=ROOT,
        check=True,
    )
    if not had_test:
        # Teste de exemplo do modelo, que não combina com este app.
        (ROOT / "test" / "widget_test.dart").unlink(missing_ok=True)
    android = ROOT / "android" / "app" / "src"
    patch_file(android / "main" / "AndroidManifest.xml", patch_main_manifest)
    patch_file(android / "debug" / "AndroidManifest.xml", patch_debug_manifest)
    patch_file(ROOT / "ios" / "Runner" / "Info.plist", patch_info_plist)
    print("Plataformas prontas.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
