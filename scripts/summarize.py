"""Every figure of an ab.sh run, computed from its raw files:  python3 scripts/summarize.py runs/<date>-ab"""
import json, statistics as st, sys
from pathlib import Path


def load(run):
    arms = {"stock": [], "rs": []}
    for d in sorted(p for p in Path(run).iterdir() if p.is_dir()):
        bench = json.loads((d / "bench.json").read_text())
        serve = {r["arm"]: r for r in map(json.loads, (d / "serve.jsonl").read_text().splitlines())}
        arms[d.name.split("-", 1)[1]].append({
            "prompt 512": next(t["avg_ts"] for t in bench if t["n_prompt"] == 512),
            "generate 128": next(t["avg_ts"] for t in bench if t["n_gen"] == 128),
            "server": serve["plain"]["geo"], "server, drafter": serve["draft"]["geo"],
            "shas": {k: v["shas"] for k, v in serve.items()},
            "errors": len((d / "dmesg-errors.txt").read_text().splitlines())})
    return arms


def report(arms):
    out = ["| tok/s | stock | nvdriver | nvdriver / stock |", "| --- | ---: | ---: | ---: |"]
    for k in ("prompt 512", "generate 128", "server", "server, drafter"):
        s, r = ([a[k] for a in arms[d]] for d in ("stock", "rs"))
        out.append(f"| {k} | {' / '.join(f'{x:.1f}' for x in s)} | {' / '.join(f'{x:.1f}' for x in r)} | {st.mean(r) / st.mean(s):.3f} |")
    for mode in ("plain", "draft"):
        ref = arms["stock"][0]["shas"][mode]
        got = [x == y for a in arms["rs"] for x, y in zip(a["shas"][mode], ref, strict=True)]
        out.append(f"{mode}: {sum(got)} of {len(got)} nvdriver replies identical to the first stock arm")
    out.append(f"kernel log GPU error lines: stock {sum(a['errors'] for a in arms['stock'])}, nvdriver {sum(a['errors'] for a in arms['rs'])}")
    return "\n".join(out)


if __name__ == "__main__":
    print(report(load(sys.argv[1])))
