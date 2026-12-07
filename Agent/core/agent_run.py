"""Phase 8-3: 실사용 실행 (`run_agent`). 골든 없이 RTL + 사람 TB(+spec)만으로 시뮬레이션하고, 실패하면 Debug Agent를 돌려
결과를 등급(검증됨 / 가설 / 미확인)으로 정리한다.

평가 하네스(`debug_eval`)와 다른 점
- 정답(골든)이 없다. 판정 기준은 사람 TB다 (TB 품질이 정확도의 상한).
- 결과를 점수가 아니라 **등급**으로 낸다. 등급별 신뢰도는 측정값이다 (`RELIABILITY`, docs/v1.5/NOTES_v15.md §4):
    검증됨  보고한 수정을 적용하면 사람 TB를 통과함 (rerun_sim PASS, F5가 보장). 위치 정확도 v1.5 dev 95~100%, held-out UART 95% (v1 I2C 100%)
    가설    rtl_bug 보고는 있지만 검증된 수정이 없음. 위치 정확도 v1.5 dev 41~57%, held-out UART 57% (7건), v1 held-out 13~14% → 참고 단서로만
    미확인  원인을 특정하지 못함 (unknown, 보고서 없음)
- 가설이면 Agent를 한 번 더 독립 실행해 두 결과가 같은 곳을 가리키는지 함께 보여 준다 (실행 간 변동이 크기 때문, 8-29).
- 빈 응답·형식 오류 연속으로 끝난 실행(전송 실패)은 1회 다시 실행한다 (7-3, 8-24).

공개 API:
    collect_input(dut_dir, tb=None, generated_tb=False) -> (AgentInput | None, problems, warnings)
    run_agent(inp, runner, client, work_dir, ...) -> AgentResult
    render_report(result) -> str (markdown)
"""

from __future__ import annotations

import json
import re
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Any, Callable

from core.compile_gate import tb_top_of
from core.debug_eval import default_vcd_loader
from core.debug_loop import DebugRun, debug_loop
from core.debug_protocol import evidence_from_log
from core.debug_tools import initial_waveform, workspace_from_files
from core.evaluator import Judged, Runner, parse_check_fails, parse_checks
from core.fix_verify import make_sim_fn
from core.rtl_analyzer import build_hierarchy, parse_files

TIERS = ("pass", "verified", "hypothesis", "unknown", "not_run")
TRANSPORT_FAIL = frozenset({"llm_error", "format_errors"})     # 다시 돌리면 달라질 수 있는 실패
LIMIT_STOP = frozenset({"quota", "budget"})                    # 다시 돌려도 안 되는 실패 (한도)

# 등급별 측정된 위치 정확도 (v1.5 최종 274659b, 세트마다 1~3회. v1(2ef455f) 값은 I2C·held-out 비교용.
# 근거: docs/v1.5/NOTES_v15.md §4)
RELIABILITY = {
    "verified": "측정상 이 등급의 원인 위치 정확도는 95% 이상이다 (개발 세트 95~100%, held-out UART 95%, v1 I2C 100%). "
                "단, '검증됨'은 제출한 TB를 통과한다는 뜻이라 TB가 검사하지 않는 동작은 보장하지 않는다.",
    "hypothesis": "측정상 이 등급은 원인 위치가 절반 정도 이하로 맞았다 (개발 세트 41~57%, held-out UART 57%, v1 held-out 13~14%). "
                  "표본이 작아 세트마다 크게 다르다. 참고 단서로만 보고, 파형과 코드로 직접 확인하라.",
    "unknown": "Agent가 원인을 특정하지 못했다. 아래 Agent가 본 범위를 참고해 직접 디버깅하라.",
}


@dataclass
class AgentInput:
    dut_dir: Path
    rtl: list[Path]
    tb: Path
    tb_top: str
    dut_top: str | None
    spec: str | None = None
    generated_tb: bool = False


@dataclass
class AgentResult:
    inp: dict[str, Any]
    sim: dict[str, Any]
    tier: str = "not_run"
    runs: list[dict[str, Any]] = field(default_factory=list)   # DebugRun.to_dict() 목록 (시도 순서)
    final_run: int | None = None                                # runs 중 최종 결과로 쓴 인덱스
    agreement: bool | None = None                               # 가설일 때 두 번째 실행이 같은 곳을 가리켰는가
    notes: list[str] = field(default_factory=list)
    warnings: list[str] = field(default_factory=list)

    def to_dict(self) -> dict[str, Any]:
        return asdict(self)

    @property
    def report(self) -> dict[str, Any] | None:
        return self.runs[self.final_run]["report"] if self.final_run is not None else None


