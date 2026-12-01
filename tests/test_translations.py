#!/usr/bin/env python3
"""Validate the bundled Plasma applet translations."""

import gettext
import json
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
DOMAIN = "plasma_applet_io.github.cpufreq.plasma"
PO = ROOT / "translate/de.po"
MO = ROOT / "contents/locale/de/LC_MESSAGES" / f"{DOMAIN}.mo"
failures = []


def check(name, condition, detail=""):
    if condition:
        print(f"PASS {name}" + (f" ({detail})" if detail else ""))
    else:
        failures.append(name)
        print(f"FAIL {name}" + (f" ({detail})" if detail else ""))


def unescape(value):
    return json.loads('"' + value + '"')


def i18n_strings():
    strings = set()
    # QML strings use i18n(); strings assembled in QML JavaScript modules
    # pass the QML translator into tr(). Both are catalog entries.
    pattern = re.compile(r'(?:i18n|tr)\("((?:\\.|[^"\\])*)"')
    for path in sorted((ROOT / "contents").rglob("*")):
        if path.suffix not in (".qml", ".js"):
            continue
        for match in pattern.finditer(path.read_text()):
            strings.add(unescape(match.group(1)))
    return strings


def po_entries():
    text = PO.read_text()
    pattern = re.compile(r'^msgid "((?:\\.|[^"\\])*)"\nmsgstr "((?:\\.|[^"\\])*)"$', re.MULTILINE)
    return [(unescape(msgid), unescape(msgstr)) for msgid, msgstr in pattern.findall(text) if msgid]


def main():
    check("po.exists", PO.is_file())
    check("mo.exists", MO.is_file())
    if not PO.is_file() or not MO.is_file():
        print("TRANSLATION_RESULT=FAIL")
        return 1

    po_text = PO.read_text()
    check("po.language", re.search(r'^"Language: de\\n"$', po_text, re.MULTILINE) is not None)
    check("po.no-fuzzy", "#, fuzzy" not in po_text)

    entries = po_entries()
    by_id = dict(entries)
    check("po.entries", len(by_id) > 0, f"{len(by_id)} entries")
    check("po.all-translated", all(msgstr for _, msgstr in entries))
    check("mo.path", MO.relative_to(ROOT).as_posix() == f"contents/locale/de/LC_MESSAGES/{DOMAIN}.mo")

    source = i18n_strings()
    translated = set(by_id)
    check("catalog.covers-source", source == translated,
          f"source={len(source)} catalog={len(translated)}")
    if source != translated:
        print("missing:", sorted(source - translated))
        print("extra:", sorted(translated - source))

    msgfmt = shutil.which("msgfmt")
    check("msgfmt.available", msgfmt is not None)
    if msgfmt:
        with tempfile.TemporaryDirectory(prefix="cpufreq-translation-") as temp:
            result = subprocess.run(
                [msgfmt, "--check", "-o", str(pathlib.Path(temp) / f"{DOMAIN}.mo"), str(PO)],
                text=True,
                capture_output=True,
            )
            if result.stdout.strip():
                print(result.stdout.rstrip())
            if result.stderr.strip():
                print(result.stderr.rstrip())
            check("msgfmt.check", result.returncode == 0)

    try:
        with MO.open("rb") as handle:
            translation = gettext.GNUTranslations(handle)
    except Exception as exc:
        check("mo.load", False, str(exc))
        print("TRANSLATION_RESULT=FAIL")
        return 1
    check("mo.load", True)

    expected = {
        "Information": "Informationen",
        "General": "Allgemein",
        "Profiles": "Profile",
        "CPU Frequency": "CPU-Frequenz",
        "IRQBALANCE DETECTED. READ INFORMATION IN THE SETTINGS AREA":
            "IRQBALANCE\u00a0ERKANNT. LESEN SIE DIE INFORMATIONEN IM EINSTELLUNGSBEREICH",
        "This page explains what each part of the widget does. Monitoring works without administrator rights; changes to the CPU or irqbalance use the installed helper and may ask for administrator approval.":
            "Diese Seite erklärt, was die einzelnen Teile des Widgets tun. Die Überwachung funktioniert ohne Administratorrechte; Änderungen an der CPU oder an irqbalance verwenden den installierten Helfer und können eine Administratorgenehmigung anfordern.",
        "Settings applied": "Einstellungen angewendet",
        "Enable CPU controls…": "CPU-Steuerung aktivieren…",
        "Core %1": "Kern %1",
    }
    for msgid, msgstr in expected.items():
        actual = translation.gettext(msgid)
        check(f"mo.translation.{msgid[:28]}", actual == msgstr, actual)

    if failures:
        print(f"TRANSLATION_RESULT=FAIL failures={len(failures)}")
        return 1
    print("TRANSLATION_RESULT=PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
