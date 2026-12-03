"""8-38: 여러 곳을 같이 고쳐야 하는 수정 (가짜 sim + 가짜 LLM, Vivado/네트워크 불필요).

async FIFO 사례를 줄여서 재현한다: 새 신호 선언(제안 1) + 사용처 변경(제안 2). 제안 2만 적용하면 COMPILE_ERROR.
확인 사항
- rerun_sim(proposal_ids)은 조합을 함께 적용하고, 조합으로 캐시하며, 겹치는 패치는 실행 횟수를 쓰지 않고 거부한다.
- COMPILE_ERROR면 컴파일러 메시지가 논리 이름으로 바뀌어 Agent에게 간다.
- F5는 PASS한 조합 기준이고, 보고서가 조합 일부만 적으면 나머지를 채운다.
- check_fix는 조합을 함께 적용한다. run_agent 등급은 verified가 된다.
"""

import json
from pathlib import Path

import pytest

from core.agent_run import classify, collect_input, render_report, run_agent
from core.debug_loop import strip_unverified_fixes
from core.debug_tools import DebugWorkspace, dispatch_debug
from core.evaluator import Judged, format_error
from core.models import ErrorItem
from core.fix_verify import check_fix, sim_summary
from llm import FakeLLM, LLMClient

BUGGY = "module a(input x, output y);\n  // decl\n  assign y = ~x;\nendmodule\n"
GOLDEN = "module a(input x, output y);\n  wire t = x;\n  assign y = t;\nendmodule\n"
DECL = {"file": "rtl/a.v", "find": "  // decl\n", "replace": "  wire t = x;\n"}
USE = {"file": "rtl/a.v", "find": "assign y = ~x;", "replace": "assign y = t;"}
ERR = r"xvlog VRFC 10-2989: 't' is not declared [C:\runs\agent1_sim\B07\sim1\rtl\a.v:3]"


def judge(a: str) -> tuple[str, list[str]]:
    if "= t;" in a and "wire t" not in a:
        return "COMPILE_ERROR", [ERR]
    return ("PASS" if "~" not in a else "FAIL"), []


def sim(rtl):
    st, errs = judge(rtl["rtl/a.v"])
    out = {"status": st, "tb_verdict": None, "n_check_fails": 0, "checks_total": 1, "mismatches": 0, "first_failures": []}
    return {**out, "errors": errs} if errs else out


def mk_ws():
    ws = DebugWorkspace({"rtl/a.v": BUGGY}, {"tb/tb.v": "module tb; endmodule\n"}, "log")
    ws.sim = sim
    return ws


def propose_both(ws):
    return [dispatch_debug(ws, "propose_fix", p)["proposal_id"] for p in (DECL, USE)]


def test_단독_제안은_컴파일_에러와_메시지_조합은_PASS():
    ws = mk_ws()
    d, u = propose_both(ws)
    one = dispatch_debug(ws, "rerun_sim", {"proposal_id": u})
    assert one["status"] == "COMPILE_ERROR" and one["proposal_id"] == u
    assert one["errors"] == ["xvlog VRFC 10-2989: 't' is not declared [rtl/a.v:3]"]     # 실제 경로(B07)는 지워진다
    both = dispatch_debug(ws, "rerun_sim", {"proposal_ids": [u, d]})
    assert both["status"] == "PASS" and both["proposal_ids"] == [d, u] and "proposal_id" not in both
    again = dispatch_debug(ws, "rerun_sim", {"proposal_ids": [d, u]})
    assert again["cached"] is True and ws.sim_runs == 2 and set(ws.sim_results) == {(u,), (d, u)}


def test_겹치는_패치는_실행_횟수를_쓰지_않고_거부한다():
    ws = mk_ws()
    d, u = propose_both(ws)
    alt = dispatch_debug(ws, "propose_fix", {**USE, "replace": "assign y = x;"})["proposal_id"]
    r = dispatch_debug(ws, "rerun_sim", {"proposal_ids": [u, alt]})
    assert "하나의 propose_fix로 합쳐라" in r["error"] and ws.sim_runs == 0