# ---------------------------------------------------------------------------------------------
# 입력
# ---------------------------------------------------------------------------------------------
def collect_input(dut_dir: str | Path, tb: str | Path | None = None,
                  generated_tb: bool = False) -> tuple[AgentInput | None, list[str], list[str]]:
    """dut_dir/rtl/*.v, dut_dir/tb/*.v(또는 tb 인자), dut_dir/spec.md를 모은다. 실행을 막는 문제와 경고를 돌려준다."""
    d = Path(dut_dir)
    problems: list[str] = []
    warnings: list[str] = []
    rtl = sorted((d / "rtl").glob("*.v"))
    if not rtl:
        problems.append(f"RTL이 없습니다: {d / 'rtl'}/*.v")
    if tb is not None:
        tb_path = Path(tb)
        if not tb_path.is_file():
            problems.append(f"TB 파일이 없습니다: {tb_path}")
            tb_path = None
    else:
        tbs = sorted((d / "tb").glob("*.v"))
        sc = [p for p in tbs if p.name.endswith("_sc.v")]
        tb_path = tbs[0] if len(tbs) == 1 else (sc[0] if len(sc) == 1 else None)
        if not tbs:
            problems.append(f"TB가 없습니다: {d / 'tb'}/*.v. 판정 기준(오라클)은 TB라서 TB 없이는 실행하지 않습니다. "
                            "직접 쓴 self-checking TB를 넣거나, scripts.gen_tb로 생성한 뒤 --tb와 --generated-tb로 지정하세요.")
        elif tb_path is None:
            problems.append(f"TB 후보가 여러 개입니다: {[p.name for p in tbs]}. --tb로 지정하세요.")
    if problems:
        return None, problems, warnings

    code = tb_path.read_text(encoding="utf-8", errors="replace")
    # 2-4: 판정은 TB의 [TB] PASS/FAIL 규약에만 의존한다 (xsim 종료 코드는 $error에서도 0)
    if "[TB] PASS" not in code or "[TB] FAIL" not in code:
        problems.append("TB에 판정 마커가 없습니다. 마지막에 \"[TB] PASS\" 또는 \"[TB] FAIL: ...\" 한 줄을 출력해야 "
                        "판정할 수 있습니다 (tb_guide.md).")
    if "CHECK_FAIL" not in code:
        warnings.append("TB가 CHECK_FAIL 줄을 출력하지 않습니다. Agent가 받는 실패 증거가 약해집니다 (tb_guide.md).")
    if re.search(r"(?m)^\s*`timescale", code) and not any(
            re.search(r"(?m)^\s*`timescale", p.read_text(encoding="utf-8", errors="replace")) for p in rtl):
        warnings.append("TB에만 `timescale이 있습니다. xsim은 XSIM 43-4099로 elab에 실패할 수 있습니다.")
    tb_top = tb_top_of(code)
    if tb_top is None:
        problems.append(f"TB에서 module을 찾지 못했습니다: {tb_path}")
    if problems:
        return None, problems, warnings
    h = build_hierarchy(parse_files(rtl))
    if h.best_top is None:
        warnings.append(f"RTL top을 하나로 정하지 못했습니다 (후보 {h.top_candidates}). 증거 메시지의 top 이름이 비어 있을 수 있습니다.")
    spec_p = d / "spec.md"
    spec = spec_p.read_text(encoding="utf-8") if spec_p.is_file() else None
    if spec is None:
        warnings.append("spec.md가 없습니다. Agent는 TB와 RTL만으로 판단합니다.")
    if generated_tb:
        warnings.append("LLM이 생성한 TB로 실행합니다. 생성 TB는 RTL의 버그를 정상으로 기대할 수 있어 결과의 신뢰도가 낮습니다 (6-6).")
    return AgentInput(d, rtl, tb_path, tb_top, h.best_top, spec, generated_tb), [], warnings


# ---------------------------------------------------------------------------------------------
# 실행
# ---------------------------------------------------------------------------------------------
def classify(run: DebugRun | dict) -> str:
    """검증됨: rtl_bug + (F5 이후 남은) 수정안 id. 가설: rtl_bug 또는 tb_issue 주장. 미확인: 그 밖."""
    d = run if isinstance(run, dict) else run.to_dict()
    rep = d.get("report") or {}
    if d.get("status") != "final":
        return "unknown"
    if rep.get("verdict") == "rtl_bug" and rep.get("fix_proposal_ids"):
        return "verified"
    if rep.get("verdict") in ("rtl_bug", "tb_issue"):
        return "hypothesis"
    return "unknown"


