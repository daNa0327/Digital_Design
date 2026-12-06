"""Debug Agent 평가 실행: 사람 TB가 실패시킨 RTL 변형에서 Agent가 원인 위치를 맞히는지 잰다.

  python -m scripts.run_debug_eval --dry-run                 # 호출하지 않고 계획과 예상 호출 수만 출력
  python -m scripts.run_debug_eval --only B07 B17            # 일부만 (처음엔 2~3개로 규약이 지켜지는지 확인)
  python -m scripts.run_debug_eval                           # 전체 (Vivado + Gemini 호출 필요)
  python -m scripts.run_debug_eval --resume                  # 한도로 멈췄다면 가장 최근 폴더에서 이어서

결과: runs/dbgeval_<label>_<시각>/results.json, cases/<id>.json, reports/test/debug_eval_<dut>_<label>.md
LLM 응답은 디스크 캐시에 저장되어, 같은 입력의 재실행은 호출 한도를 쓰지 않는다.
"""

import argparse
import json
import sys
import time
from pathlib import Path

from core.bugs import default_human_tb, load_catalog
from core.debug_eval import render_markdown, run_debug_eval
from core.evaluator import xsim_runner
from llm.base import LLMError
from llm.config import ConfigError, make_client

ROOT = Path(__file__).resolve().parents[1]
EST_CALLS_PER_BUG = 6          # 도구 4~5회 + 보고서 1회 (실측 전 가정)


def latest_out(root: Path, label: str) -> Path | None:
    found = sorted((root / "runs").glob(f"dbgeval_{label}_*"))
    return found[-1] if found else None


def _n_cases(p: Path) -> int:
    return sum(1 for _ in (p / "work" / "cases").glob("*.json"))


def resume_target(root: Path, label: str) -> tuple[Path | None, str | None]:
    """8-16: --resume이 이어갈 폴더. 가장 최근 폴더가 비어 있는데 더 오래된 같은 라벨 폴더에 결과가 있으면
    어느 쪽을 이어갈지 모호하므로 고르지 않고 이유를 돌려준다 (i2c0에서 빈 새 폴더를 이어받아 처음부터 다시 돈 사례)."""
    found = sorted((root / "runs").glob(f"dbgeval_{label}_*"))
    if not found:
        return None, f"이어갈 폴더가 없습니다 (runs/dbgeval_{label}_*). --out을 지정하거나 --resume 없이 실행하세요."
    last = found[-1]
    if _n_cases(last) == 0:
        older = [p for p in found[:-1] if _n_cases(p) > 0]
        if older:
            return None, (f"가장 최근 폴더 {last.name}에는 결과가 없고 {older[-1].name}에는 {_n_cases(older[-1])}개가 있습니다. "
                          "어느 쪽을 이어갈지 --out으로 지정하세요.")
    return last, None


