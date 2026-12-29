#!/usr/bin/env python3
"""把 `xcrun xcresulttool export attachments` 导出的附件按 manifest.json 里的
suggestedHumanReadableName 重命名（复制到目录根部），失败也不影响流程。
"""
import json
import os
import re
import shutil
import sys


def safe(s: str) -> str:
    s = re.sub(r"[^0-9A-Za-z\u4e00-\u9fff._-]+", "_", s).strip("_")
    return s or "shot"


def main() -> None:
    base = sys.argv[1] if len(sys.argv) > 1 else "."
    if not os.path.isdir(base):
        print("screens dir not found:", base)
        return
    used = set()
    for root, _dirs, files in os.walk(base):
        if "manifest.json" not in files:
            continue
        try:
            data = json.load(open(os.path.join(root, "manifest.json"), encoding="utf-8"))
        except Exception as e:  # noqa: BLE001
            print("manifest read error:", e)
            continue
        entries = data if isinstance(data, list) else (data.get("tests") or data.get("attachments") or [])
        for entry in entries:
            if not isinstance(entry, dict):
                continue
            for att in entry.get("attachments", []) or []:
                if not isinstance(att, dict):
                    continue
                exp = att.get("exportedFileName") or att.get("fileName") or ""
                human = att.get("suggestedHumanReadableName") or att.get("name") or exp
                if not exp:
                    continue
                src = os.path.join(root, exp)
                if not os.path.exists(src):
                    continue
                stem = safe(os.path.splitext(os.path.basename(str(human)))[0])
                ext = os.path.splitext(src)[1].lower()
                if ext not in (".png", ".jpg", ".jpeg", ".heic", ".gif"):
                    continue
                out_ext = ".png" if ext in (".jpg", ".jpeg") else ext
                dst_name = stem + out_ext
                i = 2
                while dst_name in used:
                    dst_name = "%s-%d%s" % (stem, i, out_ext)
                    i += 1
                used.add(dst_name)
                try:
                    shutil.copyfile(src, os.path.join(base, dst_name))
                    print("shot:", dst_name)
                except Exception as e:  # noqa: BLE001
                    print("copy error:", e)
    print("files in", base)
    for f in sorted(os.listdir(base)):
        p = os.path.join(base, f)
        if os.path.isfile(p):
            print("  %s  %d" % (f, os.path.getsize(p)))


if __name__ == "__main__":
    main()