def same_place(a: dict | None, b: dict | None, near: int = 2) -> bool:
    la, lb = (a or {}).get("location") or {}, (b or {}).get("location") or {}
    if not la.get("file") or la.get("file") != lb.get("file"):
        return False
    try:
        return abs(int(la.get("line")) - int(lb.get("line"))) <= near
    except (TypeError, ValueError):
        return False


def _sim_summary(j: Judged) -> dict[str, Any]:
    total, mm = parse_checks(j.xsim_stdout or "")
    fails = parse_check_fails(j.xsim_stdout or "")
    return {"status": j.status, "tb_verdict": j.tb_verdict, "checks_total": total, "mismatches": mm,
            "first_failures": [{"t_ps": f.t_ps, "signal": f.signal, "expected": f.expected, "got": f.got,
                                "detail": f.detail} for f in fails[:5]],
            "warnings": list(getattr(j, "warnings", []) or []), "workdir": j.workdir,
            "log_tail": "\n".join([ln for ln in (j.xsim_stdout or "").splitlines() if ln.strip()][-8:])}


def run_agent(inp: AgentInput, runner: Runner, client, work_dir: str | Path, max_steps: int = 10,
              rerun_hypothesis: bool = True, vcd_loader: Callable[[str | None], Any] = default_vcd_loader,
              progress: Callable[[str], None] | None = None) -> AgentResult:
    say = progress or (lambda s: None)
    root = Path(work_dir)
    files = [str(p) for p in inp.rtl] + [str(inp.tb)]
    res = AgentResult(inp={"dut_dir": str(inp.dut_dir), "rtl": [p.name for p in inp.rtl], "tb": str(inp.tb),
                           "tb_top": inp.tb_top, "dut_top": inp.dut_top, "spec": inp.spec is not None,
                           "generated_tb": inp.generated_tb}, sim={})
    say("시뮬레이션 실행")
    j = runner(files, inp.tb_top, str(root / "sim"))
    res.sim = _sim_summary(j)
    res.warnings += res.sim["warnings"]
    if j.status == "PASS":
        res.tier = "pass"
        return res
    if j.status == "TIMEOUT":   # 3-1
        res.warnings.append("시뮬레이션이 시간 초과로 끝났습니다. 파형(VCD)은 중간에 끊긴 불완전한 파일입니다. "
                            "TB가 $finish에 도달하지 못하는 원인(멈춘 FSM, 오지 않는 핸드셰이크 등)을 먼저 보세요.")
        return res
    if j.status != "FAIL":      # COMPILE_ERROR / ELAB_ERROR / NO_VERDICT: Agent 대상 아님 (v1)
        res.notes.append(f"시뮬레이션 결과가 {j.status}라 Debug Agent를 실행하지 않았습니다 (v1은 TB가 FAIL한 경우만 디버깅).")
        return res
    if client is None:
        res.notes.append("LLM 설정이 없어 Debug Agent를 실행하지 않았습니다 (.env의 GEMINI_API_KEY, RVA_LLM_MODEL 확인).")
        return res

    def attempt(k: int) -> DebugRun:
        ws = workspace_from_files(inp.rtl, [inp.tb], j.xsim_stdout, vcd_tools=vcd_loader(j.vcd_path))
        ev = evidence_from_log(inp.dut_top or inp.tb_top, j.status, j.tb_verdict, ws.log, ws.list_files(),
                               spec_text=inp.spec)
        ev.waveform = initial_waveform(ws.vcd, ev.check_fails)
        ws.sim = make_sim_fn(runner, [inp.tb], inp.tb_top, root / f"agent{k}_sim")
        say(f"Debug Agent 실행 ({k}번째)")
        return debug_loop(ws, ev, client, max_steps=max_steps, korean=True,
                          on_step=lambda s: say(f"  step {s.step}: {s.kind}{' ' + s.tool if s.tool else ''}"))

    run = attempt(1)
    res.runs.append(run.to_dict())
    if run.status in TRANSPORT_FAIL:
        res.notes.append(f"1번째 실행이 전송 실패({run.status})로 끝나 다시 실행했습니다.")
        run = attempt(2)
        res.runs.append(run.to_dict())
    if run.status in LIMIT_STOP:
        res.notes.append(f"LLM 한도({run.status})로 멈췄습니다. 한도가 초기화된 뒤 다시 실행하세요.")
        res.tier, res.final_run = "unknown", len(res.runs) - 1
        return res
    res.final_run = len(res.runs) - 1
    res.tier = classify(run)
    if res.tier == "hypothesis" and rerun_hypothesis:
        second = attempt(len(res.runs) + 1)
        res.runs.append(second.to_dict())
        res.agreement = same_place(run.report, second.report)
        if classify(second) == "verified":
            res.final_run, res.tier = len(res.runs) - 1, "verified"
            res.notes.append("첫 실행은 가설이었고, 다시 실행해 TB를 통과하는 수정을 찾았습니다.")
        else:
            res.notes.append("가설이라 한 번 더 실행했습니다: " +
                             ("두 실행이 같은 위치를 가리킵니다 (그래도 검증된 수정은 없음)." if res.agreement
                              else "두 실행이 다른 위치를 가리킵니다. 결과를 신뢰하지 마세요."))
    return res