def main(argv: list | None = None) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dut", default="sync_fifo", help="평가할 DUT 이름 (기본 카탈로그: bugs/<dut>/bugs.json)")
    ap.add_argument("--catalog", help="카탈로그 경로 (기본: bugs/<dut>/bugs.json)")
    ap.add_argument("--only", nargs="*", help="id에 이 문자열이 포함된 변형만 실행")
    ap.add_argument("--label", default="human", help="결과 폴더/리포트 이름에 쓸 라벨 (기본: human)")
    ap.add_argument("--tb", help="입력 TB (기본: 사람이 쓴 dut/<dut>/tb/tb_<dut>_sc.v)")
    ap.add_argument("--tb-top", help="TB의 top 모듈 이름 (기본: 카탈로그의 top)")
    ap.add_argument("--max-steps", type=int, default=10, help="조사 단계 상한 (형식 오류/거부된 보고서는 세지 않음)")
    ap.add_argument("--max-output-tokens", type=int, default=4096,
                    help="응답 한 번의 최대 출력 토큰 (생각 토큰이 여기서 빠지면 본문이 비거나 잘릴 수 있어 넉넉히)")
    ap.add_argument("--empty-retries", type=int, default=2,
                    help="빈 응답을 받으면 같은 요청을 다시 보내는 횟수 (단계/형식 오류로 세지 않음, 기본 1, 0이면 끔)")
    ap.add_argument("--no-sim-tool", action="store_true",
                    help="Agent에게 rerun_sim 도구를 주지 않음 (v0a~v0d와 같은 프롬프트/도구 조건)")
    ap.add_argument("--no-verify-fixes", action="store_true", help="보고서의 수정안을 사후 재시뮬레이션하지 않음")
    ap.add_argument("--near", type=int, default=2, help="정답 줄에서 이만큼 떨어진 것까지 near로 인정")
    ap.add_argument("--out", help="결과 폴더 (기본: runs/dbgeval_<label>_<시각>)")
    ap.add_argument("--report", help="마크다운 리포트 경로 (기본: reports/test/debug_eval_<dut>_<label>.md)")
    ap.add_argument("--resume", action="store_true", help="--out(없으면 가장 최근 폴더)의 끝난 케이스는 건너뜀")
    ap.add_argument("--no-spec", action="store_true", help="spec.md를 Agent에게 주지 않음")
    ap.add_argument("--no-cache", action="store_true", help="LLM 디스크 캐시를 쓰지 않음 (호출 한도를 씀)")
    ap.add_argument("--dry-run", action="store_true", help="실행하지 않고 계획과 예상 호출 수만 출력")
    a = ap.parse_args(argv)

    a.catalog = a.catalog or str(ROOT / "bugs" / a.dut / "bugs.json")
    meta = json.loads(Path(a.catalog).read_text(encoding="utf-8"))
    bugs = load_catalog(a.catalog)
    if a.only:
        bugs = [b for b in bugs if any(s in b.id for s in a.only)]
    real = [b for b in bugs if not b.equivalent]
    golden_dir = ROOT / meta["golden_rtl"]
    tb = Path(a.tb) if a.tb else default_human_tb(golden_dir, meta["dut"])
    tb_top = a.tb_top or meta["top"]
    spec_path = golden_dir.parent / "spec.md"
    spec = spec_path.read_text(encoding="utf-8") if (spec_path.is_file() and not a.no_spec) else None

    if a.out:
        out = Path(a.out)
    elif a.resume:
        out, problem = resume_target(ROOT, a.label)
        if out is None:
            print(problem)
            return 2
        print(f"이어갈 폴더: {out.name} (끝난 케이스 {_n_cases(out)}개)")
    else:
        out = ROOT / "runs" / f"dbgeval_{a.label}_{time.strftime('%Y%m%d_%H%M%S')}"

    est = len(real) * EST_CALLS_PER_BUG
    print(f"DUT {meta['dut']}: 평가 대상 {len(real)}개 (동등 변형 {len(bugs) - len(real)}개 제외)")
    print(f"입력 TB: {tb} (top {tb_top}), spec {'사용' if spec else '미사용'}, 최대 단계 {a.max_steps}, 최대 출력 토큰 {a.max_output_tokens}")
    print(f"예상 LLM 호출: 약 {est}회 (가정: 변형당 {EST_CALLS_PER_BUG}회, 실측 전). 무료 등급 일일 상한과 비교하세요 (python -m scripts.llm_ping).")
    print(f"결과 폴더: {out}")
    if a.dry_run:
        return 0
    if not tb.is_file():
        print(f"TB 파일이 없습니다: {tb}")
        return 2

    try:
        client = make_client(use_cache=not a.no_cache)
        if not a.no_cache:
            print("참고: 캐시를 켠 상태다. 프롬프트가 같은 이전 실행의 응답은 그대로 재생되어 새 표본이 되지 않는다 "
                  "(실행 간 변동을 보려면 --no-cache).")
    except (ConfigError, LLMError) as e:
        print(f"LLM 설정 오류: {e}")
        return 2

    t0 = time.time()
    try:
        report = run_debug_eval(bugs, golden_dir, tb, tb_top, meta.get("dut_top", meta["dut"]), xsim_runner(), client, out / "work",
                                dut=meta["dut"], spec_text=spec, max_steps=a.max_steps, near=a.near,
                                max_output_tokens=a.max_output_tokens, empty_retries=a.empty_retries,
                                sim_tool=not a.no_sim_tool, verify_fixes=not a.no_verify_fixes,
                                resume=a.resume, progress=lambda s: print(s, flush=True))
    except FileNotFoundError as e:
        print(f"Vivado 도구를 찾지 못했습니다 (PATH 확인): {e}")
        return 2
    report.meta["label"] = a.label
    out.mkdir(parents=True, exist_ok=True)
    (out / "results.json").write_text(json.dumps(report.to_dict(), ensure_ascii=False, indent=2), encoding="utf-8")
    rp = Path(a.report) if a.report else ROOT / "reports" / "test" / f"debug_eval_{meta['dut']}_{a.label}.md"
    rp.parent.mkdir(parents=True, exist_ok=True)
    rp.write_text(render_markdown(report, a.label), encoding="utf-8")

    s = report.summary
    pct = lambda x: "n/a" if x is None else f"{x:.0%}"          # noqa: E731
    print()
    print(f"평가 {s['n_evaluated']}개: 정확한 줄 {pct(s['exact_rate'])}, ±{a.near}줄 이내 {pct(s['located_rate'])}, "
          f"파일 {pct(s['file_accuracy'])}, 보고서 {pct(s['report_rate'])}")
    print(f"LLM 호출 {s['llm_calls']}회 (캐시 {s['cached_calls']}회), 형식 오류율 {pct(s['format_error_rate'])}, "
          f"거부된 보고서 {s['rejected_reports']}개, STOP 아닌 종료 {s['non_stop_steps']}회  ({time.time() - t0:.0f}초)")
    print("도구 사용: " + ", ".join(f"{k} {v}" for k, v in s["tool_usage"].items())
          + f"  (로그/TB/파형 조회를 쓴 케이스 {len(s['evidence_tool_cases'])}/{s['n_evaluated']})")
    print(f"평탄한 도구 호출 정규화 {s['normalized_calls']}회")
    print(f"빈 응답 재시도 {s['empty_retries']}회 (그중 정상 응답을 받아 이어간 것 {s['empty_retries_recovered']}회)")
    if s["n_fix_verified"]:
        fc = s["fix_categories"]
        print(f"수정안 검증 {s['n_fix_verified']}개: 골든과 같음 {fc['fixed_golden']}, PASS(골든과 다름) {fc['fixed_pass']}, "
              f"FAIL {fc['still_fail']}, 미검증 {fc['unverified']}, 수정안 없음 {fc['no_fix']}  "
              f"(Agent의 rerun_sim {s['agent_sim_runs']}회)")
    print(f"결과: {out / 'results.json'}\n리포트: {rp}")
    if report.aborted_reason:
        print(f"\n중간에 멈춤: {report.aborted_reason}\n같은 명령에 --resume을 붙여 한도가 초기화된 뒤 이어서 실행하세요.")
        return 3
    return 0


if __name__ == "__main__":
    sys.exit(main())
