#!/usr/bin/env python3
"""Зібрати репозиторій пакетів nilka: python tools/build.py

packages/NAME/install.lua (+ app/, bin/ ...) -> pkgs/NAME-VERSION.zip і index.lua у корені.
Архіви відтворювані (фіксовані дати й порядок): незмінний пакет дає той самий zip і sha256.
Пристрій бере BASE/index.lua, пакет — BASE/<file>; BASE — рядок у /etc/pkg/sources.list.
"""
import hashlib
import os
import re
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "packages")
OUT = os.path.join(ROOT, "pkgs")
STAMP = (2026, 1, 1, 0, 0, 0)


def lua_str(src, key):
    m = re.search(r'\b' + key + r'\s*=\s*"((?:[^"\\]|\\.)*)"', src) or \
        re.search(r"\b" + key + r"\s*=\s*'((?:[^'\\]|\\.)*)'", src)
    return m.group(1).encode().decode("unicode_escape").encode("latin-1").decode("utf-8") if m else None


def lua_text(src, key):
    """Рядок або {en = "...", uk = "..."} -> str | dict"""
    m = re.search(r'\b' + key + r'\s*=\s*\{([^}]*)\}', src)
    if m:
        body = m.group(1)
        return {k: lua_str(body, k) for k in re.findall(r'\b(\w+)\s*=', body) if lua_str(body, k) is not None}
    return lua_str(src, key)


def lua_list(src, key):
    m = re.search(r'\b' + key + r'\s*=\s*\{([^}]*)\}', src)
    return re.findall(r'"([^"]*)"', m.group(1)) if m else []


def q(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def lua_value(v):
    if isinstance(v, dict):
        return "{ " + ", ".join(f"{k} = {q(x)}" for k, x in sorted(v.items())) + " }"
    if isinstance(v, list):
        if not v:
            return "{}"
        return "{ " + ", ".join(q(x) for x in v) + " }"
    if isinstance(v, int):
        return str(v)
    return q(v)


def permissions(files, pdir):
    """Що просять скрипти: @permission з коментарів на початку кожного .lua; скрипт оболонки — shell (як pkg.cpp, readNeeds)"""
    out = []
    for p in files:
        rel = os.path.relpath(p, pdir).replace(os.sep, "/")
        if rel == "install.lua":
            continue
        low = rel.lower()
        if low.endswith(".sh") or (rel.startswith("bin/") and not low.endswith(".lua")):
            names = ["shell"]
        elif low.endswith(".lua"):
            names = []
            for line in open(p, encoding="utf-8-sig").read().splitlines()[:200]:
                line = line.strip()
                if not line or line.startswith("#!"):
                    continue
                if not line.startswith("--"):
                    break
                m = re.match(r"--\s*@permission\s+([a-z0-9._]+)", line)
                if m:
                    names.append(m.group(1))
        else:
            continue
        out += [n for n in names if n not in out]
    return sorted(set(out))


def build(pdir):
    src = open(os.path.join(pdir, "install.lua"), encoding="utf-8").read()
    name, version = lua_str(src, "name"), lua_str(src, "version")
    if not name or not version:
        sys.exit(f"{pdir}: name/version not found in install.lua")
    files = []
    for root, dirs, names in os.walk(pdir):
        dirs[:] = sorted(d for d in dirs if not d.startswith("."))
        for f in sorted(names):
            if f.startswith(".") or f.endswith((".state", ".config")):
                continue
            files.append(os.path.join(root, f))
    zname = f"{name}-{version}.zip"
    zpath = os.path.join(OUT, zname)
    with zipfile.ZipFile(zpath, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for p in files:
            info = zipfile.ZipInfo(os.path.relpath(p, pdir).replace(os.sep, "/"), STAMP)
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o644 << 16
            z.writestr(info, open(p, "rb").read(), compresslevel=9)
    data = open(zpath, "rb").read()
    entry = {"name": name, "version": version, "file": "pkgs/" + zname,
             "size": len(data), "sha256": hashlib.sha256(data).hexdigest()}
    for k in ("title", "desc"):
        v = lua_text(src, k)
        if v:
            entry[k] = v
    author = lua_str(src, "author")
    if author:
        entry["author"] = author
    kind = lua_str(src, "kind")  # app (типово) | theme | lib — для фільтрів у «Пакетах»
    if kind:
        entry["kind"] = kind
    deps = lua_list(src, "depends")
    if deps:
        entry["depends"] = deps
    req = lua_list(src, "requires")
    if req:
        entry["requires"] = req
    entry["permissions"] = permissions(files, pdir)
    root = lua_text(src, "root")
    if root:
        entry["root"] = root
    print(f"{zname}: {len(files)} files, {len(data)} bytes")
    return entry


def main():
    os.makedirs(OUT, exist_ok=True)
    entries = [build(os.path.join(SRC, d)) for d in sorted(os.listdir(SRC))
               if os.path.isfile(os.path.join(SRC, d, "install.lua"))]
    keep = {os.path.basename(e["file"]) for e in entries}
    for f in os.listdir(OUT):  # старі версії
        if f.endswith(".zip") and f not in keep:
            os.remove(os.path.join(OUT, f))
    order = ["name", "version", "kind", "title", "desc", "author", "depends", "requires", "permissions", "root", "file", "size", "sha256"]
    lines = ["-- Індекс репозиторію пакетів nilka (згенеровано tools/build.py — не редагувати вручну)",
             "return {", '    name = "nilka_pkgs",', "    packages = {"]
    for e in entries:
        lines.append("        {")
        for k in order:
            if k in e:
                lines.append(f"            {k} = {lua_value(e[k])},")
        lines.append("        },")
    lines += ["    },", "}", ""]
    open(os.path.join(ROOT, "index.lua"), "w", encoding="utf-8", newline="\n").write("\n".join(lines))
    print(f"index.lua: {len(entries)} packages")


if __name__ == "__main__":
    main()