# ---------------------------------------------------------------------------------------------
# 근거 대조 (8-37)
# ---------------------------------------------------------------------------------------------
_STATUS_WORDS = [(re.compile(r"\bcompile[_ ]error\b|\bfailed to compile\b", re.I), "COMPILE_ERROR"),
                 (re.compile(r"\belab[_ ]error\b", re.I), "ELAB_ERROR"),
                 (re.compile(r"\bpass(?:ed|es)?\b", re.I), "PASS"),
                 (re.compile(r"\bfail(?:ed|s|ure)?\b", re.I), "FAIL")]
_NEGATION = re.compile(r"\bnot\b|n't\b|\bnever\b|\bno longer\b|\binstead of\b", re.I)
_MISMATCH = re.compile(r"\b(\d+)\s+mismatch", re.I)


def evidence_conflicts(run: dict) -> dict[int, str]:
    """8-37: 근거 문장이 인용한 rerun_sim 단계의 실제 결과(상태, 불일치 수)와 다르면 {단계: 실제 결과}.

    판별이 확실한 것만 본다: 상태 단어가 한 종류만 있고 부정어가 없을 때의 상태, "N mismatches"의 N.
    자유 서술(신호 값 해석 등)은 대조하지 않는다. 애매하면 표시하지 않는다 (잘못된 경고보다 놓치는 쪽).
    """
    sims: dict[int, dict] = {}
    for t in run.get("turns", []):
        try:
            act, obs = json.loads(t["assistant"]), json.loads(t["observation"])
        except (ValueError, TypeError, KeyError):
            continue
        if act.get("tool") == "rerun_sim" and "status" in obs:
            sims[t["step"]] = obs
    out: dict[int, str] = {}
    for e in ((run.get("report") or {}).get("evidence") or []):
        obs = sims.get(e.get("step")) if isinstance(e, dict) else None
        if obs is None:
            continue
        text = str(e.get("observation") or "")
        claimed = {st for rx, st in _STATUS_WORDS if rx.search(text)}
        if "COMPILE_ERROR" in claimed or "ELAB_ERROR" in claimed:
            claimed -= {"FAIL"}                 # "compile error"와 "failed to compile"은 FAIL 주장이 아니다
        wrong = len(claimed) == 1 and not _NEGATION.search(text) and claimed != {obs["status"]}
        m = _MISMATCH.search(text)
        if m and obs.get("mismatches") is not None and int(m.group(1)) != obs["mismatches"]:
            wrong = True
        if wrong:
            mm = f", 불일치 {obs['mismatches']}" if obs.get("mismatches") is not None else ""
            out[e["step"]] = f"{obs['status']}{mm}"
    return out


# ---------------------------------------------------------------------------------------------
# 리포트
# ---------------------------------------------------------------------------------------------
_TIER_TITLE = {
    "pass": "✅ PASS — 제출한 TB를 통과했습니다",
    "verified": "✅ 검증됨 — 원인과, TB를 통과하는 수정을 찾았습니다",
    "hypothesis": "⚠️ 가설 — 원인 후보는 있지만 검증된 수정이 없습니다",
    "unknown": "❔ 미확인 — 원인을 특정하지 못했습니다",
    "not_run": "— Debug Agent를 실행하지 않았습니다",
}


