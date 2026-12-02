"""평가 하네스: 골든 DUT와 버그 변형본을 일괄 실행해 TB의 버그 탐지 결과를 수집한다.

이 단계는 결정적 구간(실행, 로그 판정)만 쓴다. LLM/Agent 없이 "TB가 버그를 잡는가"를 먼저 잰다.
Agent 평가(원인 위치 정확도 등)는 같은 변형 세트와 정답 메타데이터를 그대로 재사용한다.

판정 규칙
- 골든이 PASS가 아니면 평가를 중단한다 (기준선이 깨지면 이후 수치는 의미가 없다).
- 일반 변형: FAIL이면 detected, PASS/NO_VERDICT이면 survived (TB가 못 잡음),
             COMPILE_ERROR/ELAB_ERROR/TIMEOUT이면 invalid (변형이 잘못 만들어짐 → 점수에서 제외하고 경고).
- 동등 변형: 생존이 정상(equivalent_ok), 잡히면 메타데이터 오류(equivalent_unexpected_detect).
- mutation score = detected / (detected + survived). invalid와 동등 변형은 분모에서 뺀다.
"""

from __future__ import annotations

import re
from collections import Counter
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Callable

from core.bugs import Bug, apply_bug

_UNIT_PS = {"fs": 0.001, "ps": 1, "ns": 1_000, "us": 1_000_000, "ms": 1_000_000_000}
_CHECK_FAIL = re.compile(
    r"^CHECK_FAIL t=(?P<t>\d+)(?:\s*(?P<unit>fs|ps|ns|us|ms))?\s+sig=(?P<sig>\S+)\s+"
    r"exp=(?P<exp>\S+)\s+got=(?P<got>\S+)(?P<detail>[^\r\n]*)", re.M)
_CHECKS = re.compile(r"^CHECKS total=(?P<total>\d+) mismatches=(?P<mm>\d+)", re.M)


@dataclass
class Judged:
    """한 번 실행하고 판정한 결과 (실행기와 분리해서 하네스를 시뮬레이터 없이 테스트한다)."""
    status: str
    tb_verdict: str | None
    xsim_stdout: str
    duration_s: float
    workdir: str
    vcd_path: str | None = None
    warnings: list[str] = field(default_factory=list)   # 8-35 재실행 같은 판정 보정 기록
    errors: list[str] = field(default_factory=list)     # 8-38 COMPILE/ELAB_ERROR일 때 컴파일러 에러 메시지 (최대 3개)


Runner = Callable[[list, str, str], Judged]

CRASH_RETRY_NOTE = "xsim이 [TB] PASS와 $finish 뒤 종료 중 비정상 종료해 재실행함"


def judge_with_crash_retry(run_once: Callable[[str], tuple], workdir: str) -> tuple:
    """8-35: 종료 크래시면 새 폴더에서 1회 재실행한다. run_once(workdir) -> (RunResult, SimResult).

    돌려주는 값: (RunResult, SimResult, warnings). 재실행이 PASS면 그 결과, 두 번 다 같은 종료 크래시면
    로그 근거(TB PASS, $finish 도달)로 PASS + 경고, 재실행이 다른 결과(진짜 FAIL 등)면 재실행 결과를 쓴다.
    """
    from core.analyzer import crashed_after_pass

    rr, res = run_once(workdir)
    if not crashed_after_pass(res):
        return rr, res, []
    rr2, res2 = run_once(workdir + "_retry")
    if crashed_after_pass(res2):
        res2.status = "PASS"
        return rr2, res2, [CRASH_RETRY_NOTE + " (두 번 모두 종료 크래시, 로그 판정으로 PASS)"]
    return rr2, res2, [CRASH_RETRY_NOTE + f" (재실행 결과 {res2.status})"]     # (files, top, workdir) -> Judged


@dataclass
class CheckFail:
    t_ps: int | None
    signal: str
    expected: str
    got: str
    detail: str = ""                          # got 뒤의 나머지 (TB가 찍은 실패 순간 상태, 예: "(bit=3 CS=0 busy=1)")


def parse_check_fails(stdout: str) -> list[CheckFail]:
    """TB의 CHECK_FAIL 줄을 읽는다. 시각 단위가 없으면 t_ps는 None."""
    out = []
    for m in _CHECK_FAIL.finditer(stdout):
        unit = m.group("unit")
        t = int(int(m.group("t")) * _UNIT_PS[unit]) if unit else None
        out.append(CheckFail(t, m.group("sig"), m.group("exp"), m.group("got"), m.group("detail").strip()))
    return out


def parse_checks(stdout: str) -> tuple[int | None, int | None]:
    m = _CHECKS.search(stdout)
    return (int(m.group("total")), int(m.group("mm"))) if m else (None, None)


@dataclass
class BugResult:
    bug_id: str
    type: str
    equivalent: bool
    outcome: str                  # detected | survived | invalid | equivalent_ok | equivalent_unexpected_detect
    status: str
    tb_verdict: str | None
    line: int | None
    first_fail_signal: str | None = None
    first_fail_time_ps: int | None = None
    n_mismatches: int | None = None
    total_checks: int | None = None
    duration_s: float = 0.0
    workdir: str = ""


