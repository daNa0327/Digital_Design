# CLAUDE.md — RTL Verification AI Agent (RVA)

> 프로젝트 루트(`Agent/`)에 두고 커밋한다. 개인 환경·계획·진로 관련 내용은 `CLAUDE.local.md`(gitignore)에 있다. 두 파일을 모두 읽는다.
> 이 파일과 실제 코드/NOTES가 다르면 **코드와 `docs/<버전>/NOTES_ps*.md`가 맞고**, 이 파일을 고친다.

## 1. 작업 규칙

- 한국어로 답한다. 현실적, 구체적, 직설적, 구조적으로. 가능하면 표, 우선순위, 장단점, 추천 순서를 쓴다.
- 이 프로젝트의 핵심 메시지는 "AI로 Verilog를 작성"이 아니라 **"AI로 RTL 검증 프로세스를 자동화"**다.
- 사용자가 기술적으로 틀리게 이해한 내용은 맞다고 하지 말고 "그 부분은 조금 다르게 이해해야 해"로 시작해 (이해한 내용 → 실제 개념 → 차이의 이유 → 짧은 예) 순서로 고친다.
- **결과의 한계를 숨기지 않는다.** Icarus에서만 확인한 것, 가정한 것, 낙관적인 수치, xsim 미확인은 반드시 그렇게 표시한다.
- 확정 표현("이것만 하면 된다")을 쓰지 않고, 모르는 것을 아는 척하지 않는다.
- 단계는 작게 나누고 단계마다 pytest로 확인한 뒤 git 커밋한다. 커밋 전에 diff 요약을 보여준다.
- Phase가 끝나면 (a) 끝난 Phase의 `docs/<버전>/NOTES_ps<N>.md`를 새로 쓰고 (b) 이전 NOTES와 `README.md`를 갱신한다.
- 코드를 줄 때는 설계 개념 → 구조 → 코드 → 테스트 → 확인 포인트 순으로 설명한다. "완성된 코드 작성해줘"라고 명확히 요청받으면 완성 코드를 바로 준다.
- 에러가 오면: 원인 → 관련 RTL/도구 개념 → 수정 방법 → 수정 코드 → 왜 맞는지 → 검증 방법.

## 2. 환경

- Windows + PowerShell, Python `.venv`
- **Vivado 2024.2 xsim이 주 시뮬레이터**(xvlog → xelab → xsim, VCD). Icarus Verilog + GTKWave는 보조.
- LLM: 무료 티어 Gemini(`llm/` 모듈, 캐시와 레이트리미터 포함). API 비용이 안 드는 쪽을 유지한다.
- **샌드박스에는 Vivado가 없을 수 있다.** xsim 결과는 사용자 PC에서만 확정된다. Icarus 통과가 xsim 통과를 보장하지 않는다(실제로 변수 선언 순서, TB watchdog 시간, 같은 시각 `fork` 실행 순서, 종료 중 크래시에서 xsim 전용 문제가 나왔다).

## 3. 프로젝트 개요 (RVA v1 + v1.5, 완료)

Agent 버전 로드맵(2026-12-23 갱신, README 기준): **v1** Verilog RTL 기능 검증 자동화 → **v1.5** 반복 측정으로 변동 폭 확정 후 v1 동결 → **v2** SystemVerilog + UVM (직접 만든 Sync FIFO UVM → 직접 설계한 RV32I pipeline CPU + UVM, 실제 개발 버그와 비교, SVA 포함, 2026 겨울방학 ~ 2027 1학기) → **v2.5** v2 개선(2027 여름방학) → **v3** PPA 분석 리포트 (2026-12-03 추가: Vivado 합성·구현 리포트(timing, utilization, power) 파싱 → critical path 원인 해석 → 개선안, 수치는 파서가 뽑고 LLM은 해석·요약만, 개선안은 재합성으로 검증, 2027 2학기) → **v3.5** v3 개선(2027 겨울방학). v2.5와 v3.5의 범위는 앞 버전 결과를 보고 판정 기준을 먼저 정한 뒤 확정.
v1.5 나머지 항목(여러 곳 수정 세트), Verilog DUT 추가, 모델 비교는 **하지 않는다**. 최종 목표, v2 완료 기준 5개, v3 완료 기준 4개는 `README.md` "최종 목표" 절.