def render_report(r: AgentResult) -> str:
    i, s = r.inp, r.sim
    out = [f"# RVA 검증 리포트: {Path(i['dut_dir']).name}", "",
           f"## 결론: {_TIER_TITLE[r.tier]}", ""]
    if r.tier in RELIABILITY:
        out += [f"> {RELIABILITY[r.tier]}", ""]
    if r.tier == "pass":
        out += ["> 'PASS'는 제출한 TB의 검사 항목을 모두 통과했다는 뜻이다. TB가 검사하지 않는 동작은 확인하지 않았다.", ""]
    out += ["## 입력", "",
            "| 항목 | 값 |", "|---|---|",
            f"| RTL | {', '.join(i['rtl'])} |",
            f"| TB | `{i['tb']}` (top `{i['tb_top']}`){' — **LLM 생성 TB (신뢰도 낮음)**' if i['generated_tb'] else ' — 사람이 작성'} |",
            f"| spec | {'있음' if i['spec'] else '없음'} |",
            f"| RTL top | {i['dut_top'] or '판별 못함'} |", ""]
    out += ["## 시뮬레이션 (xsim)", "",
            f"- 결과: **{s.get('status')}** (TB 마커 {s.get('tb_verdict')}), 체크 {s.get('checks_total')}개 중 불일치 {s.get('mismatches')}개"]
    if s.get("first_failures"):
        out += ["- 처음 실패한 체크:"]
        out += [f"  - t={f['t_ps']} ps `{f['signal']}` 기대 {f['expected']} / 실제 {f['got']} {f['detail']}".rstrip()
                for f in s["first_failures"]]
    if s.get("status") not in ("PASS", "FAIL") and s.get("log_tail"):
        out += ["", "```", s["log_tail"], "```"]
    out.append("")
    if r.warnings:
        out += ["## 경고", ""] + [f"- {w}" for w in r.warnings] + [""]
    rep = r.report
    if rep:
        loc = rep.get("location") or {}
        out += ["## Agent 결과", "",
                f"- 판정: `{rep.get('verdict')}`, 확신도 {rep.get('confidence')}",
                f"- 위치: `{loc.get('file')}:{loc.get('line')}`" if loc else "- 위치: 없음",
                f"- 요약: {rep.get('summary_ko') or rep.get('summary')}",
                f"- 원인: {rep.get('root_cause_ko') or rep.get('root_cause')}", ""]
        fr = r.runs[r.final_run]
        if rep.get("evidence"):
            bad = evidence_conflicts(fr)        # 8-37
            out += ["근거 (Agent가 쓴 설명이다. 재시뮬레이션의 PASS/FAIL과 불일치 수만 실제 결과와 자동 대조했고, "
                    "나머지 서술은 대조하지 않았다):"] + \
                   [f"- step {e.get('step')}: {e.get('observation')}" +
                    (f" — ⚠️ **실제 도구 결과와 다름 (실제: {bad[e.get('step')]})**" if e.get("step") in bad else "")
                    for e in rep["evidence"]] + [""]
        ids = set(rep.get("fix_proposal_ids") or [])
        fixes = [p for p in fr.get("proposals", []) if p.get("id") in ids]
        if fixes:
            out += ["### 검증된 수정 (제출한 TB로 재시뮬레이션 PASS)", ""]
            for p in fixes:
                out += [f"`{p.get('file')}` {p.get('line')}행 — {p.get('rationale', '')}", "", "```diff", p.get("diff", "").rstrip(), "```", ""]
        elif fr.get("stripped_fix_ids"):
            out += [f"참고: Agent가 수정안 {fr['stripped_fix_ids']}을 제시했지만 재시뮬레이션 PASS가 확인되지 않아(FAIL 또는 미실행) 리포트에서 뺐다.", ""]
    if r.agreement is not None:
        out += [f"- 재실행 일치: {'같은 위치' if r.agreement else '다른 위치'}", ""]
    if r.notes:
        out += ["## 실행 메모", ""] + [f"- {n}" for n in r.notes] + [""]
    if r.runs:
        out += ["## Agent 실행 기록", "", "| 시도 | 상태 | 등급 | 단계 | LLM 호출 |", "|---|---|---|---|---|"]
        out += [f"| {k + 1} | {x['status']} | {classify(x)} | {x['n_steps']} | {x['llm_calls']} |" for k, x in enumerate(r.runs)]
        out.append("")
    out += ["---", "판정 기준은 제출한 TB다 (골든 없음). TB 품질이 이 리포트의 정확도 상한이다."]
    return "\n".join(out) + "\n"