@dataclass
class EvalReport:
    dut: str
    golden: dict
    aborted: bool
    results: list[BugResult] = field(default_factory=list)

    def to_dict(self) -> dict:
        return {"dut": self.dut, "golden": self.golden, "aborted": self.aborted,
                "summary": summarize(self.results), "results": [asdict(r) for r in self.results]}


def classify(bug: Bug, status: str) -> str:
    if status in ("COMPILE_ERROR", "ELAB_ERROR", "TIMEOUT"):
        return "invalid"
    detected = status == "FAIL"
    if bug.equivalent:
        return "equivalent_unexpected_detect" if detected else "equivalent_ok"
    return "detected" if detected else "survived"


def summarize(results: list[BugResult]) -> dict:
    c = Counter(r.outcome for r in results)
    scored = [r for r in results if r.outcome in ("detected", "survived")]
    det = c["detected"]
    by_type: dict[str, dict] = {}
    for r in scored:
        t = by_type.setdefault(r.type, {"detected": 0, "survived": 0})
        t[r.outcome] += 1
    return {
        "total": len(results),
        "detected": det,
        "survived": c["survived"],
        "invalid": c["invalid"],
        "equivalent_ok": c["equivalent_ok"],
        "equivalent_unexpected_detect": c["equivalent_unexpected_detect"],
        "mutation_score": (det / len(scored)) if scored else None,
        "by_type": by_type,
        "survivors": [r.bug_id for r in results if r.outcome == "survived"],
        "problems": [r.bug_id for r in results
                     if r.outcome in ("invalid", "equivalent_unexpected_detect")],
    }


def evaluate(bugs: list[Bug], golden_rtl_dir: str | Path, tb_path: str | Path, top: str,
             runner: Runner, work_root: str | Path, dut: str = "dut",
             progress: Callable[[str], None] | None = None) -> EvalReport:
    """골든을 먼저 돌리고, PASS일 때만 변형을 하나씩 실행한다."""
    say = progress or (lambda s: None)
    golden_dir, root = Path(golden_rtl_dir), Path(work_root)
    root.mkdir(parents=True, exist_ok=True)
    rtl_files = sorted(str(p) for p in golden_dir.glob("*.v"))

    say("golden 실행")
    g = runner(rtl_files + [str(tb_path)], top, str(root / "golden"))
    golden = {"status": g.status, "tb_verdict": g.tb_verdict, "duration_s": g.duration_s,
              "workdir": g.workdir}
    if not (g.status == "PASS" and g.tb_verdict == "PASS"):
        say("골든이 PASS가 아니라 평가를 중단합니다")
        return EvalReport(dut, golden, aborted=True)

    report = EvalReport(dut, golden, aborted=False)
    for i, bug in enumerate(bugs, 1):
        say(f"[{i}/{len(bugs)}] {bug.id}")
        applied = apply_bug(bug, golden_dir, root / bug.id / "rtl")
        files = sorted(str(p) for p in applied.rtl_dir.glob("*.v")) + [str(tb_path)]
        j = runner(files, top, str(root / bug.id / "run"))
        fails = parse_check_fails(j.xsim_stdout)
        total, mm = parse_checks(j.xsim_stdout)
        report.results.append(BugResult(
            bug_id=bug.id, type=bug.type, equivalent=bug.equivalent,
            outcome=classify(bug, j.status), status=j.status, tb_verdict=j.tb_verdict,
            line=applied.line,
            first_fail_signal=fails[0].signal if fails else None,
            first_fail_time_ps=fails[0].t_ps if fails else None,
            n_mismatches=mm, total_checks=total,
            duration_s=j.duration_s, workdir=j.workdir))
    return report


MAX_ERRORS = 3


def format_error(e) -> str:
    """ErrorItem 한 건을 한 줄로 (Agent가 읽는다. 경로는 호출한 쪽에서 논리 이름으로 바꾼다)."""
    where = f" [{e.file}:{e.line}]" if e.file else ""
    return f"{e.stage} {e.code or ''}: {e.message}{where}".replace(" :", ":")[:300]


def xsim_runner() -> Runner:
    """실제 Vivado(XsimSim + analyze)로 실행하는 Runner. Vivado가 필요하다."""
    from core.analyzer import analyze
    from sim.xsim import XsimSim

    sim = XsimSim()

    def run(files: list, top: str, workdir: str) -> Judged:
        def once(wd: str):
            rr = sim.run(files, top, wd)
            return rr, analyze(rr)

        rr, res, warnings = judge_with_crash_retry(once, workdir)
        xs = next((s.stdout for s in rr.steps if s.name == "xsim"), "")
        errs = []
        if res.status in ("COMPILE_ERROR", "ELAB_ERROR"):
            errs = [format_error(e) for e in res.errors if e.stage == res.failed_stage][:MAX_ERRORS]
        return Judged(res.status, res.tb_verdict, xs, rr.total_duration_s,
                      str(res.workdir), res.vcd_path, warnings, errs)

    return run