#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Tests for atomic item claiming and releasing in twin_verify.py."""

from __future__ import annotations

import json
import subprocess
import sys
import tempfile
import unittest
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / "twin_verify.py"


def _make_registry(tmp: Path, count: int = 6) -> Path:
    items = {
        f"TWIN-{i:04d}": {
            "title": f"Item {i}",
            "status": "seeded",
            "counterpart": "app-a" if i % 2 == 1 else "app-b",
        }
        for i in range(1, count + 1)
    }
    doc = {
        "schema": "ai-tools/twin-verification@1",
        "legs": {"reference": "ref", "port": "port"},
        "items": items,
        "recipes": {},
        "gaps": [],
    }
    reg = tmp / "TWIN-VERIFICATION.json"
    reg.write_text(json.dumps(doc, indent=2) + "\n", encoding="utf-8")
    return reg


def _run(reg: Path, *args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), *args, "--registry", str(reg)],
        capture_output=True,
        text=True,
        check=False,
    )


class TwinClaimTests(unittest.TestCase):
    def test_claim_next_release_and_set_status_clear(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            reg = _make_registry(Path(td), count=3)

            r1 = _run(reg, "claim", "--by", "seat-1", "--json")
            self.assertEqual(r1.returncode, 0, r1.stderr)
            d1 = json.loads(r1.stdout)
            self.assertEqual(d1["item_id"], "TWIN-0001")
            self.assertEqual(d1["claimed_by"], "seat-1")
            self.assertEqual(d1["status"], "in-progress")
            self.assertTrue(d1["claim_expires_at"])

            # Same explicit item cannot be claimed by another worker.
            conflict = _run(reg, "claim", "TWIN-0001", "--by", "seat-2")
            self.assertEqual(conflict.returncode, 1)
            self.assertIn("already claimed by seat-1", conflict.stderr)

            # Auto-pick for seat-2 skips TWIN-0001 and claims TWIN-0002.
            r2 = _run(reg, "claim", "--by", "seat-2", "--json")
            self.assertEqual(r2.returncode, 0, r2.stderr)
            self.assertEqual(json.loads(r2.stdout)["item_id"], "TWIN-0002")

            # next --unclaimed skips both claimed items.
            nxt = _run(reg, "next", "--unclaimed")
            self.assertEqual(nxt.returncode, 0)
            self.assertTrue(nxt.stdout.startswith("TWIN-0003\t"))

            # Registry remains valid under check.
            chk = _run(reg, "check")
            self.assertEqual(chk.returncode, 0, chk.stdout + chk.stderr)

            # Wrong owner cannot release without --force.
            bad_rel = _run(reg, "release", "TWIN-0001", "--by", "seat-2")
            self.assertEqual(bad_rel.returncode, 1)

            # Owner release resets in-progress back to seeded and clears claim.
            rel = _run(reg, "release", "TWIN-0001", "--by", "seat-1")
            self.assertEqual(rel.returncode, 0, rel.stderr)
            doc = json.loads(reg.read_text(encoding="utf-8"))
            self.assertEqual(doc["items"]["TWIN-0001"]["status"], "seeded")
            self.assertNotIn("claimed_by", doc["items"]["TWIN-0001"])

            # Setting terminal status clears claim automatically.
            done = _run(reg, "set-status", "TWIN-0002", "twin-verified", "--note", "ok")
            self.assertEqual(done.returncode, 0, done.stderr)
            doc = json.loads(reg.read_text(encoding="utf-8"))
            self.assertEqual(doc["items"]["TWIN-0002"]["status"], "twin-verified")
            self.assertNotIn("claimed_by", doc["items"]["TWIN-0002"])

    def test_expired_lease_and_steal(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            reg = _make_registry(Path(td), count=1)
            r1 = _run(reg, "claim", "TWIN-0001", "--by", "seat-1", "--ttl", "300")
            self.assertEqual(r1.returncode, 0)

            # Steal overrides unexpired claim.
            r2 = _run(reg, "claim", "TWIN-0001", "--by", "seat-2", "--steal", "--json")
            self.assertEqual(r2.returncode, 0, r2.stderr)
            self.assertEqual(json.loads(r2.stdout)["claimed_by"], "seat-2")

            # Backdate expiry so seat-3 can claim without --steal.
            doc = json.loads(reg.read_text(encoding="utf-8"))
            doc["items"]["TWIN-0001"]["claim_expires_at"] = "2020-01-01T00:00:00Z"
            reg.write_text(json.dumps(doc, indent=2) + "\n", encoding="utf-8")

            r3 = _run(reg, "claim", "TWIN-0001", "--by", "seat-3", "--json")
            self.assertEqual(r3.returncode, 0, r3.stderr)
            self.assertEqual(json.loads(r3.stdout)["claimed_by"], "seat-3")

    def test_parallel_workers_never_claim_same_item(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            reg = _make_registry(Path(td), count=12)

            def worker(idx: int) -> str | None:
                res = _run(reg, "claim", "--by", f"worker-{idx}", "--json")
                if res.returncode != 0:
                    return None
                return json.loads(res.stdout)["item_id"]

            with ThreadPoolExecutor(max_workers=16) as pool:
                claimed = [item for item in pool.map(worker, range(16)) if item is not None]

            self.assertEqual(len(claimed), 12)
            self.assertEqual(len(set(claimed)), 12)

    def test_show_prints_single_item_and_referenced_recipes(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            reg = _make_registry(Path(td), count=2)
            doc = json.loads(reg.read_text(encoding="utf-8"))
            doc["recipes"] = {
                "boot-app": [{"tool": "shell", "params": {"cmd": "start"}}],
                "unused-recipe": [{"tool": "shell", "params": {"cmd": "noop"}}],
            }
            doc["items"]["TWIN-0001"]["notes"] = "uses boot-app"
            reg.write_text(json.dumps(doc, indent=2) + "\n", encoding="utf-8")

            res = _run(reg, "show", "TWIN-0001")
            self.assertEqual(res.returncode, 0, res.stderr)
            out = json.loads(res.stdout)
            self.assertEqual(out["item_id"], "TWIN-0001")
            self.assertEqual(out["legs"], {"reference": "ref", "port": "port"})
            self.assertEqual(out["item"]["title"], "Item 1")
            self.assertEqual(list(out["recipes"].keys()), ["boot-app"])

            missing = _run(reg, "show", "TWIN-9999")
            self.assertEqual(missing.returncode, 1)


if __name__ == "__main__":
    unittest.main()