### 파이프라인
RTL → RTL 분석 → TB 생성(선택) → 시뮬레이션 → 로그 분석 → 파형(VCD) 분석 → 실패 감지 → 원인 분석 → 수정 제안 → 수정 검증 → Regression → Report

### 디렉터리 (요약)
```
core/     models, 로그 파서, rtl_analyzer, vcd_reader/vcd_tools, bugs(변형 주입), evaluator, agent_run(실사용),
          tb_generator/tb_prompt/tb_check/tb_repair, compile_gate,
          debug_loop/debug_protocol/debug_tools/debug_eval, fix_verify, eval_report/eval_compare
sim/      runner.py(run_tool, 타임아웃/프로세스 트리 종료), xsim 어댑터
llm/      base, client, config, gemini, cache, limiter, fake
scripts/  run_agent(실사용), run_eval, run_debug_eval, verify_fixes, run_dbg.ps1(측정 재시도), make_mutant_dut(데모용 변형 DUT), show_proposals, gen_tb, llm_ping,
          compare_eval, make_baseline_report, make_rtl_summary, show_rtl
dut/      sync_fifo/, spi/, uart/, i2c/ (각 rtl/, tb/, spec.md)
bugs/     sync_fifo/bugs.json, spi/bugs.json, uart/bugs.json, i2c/bugs.json (변형 카탈로그)
docs/     trouble_shooting_report.md(문제 82건, 전 버전 공통)
docs/v1/  NOTES_ps0.md ~ NOTES_ps8.md (Phase별 기록), plan_v1_remaining.md(v1 남은 일)
          (fix_design_ps8.md는 삭제, 커밋 bd83772에 남아 있음. 요약은 NOTES_ps8)
docs/v1.5/ case_async_fifo.md(첫 적용 사례), NOTES_838.md(v1.5-1 여러 곳 수정 검증), NOTES_json_mode.md(빈 응답·형식 오류 원인과 JSON 모드), NOTES_variance.md(변동 폭), NOTES_gate_reread.md(수정 ①·②, UART 기준), plan_improvement.md, **NOTES_v15.md(v1.5 종합, 동결 요약)**
tb_guide.md  run_agent용 TB 작성 규약 (프로젝트 루트)
reports/  run_agent 리포트. reports/test/ = 평가 리포트 (`run_debug_eval`, `verify_fixes` 기본 출력, 2026-12-06부터)
tests/    pytest (전체 675개가 기대값)
runs/     실행 결과(results.json, work/ 등)
```

### Phase 진행 상태
| Phase | 내용 | 상태 |
|---|---|---|
| 0–3 | 수동 xsim, XsimSim 어댑터, 로그 파서·판정, VCD Reader·Agent 도구 | ✅ |
| 4 | 골든 sync FIFO, 버그 주입, 평가 하네스 | ✅ |
| 5 | RTL Analyzer | ✅ |
| 6 | TB Generator(LLM 첫 도입), Compile Gate, LLM TB 평가 | ✅ |
| 7 | Debug Agent Loop, 7-5 수정안 검증(`rerun_sim`, `check_fix`) | ✅ |
| 8 | 새 DUT로 일반화 확인(SPI → UART → I2C), Regression/Report, 통합 실행(`run_agent.py` + `run_agent.bat`) | ✅ (2026-12-02, v1 완료) |
| v1.5 | 여러 곳 수정 검증, 근거 대조, JSON 모드, 변동 폭 측정, 수정 ①, held-out 재측정 (UART, 동결 후 I2C) | ✅ (2026-12-07, 태그 `rva-v1.5`) |

---

## 4. 핵심 설계 사실 (코드를 건드리기 전에 알아야 하는 것)

### 평가(골든 필요)와 실사용(골든 불필요)은 다르다
- `run_eval`, `run_debug_eval`, `verify_fixes`는 **Agent를 측정하기 위한 도구**라서 골든 RTL이 필요하다(버그를 심고 정답과 비교).
- 실사용 모드는 **RTL + spec + (사람이 쓴 TB)** 만 받는다. 판정 기준(오라클)은 골든이 아니라 TB다.
- 따라서 **TB 품질이 Agent 정확도의 상한**이다. TB 없이 Agent가 TB를 생성하는 모드는 신뢰도가 낮고(버그 있는 RTL에서 기대값을 만들면 버그를 정상으로 기대한다), 리포트에 그렇게 명시해야 한다. 기본 모드는 사람이 쓴 TB. 8-3의 `run_agent`는 이 구분을 지킨다.