@pytest.mark.parametrize("args", [{"proposal_ids": 2}, {"proposal_ids": ["2"]}, {"proposal_id": "2"}])
def test_id를_숫자나_문자열로_줘도_받는다(args):
    ws = mk_ws()
    propose_both(ws)
    assert dispatch_debug(ws, "rerun_sim", args)["proposal_ids"] == [2]


def test_id가_없으면_오류():
    ws = mk_ws()
    propose_both(ws)
    assert "필요함" in dispatch_debug(ws, "rerun_sim", {})["error"]
    assert "[9]" in dispatch_debug(ws, "rerun_sim", {"proposal_ids": [1, 9]})["error"]


def test_F5는_조합_일부만_적은_보고서를_조합_전체로_채운다():
    """async FIFO처럼 84행 제안(2)만 적어도 PASS 조합 (1, 2)가 있으면 둘 다 남는다."""
    ws = mk_ws()
    ws.sim_results = {(2,): {"status": "COMPILE_ERROR"}, (1, 2): {"status": "PASS"}}
    rep, removed = strip_unverified_fixes({"fix_proposal_ids": [2]}, ws)
    assert rep["fix_proposal_ids"] == [1, 2] and removed == []


def test_F5는_가장_많이_겹치고_작은_조합_하나를_고른다():
    ws = mk_ws()
    ws.sim_results = {(1,): {"status": "PASS"}, (1, 3): {"status": "PASS"}, (4,): {"status": "PASS"}}
    rep, removed = strip_unverified_fixes({"fix_proposal_ids": [1, 4]}, ws)
    assert rep["fix_proposal_ids"] == [1] and removed == [4]
    rep, removed = strip_unverified_fixes({"fix_proposal_ids": [1, 3]}, ws)
    assert rep["fix_proposal_ids"] == [1, 3] and removed == []


def test_check_fix는_조합을_함께_적용한다():
    ws = mk_ws()
    propose_both(ws)
    props = [p.to_dict() for p in ws.proposals]
    r = check_fix({"fix_proposal_ids": [2, 1]}, props, {"rtl/a.v": BUGGY}, {"rtl/a.v": GOLDEN}, sim)
    assert r.category == "fixed_golden" and len(r.results) == 1 and r.results[0]["ids"] == [1, 2]
    r1 = check_fix({"fix_proposal_ids": [2]}, props, {"rtl/a.v": BUGGY}, {"rtl/a.v": GOLDEN}, sim)
    assert r1.category == "still_fail" and r1.results[0]["status"] == "COMPILE_ERROR"


def test_시뮬레이션_요약에_컴파일_에러가_실린다():
    j = Judged("COMPILE_ERROR", None, "", 0.1, "w", None, [], [ERR])
    assert sim_summary(j)["errors"] == [ERR]
    assert "errors" not in sim_summary(Judged("PASS", "PASS", "[TB] PASS\n", 0.1, "w"))


# ---------------------------------------------------------------------------------------------
# run_agent 전체 흐름 (async FIFO 재현)
# ---------------------------------------------------------------------------------------------
TB = ('module tb;\n  initial begin\n    $display("CHECK_FAIL t=1 ns sig=y exp=1 got=0");\n'
      '    $display("[TB] PASS");\n    $display("[TB] FAIL: 1");\n  end\nendmodule\n')


class Runner:
    def __init__(self):
        self.calls = []

    def __call__(self, files, top, workdir):
        self.calls.append(workdir)
        a = next(f for f in files if f.replace("\\", "/").endswith("/a.v"))
        st, errs = judge(Path(a).read_text(encoding="utf-8"))
        log = {"FAIL": "CHECK_FAIL t=27 ns sig=y exp=1 got=0\nCHECKS total=10 mismatches=1\n[TB] FAIL: 1\n",
               "PASS": "CHECKS total=10 mismatches=0\n[TB] PASS\n"}.get(st, "")
        return Judged(st, {"FAIL": "FAIL", "PASS": "PASS"}.get(st), log, 0.1, workdir, None, [], errs)


