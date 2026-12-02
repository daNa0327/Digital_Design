"""변형(버그)을 적용한 DUT 폴더를 만든다: <out>/rtl (변형 적용), <out>/tb (사람 TB), <out>/spec.md.

`run_agent`를 "버그가 있는 실제 설계"처럼 돌려 보는 데모·확인용이다. 정답(변형 설명, 줄 번호)은 폴더에 넣지 않는다
(Agent가 볼 수 있는 곳에 정답이 있으면 확인이 무의미하다). 정답은 화면에만 출력한다.

  python -m scripts.make_mutant_dut --dut spi --bug B15                 # runs/mutant_dut/spi_B15
  python -m scripts.run_agent --dut runs\\mutant_dut\\spi_B15
"""

from __future__ import annotations

import argparse
import json
import shutil
import sys
from pathlib import Path

from core.bugs import apply_bug, default_human_tb, load_catalog

ROOT = Path(__file__).resolve().parents[1]


def make_mutant_dut(dut: str, bug_id: str, out: Path | None = None, root: Path = ROOT):
    """(만든 폴더, Bug, AppliedBug)를 돌려준다. bug_id는 앞부분만 맞아도 된다 (B15 -> B15_tx_lsb_first)."""
    cat = root / "bugs" / dut / "bugs.json"
    meta = json.loads(cat.read_text(encoding="utf-8"))
    cands = [b for b in load_catalog(cat) if b.id == bug_id or b.id.startswith(bug_id + "_")]
    if len(cands) != 1:
        raise ValueError(f"{dut} 카탈로그에서 {bug_id!r}에 맞는 변형이 {len(cands)}개입니다")
    bug = cands[0]
    golden = root / meta["golden_rtl"]
    # 폴더 이름에 변형 설명을 넣지 않는다 (로그에 경로가 찍히면 Agent에게 힌트가 될 수 있다): spi_B09
    out = out or root / "runs" / "mutant_dut" / f"{dut}_{bug.id.split('_')[0]}"
    if out.exists():
        raise FileExistsError(f"이미 있습니다: {out}")
    applied = apply_bug(bug, golden, out / "rtl")
    (out / "tb").mkdir()
    tb = default_human_tb(golden, meta["dut"])
    shutil.copy(tb, out / "tb" / tb.name)
    spec = golden.parent / "spec.md"
    if spec.is_file():
        shutil.copy(spec, out / "spec.md")
    return out, bug, applied


def main(argv: list | None = None) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dut", required=True)
    ap.add_argument("--bug", required=True, help="변형 id 또는 앞부분 (예: B15)")
    ap.add_argument("--out")
    a = ap.parse_args(argv)
    try:
        out, bug, applied = make_mutant_dut(a.dut, a.bug, Path(a.out) if a.out else None)
    except (ValueError, FileExistsError) as e:
        print(e)
        return 2
    print(f"만든 폴더: {out}")
    print(f"정답 (Agent에게는 보이지 않음): rtl/{bug.file}:{applied.line} — {bug.description}")
    print(f"다음: python -m scripts.run_agent --dut {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