### Debug Agent
- 한 턴에 JSON 액션 하나. 도구: `read_rtl`, `search_rtl`, `get_log_snippet`, `read_tb`, `list_signals`, `read_vcd_signal`, `sample_signals`, `propose_fix`, `rerun_sim`. `max_steps` 기본 10 (F1, 2026-11-26: 형식 오류와 거부된 보고서는 단계로 세지 않고 케이스당 `max_free_turns`=3까지 허용. spi0·uart0·i2c0 기준선은 8단계, 형식 오류도 단계로 셈).
- 결과 카테고리: `exact / near / wrong_line / wrong_file / not_rtl_bug / no_report`.
- `rerun_sim(proposal_ids=[...])`: 제안 여러 개를 같은 복사본에 함께 적용 + 원본 사람 TB로 재시뮬레이션 (v1.5, 8-38). 최대 3회, 조합별 캐시, **스텝을 소모**한다. COMPILE_ERROR면 컴파일러 에러(논리 이름)를 돌려준다. F5는 PASS한 조합 하나로 `fix_proposal_ids`를 맞춘다.
- `check_fix`: 사후 검증. 보고서 id를 함께 적용(겹치면 v1처럼 하나씩), 주석 제거 + 공백 압축 후 골든과 같은지 비교.

### TB 규약 (Agent가 로그를 파싱한다)
- `timescale` 지시문을 쓰지 않는다(xsim은 timescale이 있는 모듈과 없는 모듈이 섞이면 XSIM 43-4099 에러).
- 불일치는 `CHECK_FAIL t=.. sig=.. exp=.. got=..` 한 줄씩(최대 10개), 마지막에 `CHECKS total=.. mismatches=..` 와 `[TB] PASS` 또는 `[TB] FAIL: ...` 한 줄.
- 시간 초과 watchdog은 골든 종료 시간의 수 배 이내로 짧게 둔다(60ms로 뒀다가 xsim에서 TIMEOUT → invalid 처리된 사례가 있다).
- 변수는 사용 전에 선언한다(xsim은 선언 순서를 엄격히 본다).

### 변형 카탈로그 형식 (`bugs/<dut>/bugs.json`)
- 항목: `id, dut, type, file, find, replace, expect_count, description, equivalent`. 필요 시 `occurrence`.
- `type`은 `pointer/flag/reset/memory/guard/corner` 중 하나(`tests/test_bugs.py`가 sync_fifo 타입 집합 == `BUG_TYPES`를 단언하므로 임의로 늘리지 않는다).
- 동등 변형(`equivalent: true`)은 PASS가 정상(`equivalent_ok`). `TIMEOUT/COMPILE_ERROR/ELAB_ERROR`는 `invalid`로 분류되어 점수에서 빠진다.
- 새 DUT에서 `meta`에 `dut_top`을 지정하면 래퍼 top(예: `spi_system`)을 쓴다.

---

## 5. 측정된 결과 (v1.5 최종, 자세한 것은 `docs/v1.5/NOTES_v15.md`)

- **최종 Agent = 커밋 `274659b`** (v1 `2ef455f` + 8-38 조합 검증 + 8-37 근거 대조 + JSON 모드 + 수정 ①). 이후 `core/` 변경은 리포트 등급 문구(`agent_run.RELIABILITY`)뿐. 수정 ②는 미채택(`0414fbd` revert, 태그 `exp/fix2-rejected`), F3c도 미채택(태그 `exp/f3c-rejected`).
- 위치 exact, v1 최종 → v1.5 최종: sync_fifo 15 → 17/17 (회귀), SPI 22 → 23/30 (개발, 같은 조건 기준선 3회 19·17·20), UART 21 → 23/30 (held-out, 미리 정한 기준 통과), I2C 9 → 10/30 (held-out, 동결 후 2026-12-08 측정, 미리 정한 기준 통과). still_fail 모든 세트 0.
- 보고서 종류별 위치 정확도 (v1.5): 검증된 수정안 있음 개발 98%(110건)·UART held-out 95%(20건), 검증 안 된 `rtl_bug` 개발 44%(45건)·UART 57%(7건). 동결 후 I2C held-out은 검증됨 100%(7건)·검증 안 됨 31%(13건). v1 held-out 검증 안 됨은 13~14%. → `run_agent` 등급 근거.
- **같은 코드 SPI 3회의 exact 범위는 3**이다. 세트별 최종 수치는 1회 측정이라 v1 대비 +1~+2는 변동 범위 안이다. v1과 v1.5는 평가 프롬프트·`check_fix`·JSON 모드가 달라 같은 조건도 아니다. 개선을 주장하지 않는다.
- 남은 핵심 한계: 클럭 로직 유령 주장, 모듈 간 위상 버그(SPI B13·B14), 파형 도구 미사용(UART·I2C held-out 0회), I2C 같은 다중 모듈 프로토콜, 남은 MALFORMED(회당 9~14, 원인 확인 불가), 단계 배분(실사용 I2C B15, I2C held-out 인자 없는 호출 8회).

