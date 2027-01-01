"""Clocks, power and temperature per arm, from clocks.csv:  python3 scripts/clocks.py runs/<date>-ab
Under load = samples above 45 W. The stock idle state of this card is P8 at about 10 W."""
import csv, statistics as st, sys
from pathlib import Path
for d in sorted(p for p in Path(sys.argv[1]).iterdir() if p.is_dir()):
    rows = []
    for r in list(csv.reader((d / "clocks.csv").open()))[1:]:
        try: rows.append([float(x.split()[0]) for x in r[2:6]])
        except (ValueError, IndexError): pass
    sm, mem, w, c = zip(*[r for r in rows if r[2] > 45])
    print(f"{d.name}: {len(sm)} samples under load, median {st.median(sm):.0f} MHz core, {st.median(mem):.0f} MHz memory, {st.median(w):.1f} W, {st.median(c):.0f} C, max {max(r[3] for r in rows):.0f} C")
