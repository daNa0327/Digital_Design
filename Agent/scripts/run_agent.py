"""Phase 8-3: 실사용 진입점. dut 폴더에 RTL(+spec, 사람 TB)만 두고 실행하면 시뮬레이션 → (실패 시) Debug Agent → 리포트.

  python -m scripts.run_agent --dut spi                 # dut/spi/{rtl,tb,spec.md}
  python -m scripts.run_agent --dut C:\\work\\my_ip     # 폴더 경로도 가능
  python -m scripts.run_agent --dut spi --check-only    # 입력 검사만 (시뮬레이션·LLM 없음)
  python -m scripts.run_agent --dut spi --tb runs\\tb\\gen.v --generated-tb   # LLM 생성 TB (신뢰도 낮음 표시)

결과: runs/agent_<dut>_<시각>/result.json, reports/agent_<dut>_<시각>.md
종료 코드: 0 완료(리포트 생성), 2 입력·도구 문제, 3 LLM 한도로 중단
"""

from __future__ import annotations

import argparse
import json
import sys
import time
from pathlib import Path

from core.agent_run import LIMIT_STOP, collect_input, render_report, run_agent

ROOT = Path(__file__).resolve().parents[1]


def resolve_dut(arg: str) -> Path:
    p = Path(arg)
    return p if p.is_dir() else ROOT / "dut" / arg


def main(argv: list | None = None, runner=None, client=None) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dut", help="dut/ 아래 폴더 이름 또는 폴더 경로 (rtl/, tb/, spec.md)")
    ap.add_argument("--tb", help="TB 파일 (기본: <dut>/tb/의 유일한 .v 또는 *_sc.v)")
    ap.add_argument("--generated-tb", action="store_true", help="LLM이 생성한 TB임을 표시 (리포트에 신뢰도 낮음)")
    ap.add_argument("--max-steps", type=int, default=10)
    ap.add_argument("--no-rerun", action="store_true", help="가설 등급일 때 Agent 재실행을 하지 않음")
    ap.add_argument("--check-only", action="store_true", help="입력 검사만 하고 끝냄")
    ap.add_argument("--out", help="결과 폴더 (기본: runs/agent_<dut>_<시각>)")
    ap.add_argument("--ask", action="store_true", help="--dut가 없으면 후보를 보여 주고 폴더 이름을 입력받음 (run_agent.bat 더블클릭)")
    a = ap.parse_args(argv)

    if not a.dut:
        cands = sorted(p.name for p in (ROOT / "dut").iterdir() if (p / "rtl").is_dir()) if (ROOT / "dut").is_dir() else []
        if not a.ask:
            print("--dut로 검증할 폴더를 지정하세요. dut/ 아래 후보:", ", ".join(cands) or "(없음)")
            return 2
        print("dut/ 아래 후보:", ", ".join(cands) or "(없음)")
        try:
            a.dut = input("검증할 폴더 이름을 입력하세요: ").strip().lstrip("\ufeff").strip('"')   # BOM: PowerShell 파이프 입력
        except EOFError:
            a.dut = ""
        if not a.dut:
            print("폴더 이름이 비어 있어 종료합니다.")
            return 2
    dut_dir = resolve_dut(a.dut)
    inp, problems, warnings = collect_input(dut_dir, a.tb, a.generated_tb)
    for w in warnings:
        print(f"경고: {w}")
    if problems:
        for p in problems:
            print(f"실행 불가: {p}")
        return 2
    print(f"입력: RTL {len(inp.rtl)}개, TB {inp.tb.name} (top {inp.tb_top}), spec {'있음' if inp.spec else '없음'}")
    if a.check_only:
        print("입력 검사 통과 (--check-only)")
        return 0

    if runner is None:
        from core.evaluator import xsim_runner
        runner = xsim_runner()
    if client is None:
        try:
            from llm.config import make_client
            client = make_client(use_cache=False)       # 실사용은 매번 새로 판단 (같은 실패의 캐시 재생 방지)
        except Exception as e:                           # 키가 없어도 PASS면 끝까지 갈 수 있게 지금은 경고만
            print(f"경고: LLM 설정 오류 ({e}). 시뮬레이션이 FAIL이면 Agent를 실행하지 못합니다.")
            client = None

    stamp = time.strftime("%Y%m%d_%H%M%S")
    out = Path(a.out) if a.out else ROOT / "runs" / f"agent_{dut_dir.name}_{stamp}"
    try:
        res = run_agent(inp, runner, client, out / "work", max_steps=a.max_steps,
                        rerun_hypothesis=not a.no_rerun, progress=lambda s: print(s, flush=True))
    except FileNotFoundError as e:
        print(f"Vivado 도구를 찾지 못했습니다 (PATH 확인): {e}")
        return 2
    res.warnings = warnings + res.warnings
    out.mkdir(parents=True, exist_ok=True)
    (out / "result.json").write_text(json.dumps(res.to_dict(), ensure_ascii=False, indent=2), encoding="utf-8")
    rp = ROOT / "reports" / f"agent_{dut_dir.name}_{stamp}.md" if not a.out else out / "report.md"
    rp.parent.mkdir(parents=True, exist_ok=True)
    rp.write_text(render_report(res), encoding="utf-8")
    print()
    print(f"결론: {res.tier}  (시뮬레이션 {res.sim.get('status')})")
    for n in res.notes:
        print(f"  - {n}")
    print(f"리포트: {rp}")
    print(f"결과: {out / 'result.json'}")
    if res.runs and res.runs[-1]["status"] in LIMIT_STOP:
        return 3
    return 0


if __name__ == "__main__":
    sys.exit(main())
