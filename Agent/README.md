# RTL Verification AI Agent (RVA)
RTL 검증 과정을 자동화하는 AI Agent 프로젝트입니다.

Verilog RTL과 사람이 쓴 self-checking Testbench를 넣으면 **시뮬레이션 → 로그 분석 → 실패 감지 → 원인 분석 → 수정 제안 → 수정 검증(재시뮬레이션) → 리포트**까지 자동으로 수행합니다. "AI가 Verilog 코드를 써준다"가 아니라 **"AI가 RTL 검증 과정을 자동화한다"**는 방향으로 설계했습니다.

시뮬레이터는 **Vivado 2024.2 (xsim)** 를 사용하며, 이후 SystemVerilog / UVM 확장을 고려해 시뮬레이터 부분을 어댑터로 분리했습니다. LLM은 무료 등급 Gemini를 쓰고, 컴파일·시뮬레이션·판정은 LLM 없이 결정적으로 동작합니다.

> 상태 표기: ✅ 구현·검증 완료 · 🚧 진행 중 · 📝 예정
> **현재: RVA v1 (Phase 0~8)과 v1.5 완료, 동결 태그 [`rva-v1.5`](https://github.com/daNa0327/Digital_Design/tree/rva-v1.5/Agent)** (2026-12-07, 동결 후 I2C held-out 측정 12-08). 다음은 v2(SystemVerilog + UVM) 준비.

## 📊 Verification Result (v1 → v1.5, 요약)

정답을 아는 버그(변형)를 골든 RTL에 하나씩 심고, 사람 TB가 실패시킨 케이스에서 Agent가 원인 위치를 맞히는지 측정했습니다.

| 세트 | 역할 | 원인 위치 exact: v1 기준선 → v1 최종 | **v1.5 최종** | 골든과 같은 수정안 (v1 → v1.5) | 틀린 수정안 보고 (still_fail) |
|---|---|---|---|---|---|
| sync FIFO | 회귀 | 15 → 15 / 17 | 17 / 17 | 15 → 14 | 0 |
| SPI | 개발 (수정 근거) | 16 → 22 / 30 | 23 / 30 (같은 조건 기준선 3회: 19, 17, 20) | 13 → 16 | 0 |
| UART | held-out | 19 → 21 / 30 | 23 / 30 | 20 → 18 | 0 |
| I2C | held-out | 7 → 9 / 30 | 10 / 30 (동결 후 측정) | 5 → 5 | 0 |

**실사용에서 의미 있는 결과: 보고서 종류별 신뢰도**

| Agent 보고서 | 개발 세트 (v1.5, SPI·sync FIFO 7회) | UART held-out (v1.5) | I2C held-out (v1.5, 동결 후) |
|---|---|---|---|
| ✅ 검증된 수정안 있음 (사람 TB로 재시뮬레이션 PASS) | 98% (110건) | 95% (20건) | 100% (7건) |
| ⚠️ 원인 주장만 있고 검증 안 됨 | 44% (45건) | 57% (7건) | 31% (13건, v1 14%) |

그래서 실사용 리포트(`run_agent`)는 결과를 **✅ 검증됨 / ⚠️ 가설 / ❔ 미확인**으로 나누고 등급별 측정 신뢰도를 함께 보여 줍니다. 검증된 보고서는 v1과 v1.5 모든 세트에서 95% 이상 맞았고, 검증 안 된 보고서는 세트에 따라 13~57%로 크게 흔들립니다(표본이 작음).

**v1.5에서 한 일** (기록 `docs/v1.5/NOTES_v15.md`)
- 재시뮬레이션이 수정 조각 여러 개를 함께 적용하고 컴파일 에러를 Agent에게 전달 (여러 곳 수정 검증)
- 리포트 근거와 재시뮬레이션 결과(PASS/FAIL, 불일치 수)를 자동 대조
- held-out 재측정: UART 23/30, I2C 10/30(동결 후, Agent 코드 변경 없음). 둘 다 측정 전에 정한 기준 통과
- LLM 응답 JSON 모드: 형식 오류(MALFORMED) 34→5, 빈 응답 재시도 12→2 (sync FIFO)
- 같은 코드 SPI 3회 반복으로 실행 간 변동 폭 측정 → exact 범위 3
- 3회 모두 틀린 케이스를 분석해 두 가지 수정안을 만들고, **측정 전에 판정 기준을 정해** 하나는 채택(타이밍 게이트가 첫 메시지 파형을 근거로 인정 + 이미 읽은 줄 재읽기는 단계로 세지 않음), 하나는 기준 미달로 되돌림

**한계 (숨기지 않고 적습니다)**
- 같은 코드로 SPI를 3회 돌리면 exact가 17~20으로 바뀝니다(케이스 단위로는 회당 6~11개가 바뀜). v1.5 최종 수치는 세트마다 1회 측정이라 **v1 대비 +1~+2는 변동 범위 안**이고, 위치 정확도가 올랐다고 주장하지 않습니다. 주장할 수 있는 것은 "v1.5 변경이 처음 보는 DUT(UART, I2C)에서 손해를 내지 않았다"까지입니다. v1과 v1.5는 평가 프롬프트·수정안 판정 정의·JSON 모드가 달라 같은 조건의 비교도 아닙니다.
- 확실히 해결된 것은 단계 부족, 보고서 없음, 형식 오류 중단, 틀린 수정안 보고(still_fail 0), 여러 곳 수정 검증 불가입니다.
- SPI·UART·I2C의 TB와 변형은 Claude가 작성했고, I2C는 RTL까지 Claude가 작성했습니다. 사람 TB의 mutation score 100%(모든 세트)는 TB를 변형 결과를 보고 보강한 뒤의 값이라 **낙관적**이며, Agent 측정용 정답 세트로만 씁니다.
- 클럭 로직에 대한 "유령 주장"(레지스터가 값을 유지한다는 걸 놓친 잘못된 타이밍 주장), 모듈 사이 위상 버그(SPI B13·B14)는 해결하지 못했습니다. 검증 안 된 보고서에만 나타나서 등급 표시로 드러냅니다. v2에서 SVA로 다룰 예정입니다.
- Agent는 파형 도구를 스스로 거의 쓰지 않습니다 (UART·I2C held-out 각 30케이스에서 0회). 첫 메시지에 실패 신호 파형을 넣어 보완했습니다.

자세한 기록: v1 `docs/v1/NOTES_ps8.md`, v1.5 종합 `docs/v1.5/NOTES_v15.md`, 문제 82건의 원인과 처리 `docs/trouble_shooting_report.md`, 적용 사례 `docs/v1.5/case_async_fifo.md`.

## 🔍 직접 분석하고 해결한 문제 (예)

| 문제 | 원인 | 해결 |
|---|---|---|
| **async FIFO 언더플로 (적용 사례)**: 마지막 데이터를 읽은 뒤 한 번 더 읽힘 | `empty`만 증가 전 읽기 포인터로 비교 (`full`은 다음 포인터) | Phase 0에 수동 분석으로 의심 → v1 완성 후 `run_agent`가 `fifo_ctrl.v:84` 지목 → 직접 `rd_gray_next`로 비교하도록 수정해 PASS. Agent가 "검증됨"까지 못 간 이유(재시뮬레이션이 수정 조각을 하나씩만 적용)를 분석해 v1.5에서 고침: 재시뮬레이션이 수정 조각을 함께 적용하고 컴파일 에러 메시지를 Agent에게 전달 → 수정 전 RTL로 다시 돌려 3/3 "검증됨" (회귀 sync_fifo exact 15/17 유지) |
| SPI RTL에서 start가 `spi_clk` High일 때 들어오면 첫 비트 소실 | `CS`는 조합으로 즉시 내려가고 TX는 negedge로 비트를 셈 (위상 경쟁) | `start_q <= start && (state == IDLE)`를 negedge에 래치. 단순 래치안은 DONE 중 start에서 실패함을 시나리오로 구분 |
| UART TB가 Icarus는 PASS, xsim은 FAIL | 같은 시각 `fork` 분기의 실행 순서가 시뮬레이터마다 다름 | 시나리오 시점을 명확히 분리. Icarus 통과가 xsim 통과를 보장하지 않음 |
| xsim이 `[TB] PASS` 뒤 종료 중 크래시해 PASS를 FAIL로 판정 | 종료 코드만 보고 판정 | 크래시 패턴을 판별해 1회 재실행, 반복되면 PASS + 경고 |
| Agent가 FAIL한 수정안을 "검증됨"으로 보고 | LLM이 프롬프트 규칙을 어김 | 재시뮬레이션 PASS가 아닌 수정안을 코드로 제거 (규칙이 아니라 코드로 보장) |
| `xsim` 종료 코드가 `$error`/`$fatal`에도 0 | 시뮬레이터 동작 (실측) | 판정을 종료 코드가 아니라 로그 마커로 |

## 🚀 사용 방법 (`run_agent`)

1. `dut/<이름>/`에 `rtl/*.v`, `tb/<self-checking TB 1개>`, `spec.md`(권장)를 넣습니다. TB 작성 규약은 `tb_guide.md`.
2. `run_agent.bat <이름>`을 실행합니다. 더블클릭(인자 없음)하면 `dut/` 후보를 보여 주고 폴더 이름을 입력받습니다.
3. 결과는 `reports/agent_<이름>_<시각>.md`(리포트)와 `runs/agent_<이름>_<시각>/result.json`에 생깁니다.

```powershell
run_agent.bat spi --check-only                       # 입력 검사만 (LLM, 시뮬레이션 없음)
python -m scripts.run_agent --dut spi                # 같은 동작을 Python으로
python -m scripts.make_mutant_dut --dut spi --bug B15   # 데모: 버그를 심은 DUT 폴더 (정답은 화면에만)
python -m scripts.run_agent --dut runs\mutant_dut\spi_B15
```

```text
입력 검사 (RTL·TB 존재, TB 1개, [TB] 마커, top 추정, timescale, spec)
  → xsim 실행 (종료 크래시면 1회 재실행)
  → PASS면 끝 / FAIL이면 Debug Agent
  → ✅ 검증됨: 재시뮬레이션 PASS한 수정 diff를 리포트에
     ⚠️ 가설: 검증 없는 원인 주장 → Agent를 한 번 더 실행해 위치 일치 여부 표시
     ❔ 미확인
```

| 원칙 | 내용 |
|---|---|
| 판정 기준은 사람 TB | 골든 RTL이 없는 실사용에서는 TB가 오라클입니다. **TB 품질이 리포트 정확도의 상한**입니다. |
| 생성 TB는 신뢰도 낮음 | `--generated-tb`면 리포트에 표시합니다. 버그 있는 RTL에서 기대값을 만들면 버그를 정상으로 기대하기 때문입니다. |
| 자동 수정 없음 | 수정안은 diff로 제안만 합니다. RTL 적용은 사람이 합니다. |
| 정직한 리포트 | 등급별 측정 신뢰도, "검증됨은 TB가 검사하는 동작만 보장", Agent 근거는 도구 결과와 대조하지 않은 설명임을 리포트에 적습니다. |

실제 LLM 확인(SPI 변형 2개, 각 1회): B15는 LLM 4회로 ✅ 검증됨(골든과 같은 수정), B09는 ⚠️ 가설로 두 실행이 다른 위치를 가리켜 "신뢰하지 마세요" 경고 (정답은 둘 다 못 맞힘).

## 📁 Folder Description

| 폴더 | 역할 | 상태 |
|---|---|---|
| `core/` | 데이터 모델, 로그 파서, 판정(`analyze`), VCD 읽기와 Agent용 VCD 도구, 버그 주입, 평가 하네스, RTL Analyzer, TB Generator·Compile Gate·수리 루프, Debug Agent(도구·대화 규약·루프), Agent 평가, 수정안 검증, 실사용 실행(`agent_run.py`) | ✅ |
| `llm/` | LLM 계층: 제공자 인터페이스, Gemini 제공자, 가짜 LLM, 디스크 캐시, 속도/일일 한도 제어, 재시도와 호출 상한, `.env` 설정 | ✅ |
| `sim/` | 시뮬레이터 실행 계층. `Simulator` 추상 클래스, `XsimSim` 어댑터, 도구 실행기(`run_tool`), 작업 폴더 생성, Tcl 템플릿 | ✅ |
| `scripts/` | CLI: 실사용(`run_agent`), 평가(`run_eval`, `run_debug_eval`, `verify_fixes`, `run_dbg.ps1`), TB 생성(`gen_tb`), 분석·리포트 도구 | ✅ |
| `dut/` | 평가 DUT: `sync_fifo`, `spi`, `uart`, `i2c` (각 `rtl/`, `tb/`, `spec.md`) | ✅ |
| `bugs/` | DUT별 변형 카탈로그와 정답 메타데이터 (sync FIFO 17+2, SPI·UART·I2C 각 30+2) | ✅ |
| `reports/` | `run_agent` 리포트. `reports/test/`에 평가 스크립트가 쓰는 평가 리포트(`debug_eval_*`, `fix_check_*`, TB 비교) | ✅ |
| `tests/` | 단위·통합 테스트 642개, 실제 xsim 로그·VCD 샘플(`tests/data/`) | ✅ |
| `docs/` | 트러블슈팅 보고서(전 버전 공통), `v1/`: Phase별 개발 기록(`NOTES_ps0.md` ~ `NOTES_ps8.md`)과 남은 계획, `v1.5/`: 적용 사례, 항목별 기록, 종합(`NOTES_v15.md`) | ✅ |
| `Manual_test/` | 자동화 전에 `xvlog → xelab → xsim` 흐름을 손으로 검증한 기록 (async FIFO) | ✅ |
| `runs/` | 실행마다 생성되는 작업 폴더, LLM 캐시와 한도 기록 (Git 추적 제외) | ✅ |

## 📂 Directory Structure

```text
Agent/
├── run_agent.bat               # 실사용 진입점 (더블클릭 또는 run_agent.bat <dut>)
├── core/
│   ├── models.py               # StepResult, RunResult, ErrorItem, SimResult
│   ├── log_parser.py           # xvlog / xelab / xsim 로그 파서
│   ├── analyzer.py             # analyze(RunResult) -> SimResult 판정, 종료 크래시 판별
│   ├── vcd_reader.py           # 시뮬레이터 무관 VCD 조회 (ID 기준 이력, 에지 샘플링)
│   ├── vcd_tools.py            # Agent(LLM)용 VCD 도구 (출력 상한, 오류를 dict로 반환)
│   ├── bugs.py                 # 변형 카탈로그 로드, 패치 적용 (줄 번호와 diff를 정답으로)
│   ├── evaluator.py            # 골든/변형 실행, 분류, CHECK_FAIL 파싱, 크래시 재실행
│   ├── eval_report.py          # results.json -> Markdown 리포트
│   ├── rtl_analyzer.py         # RTL Analyzer: 모듈/포트/파라미터/계층/top 추정
│   ├── rtl_clkrst.py           # always 블록 기반 클럭/리셋 판별
│   ├── rtl_summary.py          # TB Generator용 요약과 스키마 검증
│   ├── tb_prompt.py / tb_check.py / tb_generator.py / tb_repair.py   # TB 생성, 정적 검사, 수리 루프
│   ├── compile_gate.py         # xvlog -> xelab 게이트
│   ├── eval_compare.py         # 두 TB의 평가 결과 비교
│   ├── debug_tools.py          # Debug Agent 도구 (논리 이름만 노출해 정답 단서 차단)
│   ├── debug_protocol.py       # JSON action 규약, 형식 복구, 보고서 검증, 프롬프트
│   ├── debug_loop.py           # Agent 루프: 단계·공짜 턴 한도, 거부 되먹임, 미검증 수정안 제거
│   ├── debug_eval.py           # Agent 평가: 정답 대조, 지표 집계, 이어하기, 리포트
│   ├── fix_verify.py           # 수정안 재시뮬레이션(rerun_sim)과 분류
│   └── agent_run.py            # 실사용: 입력 검사, 실행, 등급, 가설 재실행, 리포트
├── llm/                        # base, gemini, fake, cache, limiter, client, config
├── sim/                        # base, runner(run_tool), xsim(XsimSim), workdir, templates/run.tcl.tmpl
├── scripts/
│   ├── run_agent.py            # 실사용 CLI
│   ├── make_mutant_dut.py      # 데모용 변형 DUT 폴더 생성
│   ├── run_eval.py             # 사람 TB 기준선 (골든 + 변형 전체)
│   ├── run_debug_eval.py       # Debug Agent 평가 (--dut / --only / --resume / --no-cache)
│   ├── verify_fixes.py         # 수정안 사후 검증 (LLM 호출 없음)
│   ├── run_dbg.ps1             # 측정 스크립트 (503이면 대기 후 이어서, 한도 소진이면 정지)
│   ├── gen_tb.py, compare_eval.py, make_baseline_report.py, show_rtl.py,
│   ├── make_rtl_summary.py, show_proposals.py, run_once.py, llm_ping.py
├── dut/{sync_fifo,spi,uart,i2c}/   # rtl/, tb/, spec.md
├── bugs/{sync_fifo,spi,uart,i2c}/bugs.json
├── reports/                    # run_agent 리포트, test/ = 평가 리포트
├── docs/                       # trouble_shooting_report, v1/ (NOTES_ps0 ~ NOTES_ps8, plan_v1_remaining), v1.5/ (NOTES_v15 종합, case_async_fifo, NOTES_838, NOTES_json_mode, NOTES_variance, NOTES_gate_reread, plan_improvement)
├── tb_guide.md                 # run_agent용 TB 작성 규약
├── tests/                      # pytest 642개, data/ (실제 xsim 로그·VCD)
├── Manual_test/                # Phase 0 수동 실행 (async FIFO)
├── pytest.ini
└── requirements.txt
```

## ⚙️ How the Agent Works

### 전체 흐름

```text
[RTL + spec + 사람 TB]
   ↓
[1. RTL Analyzer]      포트/파라미터/계층/클럭·리셋/timescale 추출 (결정적)        ✅
   ↓ (선택, 별도 실행: TB가 없을 때 gen_tb)
[2. TB Generator]      LLM이 self-checking TB 생성 + 정적 검사 + Compile Gate     ✅ (신뢰도 낮음 표시)
   ↓
[3. Simulator Tool]    xvlog → xelab → xsim → 로그, dump.vcd (결정적)             ✅
   ↓
[4. Log Analyzer]      PASS / FAIL / 컴파일·elab 오류 / TIMEOUT 판정 (결정적)       ✅
   ↓ FAIL일 때만
[5. Debug Agent Loop]  LLM + 도구, 한 턴에 JSON 액션 하나, 최대 10단계             ✅
     ├ read_rtl / search_rtl / read_tb / get_log_snippet
     ├ list_signals / read_vcd_signal / sample_signals
     ├ propose_fix        수정안을 diff로 저장만
     └ rerun_sim          복사본에 적용해 원본 TB로 재시뮬레이션 (검증)
   ↓
[6. Report]            검증됨 / 가설 / 미확인 등급 + 측정 신뢰도 + 검증된 diff      ✅
```

### 설계 원칙

| 원칙 | 내용 |
|---|---|
| 결정적 구간과 LLM 구간의 분리 | 컴파일, 시뮬레이션, 로그 파싱, 판정, VCD 조회, 수정안 검증은 LLM 없이 동작합니다. LLM은 TB 생성, 원인 추론, 수정 제안에만 씁니다. 실패했을 때 TB 문제인지 도구 문제인지 Agent 문제인지 구분할 수 있습니다. |
| LLM의 주장은 코드로 검증 | 수정안은 재시뮬레이션 PASS여야 "검증됨"이 됩니다. 프롬프트 규칙만으로는 LLM이 어기는 것을 실측했기 때문입니다 (F5). |
| 사실과 해석의 분리 | 실행부는 종료 코드·출력·시간 같은 **원본 사실**(`RunResult`)만 만들고, 판정은 별도 계층이 `SimResult`로 해석합니다. |
| 시뮬레이터 격리 | Agent는 `Simulator` 인터페이스만 호출합니다. xsim의 명령, Tcl, 로그 위치는 `XsimSim` 안에 가둡니다. |
| 격리 실행 | 실행마다 고유한 작업 폴더를 만들고 원본 RTL/TB는 읽기 전용입니다. 이전 컴파일 결과 재사용으로 에러가 가려지는 문제를 막습니다. |
| 로그로 판정 | `xsim`의 종료 코드는 `$error`/`$fatal`이 있어도 0입니다(실측). FAIL은 로그로 판정합니다. |
| TB와 RTL 권한 분리 | Agent는 RTL만 수정 제안할 수 있습니다. TB가 틀렸다고 보면 `tb_issue`로 보고합니다. "테스트를 고쳐서 통과시키는" 행동을 막습니다. |
| 정답 단서 차단 | 평가 중 로그의 절대 경로를 논리 이름(`rtl/Master_FSM.v`)으로 바꿔 변형 ID 같은 단서가 Agent에 새지 않게 합니다. |
| 평가 가능성 | 정답을 아는 변형으로 원인 위치 정확도, 수정안 품질을 수치로 측정하고, 판정 기준을 결과를 보기 전에 정합니다. |

### Simulator Tool (✅)

`XsimSim.run(files, top, workdir)`가 한 번의 실행을 수행합니다.

```text
1. 소스 파일 검증 → 고유 workdir 생성
2. files.f(절대경로, 따옴표로 감싸 공백·한글 경로 허용), run.tcl(템플릿) 생성
3. xvlog -sv -f files.f
   xelab -debug typical <top> -s snap
   xsim snap -tclbatch run.tcl -log sim.log
4. 각 단계의 종료 코드·출력·시간을 StepResult로 기록
   - xvlog / xelab이 실패하거나 타임아웃이면 다음 단계를 실행하지 않고 중단
5. dump.vcd가 생성되었으면 경로를 RunResult에 기록
```

| 항목 | 내용 |
|---|---|
| 타임아웃 | 단계별로 설정(기본 `xvlog` 60초 / `xelab` 120초 / `xsim` 60초). 초과하면 `taskkill /T /F`로 **프로세스 트리 전체**를 종료해 시뮬레이터가 남지 않게 함 |
| VCD 생성 | TB에 `$dumpfile`을 넣지 않고 Tcl(`open_vcd`, `log_vcd`)로 생성. 기존 TB를 수정할 필요가 없음 |
| 출력 수집 | stdout과 stderr를 합쳐 터미널에서 본 순서 그대로 보존 |

### Log Analyzer (✅)

`analyze(RunResult)`가 파서 3개(`xvlog`, `xelab`, `xsim`)의 결과를 모아 아래 상태 중 하나로 판정합니다. 위에서 아래로 처음 해당하는 것이 적용됩니다.

| 순서 | 상태 | 조건 |
|---|---|---|
| 1 | `TIMEOUT` | 어느 단계든 타임아웃 |
| 2 | `COMPILE_ERROR` | `xvlog` 종료 코드 ≠ 0 또는 `ERROR` 있음 |
| 3 | `ELAB_ERROR` | `xelab` 종료 코드 ≠ 0, `ERROR` 있음, 또는 스냅샷 미생성 |
| 4 | `FAIL` | `xsim`에 `Error:`/`Fatal:`이 있거나 `[TB] FAIL`이 있음 (종료 코드가 0이어도) |
| 5 | `PASS` | `[TB] PASS`가 있고 위에 해당 없음 |
| 6 | `NO_VERDICT` | 끝까지 실행됐지만 PASS/FAIL 마커가 없음 |

- **PASS는 명시적인 `[TB] PASS` 마커가 있을 때만** 인정합니다. TB가 PASS를 출력해도 시뮬레이터 에러가 있으면 FAIL이며, 이때 `tb_verdict`(TB가 한 말)와 `status`(종합 판정)가 달라집니다.
- 에러는 `ERROR: [<도구> <코드>] <메시지> [<파일>:<줄>]`과 시뮬레이터의 `Error:`/`Fatal:` 두 줄 형식을 모두 `ErrorItem`으로 추출하고, **첫 에러만 주 원인**으로 표시합니다 (나머지는 연쇄 에러).
- 요청한 파일과 `xvlog`가 분석을 시작한 파일을 비교해, 에러 뒤에서 분석되지 못한 파일을 `unanalyzed_files`로 알려 줍니다.
- 시뮬레이션 종료 시각은 VCD가 아니라 로그의 `$finish called at time` 줄에서 가져옵니다.

실행 예시 (`run_once`):

```text
status    : COMPILE_ERROR (stage: xvlog)
unanalyzed:
  - .../dut/synchronizer.v
  - .../tb/tb_async_fifo.v
errors    :  (* = 주 원인)
  * [xvlog] ERROR VRFC 10-4982: syntax error near 'end' (.../fifo_mem_err1.v:21)
    [xvlog] ERROR VRFC 10-8549: SystemVerilog keyword 'end' used in incorrect context (...:21)
    [xvlog] ERROR VRFC 10-8530: module 'fifo_mem' is ignored due to previous errors (...:3)
```

### VCD Reader / VCD Tools (✅)

`VcdReader`는 시뮬레이터와 무관하게 VCD를 읽고, `VcdTools`는 그 위에 LLM용 도구 3개를 얹습니다.

| 구분 | 내용 |
|---|---|
| ID 기준 저장 | 같은 VCD ID를 여러 계층 이름이 공유(alias)하므로 이력을 이름이 아니라 ID로 저장합니다. |
| 값 의미 | VCD는 값이 바뀔 때만 기록하므로 `value_at(t)`는 t 이하의 마지막 변화값입니다. `end_time_ps`는 마지막 타임스탬프이고 시뮬 종료 시각이 아닙니다. |
| 에지 샘플링 | `sample_on_edge`는 기본적으로 에지 **직전** 값(플립플롭이 읽는 값)을 반환합니다. |
| net 후보 | `net_group`은 확실한 alias와 "이력이 같은 후보"를 구분해서 반환합니다. 후보는 같은 net의 증명이 아닙니다. |
| 조회 상태 | `status`가 `not_in_vcd`(예: `mem` 배열), `not_loaded`, `no_changes`, `always_x`, `ok`를 알려 줍니다. |
| 큰 파일 | 줄 단위 스트리밍 파싱, 신호/시간 구간 적재 필터. 143MB는 약 8.5초에 메모리 1.1GB (합성 데이터 기준) |
| LLM 도구 | `list_signals` / `read_vcd_signal` / `sample_signals`. 출력 상한, `truncated`와 `next_t0_ps`, 오류는 dict로 반환 |

### Debug Agent Loop (✅)

FAIL일 때만 동작합니다. LLM이 도구를 골라 쓰며 **가설 → 증거 수집 → 수정안 → 재시뮬레이션 검증**을 반복하고 구조화된 보고서(`verdict`, `location`, `root_cause`, `evidence`, `fix_proposal_ids`)로 끝냅니다.

| 항목 | 내용 |
|---|---|
| 대화 규약 | 제공자의 function calling이 아니라 **텍스트 JSON 액션** (제공자 교체와 디스크 캐시 재사용에 유리). 형식 오류는 이유를 되먹이고, 의도가 분명한 형식(Python dict, 이중 JSON, 여러 액션)은 복구 |
| 단계 | 도구 호출만 단계로 셈, 최대 10. 형식 오류·거부된 보고서는 케이스당 3턴까지 무료 |
| 첫 메시지 | 실패 체크(괄호 문맥 포함), 첫 실패 신호의 실패 시각까지 파형, 시뮬레이션 요약 |
| 보고서 검증 | 없는 단계·줄·수정안 인용 거부, 근거 없는 타이밍 주장 1회 거부, **재시뮬레이션 PASS가 아닌 수정안은 코드로 제거** |
| 결과 분류 (평가) | 위치: `exact / near / wrong_line / wrong_file / not_rtl_bug / no_report`. 수정안: `fixed_golden / fixed_pass / still_fail / unverified / no_fix` |

Phase 7(sync FIFO)과 Phase 8(SPI 개발 세트)에서 찾은 문제와 수정(F1~F5)의 근거·측정은 `docs/v1/NOTES_ps7.md`, `docs/v1/NOTES_ps8.md`에 있습니다.

### 평가 하네스 (✅)

변형 RTL은 파일로 저장하지 않고 카탈로그의 패치(`find`/`replace`)를 골든에 적용해 만듭니다. 패치 대상이 바뀌면 즉시 에러가 나므로 정답지가 골든과 어긋나지 않습니다.

| 대상 | 결과 | 분류 |
|---|---|---|
| 골든 | PASS가 아님 | 평가 중단 (기준선이 깨짐) |
| 일반 변형 | FAIL | `detected` |
| 일반 변형 | PASS, NO_VERDICT | `survived` (TB가 못 잡음) |
| 일반 변형 | COMPILE/ELAB_ERROR, TIMEOUT | `invalid` (점수 제외) |
| 동등 변형 | 생존 | `equivalent_ok` |

사람 TB 기준선 (실제 xsim): sync FIFO 17/17, SPI 30/30, UART 30/30, I2C 30/30, invalid 0. LLM이 생성한 TB(sync FIFO)는 3회 중 2회 골든 PASS 후 100%였고, 점수가 포화되어 TB 품질을 구분하지 못했습니다 (`docs/v1/NOTES_ps6.md`).

## 🧪 Verification of the Tooling

| 구분 | 내용 |
|---|---|
| 자동 테스트 | 642개 (`pytest -q`). Vivado·Icarus·샘플 VCD가 없으면 일부는 건너뜀 |
| 실제 Vivado 실행 | 정상 / PASS / FAIL / `$error` / `$fatal` / PASS+에러 / 타임아웃 / 컴파일 에러 8종의 판정이 모두 기대와 일치 |
| Agent 루프 | 가짜 LLM으로 형식 오류, 보고서 거부, 단계 한도, 빈 응답 재시도, 미검증 수정안 제거를 테스트. 핵심 검증을 일부러 망가뜨리면 테스트가 실패하는 것을 확인 |
| `run_agent` | 가짜 LLM·시뮬레이터 테스트 14개, 실제 xsim으로 골든 PASS 경로, 실제 Gemini로 SPI 변형 2개 |
| 샘플 데이터 | 손으로 쓴 로그가 아니라 실제 xsim 출력 (`tests/data/README.md`) |
| xsim 전용 문제 | Icarus 통과가 xsim 통과를 보장하지 않음을 실제로 겪음 (변수 선언 순서, TB watchdog, `fork` 실행 순서, `timescale` 혼용, 종료 크래시). 최종 판정은 xsim 기준 |

## 🛠️ 개발용 명령

```powershell
# 환경 (Windows / PowerShell, Python 3.10 이상, Vivado 2024.2가 PATH에 등록)
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
pytest -q

# LLM 설정: Agent\.env에 GEMINI_API_KEY=... 와 RVA_LLM_MODEL=... (.env는 Git 제외)
python -m scripts.llm_ping                              # 연결 확인, 남은 일일 호출 수

# 사람 TB 기준선 (골든 + 변형 전체)
python -m scripts.run_eval --dut spi

# Debug Agent 평가 → 수정안 사후 검증
python -m scripts.run_debug_eval --dut spi --dry-run
python -m scripts.run_debug_eval --dut spi --no-cache --label spi5
python -m scripts.verify_fixes --dut spi --label spi5
.\scripts\run_dbg.ps1 -Dut spi -Label spi5              # 위 두 단계를 한 번에 (503 대기·이어하기 포함)

# TB 생성 (프롬프트만 확인 → 생성 + 컴파일 게이트)
python -m scripts.gen_tb dut/sync_fifo/rtl --top sync_fifo --spec dut/sync_fifo/spec.md --dry-run
python -m scripts.gen_tb dut/sync_fifo/rtl --top sync_fifo --spec dut/sync_fifo/spec.md --gate --out runs/tb/sync_fifo_llm.v

# RTL 분석
python -m scripts.show_rtl dut/spi/rtl
```

## 🗺️ Development Status

| Phase | 내용 | 상태 |
|---|---|---|
| 0 | `xvlog → xelab → xsim` 수동 실행, Tcl로 VCD 생성 검증 (`docs/v1/NOTES_ps0.md`) | ✅ |
| 1 | `XsimSim` 어댑터: 격리 실행, 중단 정책, 타임아웃과 프로세스 트리 종료 (`docs/v1/NOTES_ps1.md`) | ✅ |
| 2 | 로그 파서와 `SimResult` 판정 (`docs/v1/NOTES_ps2.md`) | ✅ |
| 3 | VCD Reader와 Agent용 도구 (`docs/v1/NOTES_ps3.md`) | ✅ |
| 4 | 골든 DUT(sync FIFO), self-checking TB, 버그 주입 세트, 평가 하네스 (`docs/v1/NOTES_ps4.md`) | ✅ |
| 5 | RTL Analyzer (`docs/v1/NOTES_ps5.md`) | ✅ |
| 6 | TB Generator + Compile Gate, LLM 계층(Gemini 무료 등급) (`docs/v1/NOTES_ps6.md`) | ✅ |
| 7 | Debug Agent Loop: 도구, 대화 규약, 루프, 평가 하니스, 수정안 검증 (`docs/v1/NOTES_ps7.md`) | ✅ |
| 8 | SPI·UART·I2C로 일반화 확인, Agent 수정 F1~F5, held-out 측정, 실사용 진입점 `run_agent` (`docs/v1/NOTES_ps8.md`) | ✅ |

**v1 이후 (v1.5, 2026-12-02 ~ 12-07):** async FIFO 적용 사례(`docs/v1.5/case_async_fifo.md`), `rerun_sim` 다중 수정안 적용(8-38), 근거 자동 대조(8-37), JSON 모드, SPI 3회 반복으로 변동 폭 측정, 고정 실패 케이스 수정(① 채택, ② 미채택), UART held-out 재측정(23/30, 미리 정한 기준 통과). 종합 기록 `docs/v1.5/NOTES_v15.md`. 이 상태로 v1을 동결했습니다 (태그 `rva-v1.5`). 동결 뒤 I2C held-out을 측정만 했습니다(10/30, 기준 통과).

### 최종 목표

**직접 설계한 RISC-V CPU와 직접 만든 UVM 환경에 RVA v2를 적용하고, 실제 개발 중에 생긴 버그를 RVA가 맞힌 것과 놓친 것을 반복 측정으로 비교한다(v2, 2026년 겨울방학 ~ 2027년 1학기). 이어서 v3에서 합성·구현 리포트를 읽어 PPA 분석 리포트를 작성하는 기능을 더한다(2027년 2학기).**

RVA는 범용 검증 도구를 만드는 프로젝트가 아닙니다. 검증 실력과, LLM이 낸 결과를 도구로 검증하는 방법을 실제 설계 위에서 보여 주는 것이 목적입니다. 그래서 Agent 정확도의 목표치는 두지 않습니다.

### 버전 로드맵

| 버전 | 범위 | 완료 기준 | 시기 |
|---|---|---|---|
| RVA v1 ✅ | Verilog RTL 기능 검증 자동화 (Phase 0~8) | 평가 세트에서 mutation score, 원인 위치 정확도, 수정안 품질 측정 | 2026-12 |
| RVA v1.5 ✅ | 남은 오류 제거(여러 곳 수정 검증, 근거 대조, JSON 모드) + 반복 측정으로 실행 간 변동 폭 측정 (8-29) + 고정 실패 케이스 수정 | SPI 3회로 변동 폭 확정(범위 3), UART·I2C held-out으로 손해 없음 확인, v1 동결 (태그 `rva-v1.5`) | 2026-12 |
| RVA v2 | SystemVerilog + UVM: xsim UVM 실행, UVM 로그·scoreboard 불일치·SVA 실패 해석, coverage 리포트 읽기. 첫 대상은 직접 만든 Sync FIFO UVM, 주 대상은 직접 만든 RV32I pipeline CPU | 아래 완료 기준 모두 충족 | 2026 겨울방학 ~ 2027 1학기 |
| RVA v2.5 | v2 개선. 범위는 v2 결과를 보고 판정 기준을 먼저 정한 뒤 확정 | 미리 정한 기준이 변동 폭을 넘어 개선됨 | 2027 여름방학 |
| RVA v3 | PPA 분석 리포트: Vivado 합성·구현 리포트(timing, utilization, power) 파싱, critical path 원인 해석, 개선안 제안. 수치는 파서가 뽑고 LLM은 해석과 요약만 한다 | 아래 v3 완료 기준 모두 충족 | 2027 2학기 |
| RVA v3.5 | v3 개선. 범위는 v3 결과를 보고 판정 기준을 먼저 정한 뒤 확정 | 미리 정한 기준이 변동 폭을 넘어 개선됨 | 2027 겨울방학 |

**RVA v2 완료 기준**

| # | 기준 |
|---|---|
| 1 | 대상 RTL과 UVM 환경은 사람이 직접 작성한다 (평가 기준을 만드는 쪽과 Agent를 만드는 쪽을 분리) |
| 2 | 원인 위치와 재시뮬레이션으로 검증된 수정안을 낸다 (v1의 "LLM 주장은 코드로 검증" 원칙 유지) |
| 3 | 주입한 변형이 아니라 실제 개발 중 기록한 버그와 비교한다 |
| 4 | 모든 수치는 3회 반복 측정하고, 변동 폭보다 큰 차이만 개선으로 주장한다 |
| 5 | 1페이지 결과 요약과 설계 결정 기록을 남긴다 |

**RVA v3 완료 기준**

| # | 기준 |
|---|---|
| 1 | 리포트에 실린 모든 수치(WNS, TNS, LUT, FF, BRAM, DSP, power)가 Vivado 원본 리포트와 일치한다 (파서 테스트로 보장) |
| 2 | 개선안은 재합성으로 검증한다. 재합성 결과가 좋아진 개선안만 "검증됨"으로 싣는다 (v1의 재시뮬레이션 원칙을 합성에 적용) |
| 3 | 직접 설계한 RTL(RV32I CPU 등)에 적용하고, 개선안 적용 전후의 PPA를 표로 남긴다 |
| 4 | 전력 수치는 Vivado 추정치임을 리포트에 명시한다 |

**하지 않는 것:** v1.5의 나머지 항목(여러 곳 수정 평가 세트), Verilog DUT 추가, LLM 모델 비교. I2C 정확도는 처음에 뺐다가 동결 뒤 측정만 했습니다(Agent 코드 변경 없음). 원래 계획은 `docs/v1.5/plan_improvement.md`에 남아 있습니다. 결과물의 목적(실제 설계 위에서의 검증)과 직접 관련이 적어 뺐습니다.

버전 사이의 개선은 "막연한 개선"이 아니라 판정 기준을 먼저 정하고 달성 여부로 마무리합니다.
