#!/usr/bin/env python3
"""База інфрачервоних пультів одним архівом для пакета ir: python tools/irdb.py [архів репозиторію .zip]

Джерело — https://github.com/Lucaslhm/Flipper-IRDB (CC0: можна копіювати й змінювати). Без _Converted_ — це автоматично
перетворені з інших баз дублі, 7 із 9 тисяч файлів. Результат — extra/irdb.zip: ВИД/МАРКА/ПУЛЬТ.ir, пристрій качає його цілком
на картку й дістає одну марку. Архів відтворюваний: та сама база — той самий файл.
"""
import hashlib
import io
import os
import re
import sys
import urllib.request
import zipfile

URL = "https://codeload.github.com/Lucaslhm/Flipper-IRDB/zip/refs/heads/main"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "extra", "irdb.zip")
MAX = 64 * 1024  # один пульт; більші — сотні сирих сигналів, на пристрої не відкриються


def clean(part):
    """Частина шляху, яку прийме FAT: без заборонених знаків, крапок і пробілів у кінці"""
    return re.sub(r'[\\/:*?"<>|\x00-\x1f]', "_", part).strip().rstrip(". ") or "_"


def main():
    if len(sys.argv) > 1:
        src = zipfile.ZipFile(sys.argv[1])
    else:
        with urllib.request.urlopen(URL, timeout=60) as r:
            src = zipfile.ZipFile(io.BytesIO(r.read()))
    files, skipped, seen = {}, 0, set()
    for i in src.infolist():
        p = i.filename.split("/")[1:]  # перша — Flipper-IRDB-main
        if len(p) < 2 or not p[-1].lower().endswith(".ir") or p[0].startswith("_"):
            continue
        text = src.read(i).decode("utf-8", "replace").replace("\r\n", "\n")
        # ВИД/МАРКА/[підтеки...]/ПУЛЬТ — підтеки стають частиною назви; без марки — "Other"
        name = "_".join(p[2:]) if len(p) > 2 else p[1]
        path = "/".join(clean(x) for x in (p[0], p[1] if len(p) > 2 else "Other", name[:-3])) + ".ir"
        body = "\n".join(l.rstrip() for l in text.split("\n") if l.strip() and not l.startswith("#")) + "\n"
        digest = (path.rsplit("/", 1)[0], hashlib.sha256(body.encode()).digest())
        if len(body) > MAX or "name:" not in body or digest in seen or path.lower() in files:
            skipped += 1
            continue
        seen.add(digest)
        files[path.lower()] = path, body.encode()
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with zipfile.ZipFile(OUT, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for k in sorted(files):
            path, body = files[k]
            z.writestr(zipfile.ZipInfo(path, (2026, 1, 1, 0, 0, 0)), body, zipfile.ZIP_DEFLATED, 9)
    print(f"{len(files)} пультів, пропущено {skipped}; {os.path.getsize(OUT)} байт -> {OUT}")


if __name__ == "__main__":
    main()
