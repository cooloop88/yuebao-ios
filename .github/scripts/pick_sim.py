#!/usr/bin/env python3
"""从 `xcrun simctl list devices available -j` 里挑选一个可用的 iPad 模拟器。
stdout 输出 GitHub Actions step output（udid=/name=/runtime=），stderr 打印候选日志。
"""
import json
import subprocess
import sys


def runtime_score(runtime: str) -> int:
    parts = runtime.replace("-", ".").split(".")
    score = 0
    for p in parts:
        if p.isdigit():
            score = score * 100 + int(p)
    return score


def device_score(name: str) -> int:
    # 优先较轻量的 iPad（Air / 普通 iPad / 11 寸），避开 13 寸大屏 Pro 拖慢启动
    if "13" in name or "12.9" in name:
        return 1
    if "iPad mini" in name:
        return 2
    if "iPad Air" in name:
        return 5
    if "iPad Pro" in name:
        return 3
    return 4  # iPad (A16) / iPad (10th generation) 等


def main() -> None:
    raw = subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"])
    data = json.loads(raw)
    cands = []
    for runtime, devices in data.get("devices", {}).items():
        if "iOS" not in runtime:
            continue
        for dev in devices:
            if not dev.get("isAvailable", True):
                continue
            name = dev.get("name", "")
            if "iPad" not in name:
                continue
            cands.append((runtime_score(runtime), device_score(name), -len(name), name, dev["udid"], runtime))
    for c in sorted(cands, reverse=True):
        sys.stderr.write("candidate: %s runtime=%s udid=%s\n" % (c[3], c[5], c[4]))
    if not cands:
        # 没有 iPad 就退回任意可用模拟器
        for runtime, devices in data.get("devices", {}).items():
            for dev in devices:
                if dev.get("isAvailable", True):
                    cands.append((0, 0, 0, dev.get("name", ""), dev["udid"], runtime))
    if not cands:
        sys.stderr.write("no available simulator found\n")
        sys.exit(1)
    cands.sort(reverse=True)
    _, _, _, name, udid, runtime = cands[0]
    sys.stderr.write("picked simulator: %s (%s) runtime=%s\n" % (name, udid, runtime))
    print("udid=%s" % udid)
    print("name=%s" % name)
    print("runtime=%s" % runtime)


if __name__ == "__main__":
    main()
