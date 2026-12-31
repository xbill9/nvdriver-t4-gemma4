"""Offline checks: no GPU, no VM."""
import json, subprocess, sys, tempfile, unittest
from pathlib import Path
R = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(R / "scripts"))
import summarize


class Rig(unittest.TestCase):
    def test_env_overrides_and_regex(self):
        sh = lambda pre: subprocess.run(["bash", "-c", f"{pre} . {R}/rig.env; echo \"$P2|$OVERRIDE_TENSORS|$CUDA_ARCH\""], capture_output=True, text=True, check=True).stdout.strip()
        self.assertEqual(sh(""), r"0|per_layer_token_embd\.weight=CUDA0|75")
        self.assertEqual(sh("P2=1;"), r"1|per_layer_token_embd\.weight=CUDA0|75")

    def test_cuda_check_targets_t4(self):
        self.assertIn(".target sm_75", (R / "scripts/cudatest.py").read_text())

    def test_summary(self):
        with tempfile.TemporaryDirectory() as t:
            for n, (d, v, last) in enumerate([("stock", 100, "b"), ("rs", 90, "b"), ("stock", 100, "b"), ("rs", 100, "x")], 1):
                p = Path(t, f"{n}-{d}"); p.mkdir()
                (p / "bench.json").write_text(json.dumps([{"n_prompt": 512, "n_gen": 0, "avg_ts": v}, {"n_prompt": 0, "n_gen": 128, "avg_ts": v}]))
                (p / "serve.jsonl").write_text("\n".join(json.dumps({"arm": a, "geo": v, "shas": ["a", last]}) for a in ("plain", "draft")))
                (p / "dmesg-errors.txt").write_text("Xid 31\n" if n == 4 else "")
            out = summarize.report(summarize.load(t))
        self.assertIn("| server | 100.0 / 100.0 | 90.0 / 100.0 | 0.950 |", out)
        self.assertIn("plain: 3 of 4 nvdriver replies identical", out)
        self.assertIn("stock 0, nvdriver 1", out)


if __name__ == "__main__":
    unittest.main()
