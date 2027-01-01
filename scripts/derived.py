"""Figures the article derives from the raw runs:  python3 scripts/derived.py > evidence/derived.txt   (from the repository root)"""
import json, re, statistics as st
from datetime import datetime
from pathlib import Path
from summarize import load
a = load("runs/2027-01-01-ab"); m = {d: {k: st.mean(x[k] for x in a[d]) for k in ("prompt 512", "generate 128", "server", "server, drafter")} for d in a}
for k in m["stock"]: print(f"{k}: NVIDIA {m['stock'][k]:.1f}, nvdriver {m['rs'][k]:.1f}, ratio {m['rs'][k]/m['stock'][k]:.3f}, {100*(m['rs'][k]/m['stock'][k]-1):+.1f}%")
for d in a: print(f"drafter gain on the T4, {d}: {m[d]['server, drafter']/m[d]['server']:.2f}x")
t = Path("evidence/rtx3050-ab-summary.txt").read_text()
g = {k: {d: st.mean(json.loads(v)) for d, v in re.findall(r"(stock|rs) (\[[^]]+\])", re.search(rf"^{k} .*", t, re.M)[0])} for k in ("plain", "draft")}
for k, n in (("plain", "server"), ("draft", "server, drafter")): print(f"RTX 3050 {k}: NVIDIA {g[k]['stock']:.1f} nvdriver {g[k]['rs']:.1f}; T4 / RTX 3050 on nvdriver {m['rs'][n]/g[k]['rs']:.2f}")
print(f"drafter gain on the RTX 3050, NVIDIA: {g['draft']['stock']/g['plain']['stock']:.2f}x, nvdriver: {g['draft']['rs']/g['plain']['rs']:.2f}x")
sd = {p.parent.name: next(round(x["stddev_ts"]) for x in json.loads(p.read_text()) if x["n_prompt"] == 512) for p in sorted(Path("runs/2027-01-01-ab").glob("*/bench.json"))}
print("512-token prompt, standard deviation over 5 repeats, tok/s:", sd)
s = a["stock"][0]["shas"]; same = sum(x == y for x, y in zip(s["plain"], s["draft"], strict=True)); print(f"prompts whose reply is the same with and without the drafter: {same} of 6, different: {6-same}")
print("replies identical across all four parts:", all(x["shas"] == s for d in a for x in a[d]), "; replies compared per part: 12 (the third repeat of 6 prompts, with and without the drafter), 48 over 4 parts")
b = Path("evidence/build-times.txt").read_text(); f = lambda n: datetime.fromisoformat(re.search(rf"modified (\S+ \S{{8}})\S* \S+  \S*{n}$", b, re.M)[1])
print(f"llama.cpp build: {(f('llama-bench') - f('CMakeCache.txt')).total_seconds()/60:.0f} minutes")
r = json.loads(Path("runs/2027-01-01-serve/reply-draft.json").read_text())["timings"]; print(f"drafted {r['draft_n']}, accepted {r['draft_n_accepted']}, {100*r['draft_n_accepted']/r['draft_n']:.0f}%")
