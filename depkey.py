#!/usr/bin/env python3
"""按 .d 里的真实头文件依赖算对象缓存 key，避免改一个 .h 就全量重编。"""
import hashlib
import json
import os
import shutil
import sys


def sha(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def parse_dep(path):
    text = open(path, "r", encoding="utf-8", errors="replace").read()
    text = text.replace("\\\n", " ")
    if ":" in text:
        text = text.split(":", 1)[1]
    return [p for p in text.split() if p and not p.endswith("\\")]


def dep_paths(src, deps):
    src = os.path.abspath(src)
    return sorted({
        os.path.abspath(x) for x in deps
        if os.path.abspath(x) != src and not x.endswith(".pch")
    })


def make_key(src, deps, pchid, opt, target, ccid):
    src = os.path.abspath(src)
    src_hash = sha(src)
    rows = []
    for p in dep_paths(src, deps):
        if not os.path.exists(p):
            return None
        rows.append([p, sha(p)])
    payload = json.dumps(
        [src_hash, rows, pchid, opt, target, ccid],
        separators=(",", ":"),
        sort_keys=True,
    )
    return hashlib.sha256(payload.encode()).hexdigest()


def main():
    mode = sys.argv[1]
    if mode == "check":
        src, depfile, pchid, opt, target, ccid, cache, lst = sys.argv[2:10]
        if not os.path.exists(depfile):
            return 1
        deps = parse_dep(depfile)
        key = make_key(src, deps, pchid, opt, target, ccid)
        if key and os.path.exists(os.path.join(cache, key + ".o")):
            with open(lst, "w") as f:
                f.write("\n".join(dep_paths(src, deps)) + "\n")
            print(key)
            return 0
        return 1
    if mode == "save":
        src, depfile, stored, pchid, opt, target, ccid, cache = sys.argv[2:10]
        key = make_key(src, parse_dep(depfile), pchid, opt, target, ccid)
        if not key:
            return 1
        os.makedirs(os.path.dirname(stored), exist_ok=True)
        shutil.copyfile(depfile, stored)
        with open(stored + ".lst", "w") as f:
            f.write("\n".join(dep_paths(src, parse_dep(depfile))) + "\n")
        print(key)
        return 0
    return 2


if __name__ == "__main__":
    sys.exit(main())