def tool(name, **a):
    return json.dumps({"thought": "t", "action": "tool", "tool": name, "args": a})


def test_run_agent는_조합으로_확인한_수정을_검증됨으로_낸다(tmp_path):
    d = tmp_path / "fifo"
    (d / "rtl").mkdir(parents=True)
    (d / "tb").mkdir()
    (d / "rtl" / "a.v").write_text(BUGGY)
    (d / "tb" / "tb_a_sc.v").write_text(TB)
    inp, problems, _ = collect_input(d)
    assert not problems
    rep = {"verdict": "rtl_bug", "location": {"file": "rtl/a.v", "line": 3}, "summary": "s", "root_cause": "c",
           "evidence": [{"step": 3, "observation": "o"}], "fix_proposal_ids": [2], "confidence": "high"}
    flow = [tool("propose_fix", **DECL), tool("propose_fix", **USE),
            tool("rerun_sim", proposal_id=2),                 # 단독: COMPILE_ERROR + 메시지
            tool("rerun_sim", proposal_ids=[1, 2]),           # 함께: PASS
            json.dumps({"thought": "d", "action": "final", "report": rep})]
    res = run_agent(inp, Runner(), LLMClient(FakeLLM(flow)), tmp_path / "work")
    run = res.runs[res.final_run]
    assert res.tier == "verified" and classify(run) == "verified" and len(res.runs) == 1
    assert run["report"]["fix_proposal_ids"] == [1, 2] and run["stripped_fix_ids"] == []
    obs = json.loads(run["turns"][2]["observation"])
    assert obs["status"] == "COMPILE_ERROR" and "is not declared" in obs["errors"][0] and "B07" not in obs["errors"][0]
    md = render_report(res)
    assert "+  wire t = x;" in md and "+  assign y = t;" in md          # 조합의 diff가 모두 실린다


def test_에러_한_줄_형식():
    e = ErrorItem("xvlog", "VRFC 10-2989", "'t' is not declared", file="C:/w/rtl/a.v", line=3)
    assert format_error(e) == "xvlog VRFC 10-2989: 't' is not declared [C:/w/rtl/a.v:3]"
    assert format_error(ErrorItem("xelab", None, "boom")) == "xelab: boom"


def test_debug_loop는_기본으로_JSON_모드를_요청하고_기록한다():
    from core.debug_loop import debug_loop
    from core.debug_protocol import Evidence
    ws = mk_ws()
    fake = FakeLLM([json.dumps({"thought": "d", "action": "final", "report": {
        "verdict": "unknown", "summary": "s", "root_cause": "c", "evidence": [], "fix_proposal_ids": [],
        "confidence": "low"}})])
    ev = Evidence("a", "FAIL", "FAIL", [], 0, 1, 1, ws.list_files())
    run = debug_loop(ws, ev, LLMClient(fake), max_steps=2)
    assert fake.calls and all(r.json_mode for r in fake.calls)
    assert run.to_dict()["json_mode"] is True


def test_debug_loop는_버려진_빈_응답의_종료_설명을_남긴다():
    from core.debug_loop import debug_loop
    from core.debug_protocol import Evidence
    from llm.base import LLMResponse

    class Prov(FakeLLM):
        def generate(self, request):
            r = super().generate(request)
            if not r.text:
                r.finish_reason, r.finish_message = "MALFORMED_FUNCTION_CALL", "Malformed function call: read_rtl()"
            return r

    final = json.dumps({"thought": "d", "action": "final", "report": {
        "verdict": "unknown", "summary": "s", "root_cause": "c", "evidence": [], "fix_proposal_ids": [], "confidence": "low"}})
    ws = mk_ws()
    run = debug_loop(ws, Evidence("a", "FAIL", "FAIL", [], 0, 1, 1, ws.list_files()), LLMClient(Prov(["", final])), max_steps=2)
    st = run.to_dict()["steps"][0]
    assert st["retry_reasons"] == ["MALFORMED_FUNCTION_CALL"] and st["retry_messages"] == ["Malformed function call: read_rtl()"]
    assert st["finish_message"] is None