## 6. Phase 8 결과와 v1 이후 (가장 중요)

### 확정된 사실
- 평가 세트: sync_fifo(회귀), SPI(개발, 수정 근거), UART(held-out, 사용자 RTL 그대로), I2C(held-out, **RTL·TB·변형 모두 Claude 작성**이라 편향이 가장 큼). 사람 TB 기준선은 모두 xsim 30/30(sync_fifo 17/17), invalid 0. mutation score 100%는 TB를 변형 결과를 보고 보강한 뒤의 값이라 **낙관적**이다.
- SPI 골든은 사용자 원본의 start 위상 버그를 고친 버전이다 (`Master_FSM`에서 `start_q <= start && (state == IDLE)`를 spi_clk negedge에 래치). `Slave.v`는 Claude가 TB 포트에 맞춰 썼고 사용자의 실제 Slave와 다를 수 있다.
- 실사용 `run_agent`: 입력 검사 → xsim(종료 크래시면 1회 재실행) → FAIL이면 Agent → 등급 리포트(가설이면 1회 재실행해 위치 일치 표시). 실제 LLM 확인: v1 코드로 SPI B15(검증됨), B09(가설, 재실행 불일치), v1.5 코드로 UART B15(가설, 위치 맞음), I2C B15(미확인, 단계 부족) 각 1회. `run_agent.bat` 더블클릭 경로는 실제 LLM으로 확인하지 않았다.
- 리포트의 Agent 근거는 LLM이 쓴 설명이다 (8-37: B09에서 실제 FAIL을 PASS라고 쓴 근거가 나왔다). v1.5부터 `evidence_conflicts`가 `rerun_sim` 단계의 PASS/FAIL·불일치 수만 자동 대조해 다르면 ⚠️로 표시한다. 다른 서술은 대조하지 않는다.

### 규칙 (계속 유효)
- 측정은 사용자 PowerShell 탭에서 보이게 돌린다 (`scripts/run_dbg.ps1 -Dut <dut> -Label <label>`, 이어 돌릴 때 `-Resume`).
- Agent를 고칠 때는 결과를 보기 전에 판정 기준을 정하고, 바꾸면 바꿨다고 기록한다. 측정 중 코드 수정은 별도 worktree에서.
- 무료 Gemini 한도: 로컬 카운터 약 493~499회에서 Google이 먼저 막는다. 초기화는 PT 자정(한국 17시). 30케이스 세트 1회가 하루 할당량의 대부분이다.

### 다음 (순서)
1. ~~async FIFO 적용 사례 (0-5)~~ ✅ 2026-12-02: Agent가 `fifo_ctrl.v:84` 지목(가설), 사용자가 직접 수정해 PASS (`docs/v1.5/case_async_fifo.md`).
   → ~~v1.5 첫 항목 8-38~~ ✅ 2026-12-02: `rerun_sim(proposal_ids)` 조합 적용 + COMPILE_ERROR 메시지 전달 + F5·`check_fix` 조합 기준 + 규칙 7. async 수정 전 RTL 3/3 검증됨, sync_fifo 회귀 v15a exact 15/17·still_fail 0 (`docs/v1.5/NOTES_838.md`). **평가 프롬프트와 `check_fix` 정의가 바뀌어 v1 측정과 같은 조건이 아니다.**
2. ~~v1.5~~ ✅ 2026-12-07: 변동 폭(SPI 3회 범위 3, `NOTES_variance.md`) → 수정 ① 채택·② 미채택(`NOTES_gate_reread.md`) → UART held-out `v15u1` 23/30(미리 정한 기준 통과, 8-1절) → `run_agent` 실사용 UART·I2C → 동결 문서(`NOTES_v15.md`, README, 트러블슈팅 보고서 v1.5 절, 이 파일). JSON 모드(`NOTES_json_mode.md`), 근거 대조(8-37) 포함. 유령 주장·모듈 간 위상 버그는 v2(SVA).
   → **v1 동결 태그 `rva-v1.5` (2026-12-07).** v1은 이 태그로 보존한다(태그를 옮기지 않는다). v2는 폴더를 나누지 않고 같은 `core/`에서 이어서 개발한다. 문서만 `docs/v2/`로 나눈다. 미채택 실험 브랜치는 태그 `exp/f3c-rejected`, `exp/fix2-rejected`로 보존.
   → 동결 후 I2C held-out `v15i1` 10/30 (측정만, 코드 변경 없음, `NOTES_v15.md` 8-1절).
3. v2 준비: 사용자의 첫 UVM 환경이 돌면 xsim 실제 로그(PASS, `UVM_ERROR`, `UVM_FATAL`, SVA 실패, coverage 리포트)를 먼저 모은다. 이 PC에서 `-L uvm` 실행을 확인한 적 없음. v1은 `.v`와 TB 1개만 받고 `UVM_ERROR`를 읽지 못한다.
4. v2 (UVM 환경, SVA, CPU는 사용자가 작성):
   1. UVM 실행·판정: 모은 로그의 판정이 모두 맞고 기존 pytest 전체가 통과해야 한다. 재시뮬레이션은 같은 seed로 한다.
   2. Sync FIFO UVM (첫 대상, 2026-12-23 결정): 기존 변형 17개로 v1.5(17/17)보다 나빠지지 않는지 본다. SVA는 있을 때와 없을 때를 비교 측정한다("SVA로 파형 도구 미사용 문제를 푸는가").
   3. single-cycle RV32I + Python ISS 비교 = 개발 세트. Agent는 여기까지만 고친다.
   4. 5-stage pipeline + UVM = held-out. Agent를 고정하고 3회 반복 측정한다.
   - **CPU 버그는 single-cycle 첫날부터 기록**한다(증상, 처음 실패한 테스트, 원인 파일·행, 수정 커밋, 버그 직전 커밋). **고치기 전에 실패 상태를 커밋한다.** 커밋이 없으면 재현할 수 없어 평가에 못 쓴다. TB·ISS 쪽 버그도 구분해서 적는다. 완료 기준 3번이 이 기록에 달려 있다.

---

## 7. 포트폴리오/README 방향
- README는 취업용이다. "무엇을 설계했고 → 어떻게 구현/검증했고 → 어떤 문제를 해결했는가"가 드러나야 한다.
- 구성: Overview, Spec, Architecture, Block/FSM Diagram, Module Hierarchy, RTL, Testbench, Simulation, Waveform, Verification Result, Key Learning, Future Improvement.
- 정량 근거(mutation score, 위치 정확도, 수정 pass율)는 한계와 함께 쓴다. "AI가 만든 코드를 그대로 쓴다"를 AI 활용 역량으로 과대 포장하지 않는다. 사용자가 직접 분석하고 수정한 지점을 분명히 쓴다.
- async FIFO RTL에서 수동 분석으로 찾은 버그는 Agent 완성 후 사용자가 직접 수정했고 적용 사례로 문서화했다 (`docs/v1.5/case_async_fifo.md`). README에는 사용자가 분석·수정한 지점으로 쓴다.

---

## 8. 테스트
- `pytest -q` 전체 675개가 기대값 (2026-12-06, 수정 ① 채택·② revert·BOM 테스트 후). `tests/test_spi_dut.py` 9개, `tests/test_uart_dut.py` 3개, `tests/test_i2c_dut.py` 3개(Icarus 필요).
- Icarus가 없는 환경에서는 일부 테스트가 건너뛰거나 실패할 수 있다. 실패하면 환경 문제인지 코드 문제인지 구분해서 보고한다.
- `sim` 패키지(`sim/runner.py`)가 없으면 `core/compile_gate.py` import가 실패한다. 프로젝트 루트에서 실행한다.
