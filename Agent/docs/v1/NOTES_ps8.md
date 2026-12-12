# Phase 8: 새 DUT로 일반화 확인, Debug Agent 개선, 실사용 진입점 (`run_agent`)

> 기간 2026-11-25 ~ 12-02. Phase 8 완료 (v1의 마지막 Phase).
> 세부 기록: 측정과 수정 설계 원문은 `docs/fix_design_ps8.md`였고 지금은 삭제됨 (커밋 `bd83772`에 남아 있음, 요약은 이 문서 2~4절). 문제 전체 목록과 처리 상태는 `docs/trouble_shooting_report.md`, 남은 일은 `docs/v1/plan_v1_remaining.md`.

Phase 7의 Debug Agent는 sync_fifo 하나(17개 변형)에서만 측정했고, 그 세트를 보고 도구와 형식을 고쳤다. 그래서 일반 성능을 낙관할 수 있었다.
Phase 8의 목적은 세 가지였다.

| 단계 | 목적 | 결과 |
|---|---|---|
| 8-1 | **Agent를 고치지 않은 채** SPI(FSM, 시프트, 클럭 분주, 두 모듈 간 프로토콜)에서 같은 한계가 나오는지 확인 | 위치 정확도 16/30. 단계 부족, 유령 주장, 증거 미사용이 모두 재현됨 |
| 8-2 | UART, I2C로 같은 측정을 반복하고, SPI만 보고 고친 Agent를 이 두 세트(held-out)로 한 번만 검증 | 수정 후 UART 19→21, I2C 7→9. 검증된 수정안이 붙은 보고서는 95% 이상 맞음 |
| 8-3 | 실사용 진입점: RTL + spec + 사람 TB만 받아 리포트까지 | `run_agent.py` + `run_agent.bat`, 결과를 검증됨/가설/미확인 등급으로 표시 |

---

## 1. 평가 DUT 세트

| DUT | RTL 작성 | TB, 변형 작성 | 역할 | 변형 (비동등 + 동등) | 사람 TB 기준선 (xsim) |
|---|---|---|---|---|---|
| sync_fifo | 사용자 | Phase 4에서 작성 (self-checking TB, 변형 카탈로그) | 회귀 | 17 + 2 | 17/17 |
| SPI | 사용자 (start 위상 버그는 Claude가 찾고 수정안 제시, `Slave.v`는 Claude 작성) | Claude | **개발 세트** (Agent 수정 근거) | 30 + 2 | 30/30, invalid 0 |
| UART | 사용자 (`Verilog/Projects/05_UART/UART_mid-bit` 그대로) | Claude | held-out | 30 + 2 | 30/30 |
| I2C | **Claude가 사용자 스타일에 맞춰 작성** (사용자 I2C는 미완성) | Claude | held-out (가중치 낮음) | 30 + 2 | 30/30 |

- 모든 TB는 `CHECK_FAIL t=.. sig=.. exp=.. got=.. (문맥)` / `CHECKS total=.. mismatches=..` / `[TB] PASS|FAIL` 규약을 따르고 `timescale`을 쓰지 않는다.
- **mutation score 100%는 낙관적이다.** 변형과 TB를 같은 쪽(Claude)이 만들었고, 처음 놓친 변형(SPI B17·B28·B30)을 보고 TB에 체크를 추가했다. TB 강도의 증거가 아니라 Agent 측정용 정답 세트로만 쓴다.
- I2C는 RTL·TB·변형이 모두 Claude 작성이라 측정 편향이 가장 크다.

### 1-1. SPI 준비에서 발견한 것 (8-1)

| # | 문제 | 처리 |
|---|---|---|
| 1 | **사용자 SPI RTL의 start 위상 버그.** `CS`는 `start`로 즉시(조합) 내려가고 `Master_TX`는 `negedge spi_clk`로 비트를 센다. `start`가 `spi_clk` High에서 들어오면 첫 비트가 사라진다 (위상 8곳 중 4곳 실패, `B1`을 보냈는데 `63` 수신) | `Master_FSM`에서 `start_q <= start && (state == IDLE)`를 negedge에 래치 (아래 비교). 래치만 하는 안은 DONE 중 start와 start 유지에서 실패 |
| 2 | 원본 TB가 self-checking이 아니고, 데이터 `10100101`이 회문이라 비트 순서를 뒤집어도 통과 | `tb_spi_sc.v` 새로 작성 (위상 전체, done 중 start, 연속, 전송 중 리셋, 고정 seed 랜덤). 골든 체크 4094개 |
| 3 | 올려 준 `SPI_Slave.v`가 옛 구조라 TB의 `Slave`가 없음 | TB 포트에 맞춰 `Slave.v` 작성. **사용자의 실제 Slave와 다를 수 있음** |
| 4 | 파일 이름 충돌, top 두 개 | 고유 파일명, `spi_system` 래퍼 top (`meta.dut_top`) |
| 5 | xsim에서 B03 invalid (watchdog 60ms가 xsim 제한 초과) | watchdog 3ms (골든 종료 약 0.89ms) → 30/30 |
| 6 | TB `check` 이름 인자가 16자라 로그에서 이름이 잘림 (`usy_rise_timeout`, 9/30건) | `[8*24-1:0]`로 확장. Agent 입력 결함이라 spi0 전에 수정 |

| start 위상 수정안 | 위상 8곳 | done 중 start | start 유지 | 전송 중 리셋 |
|---|---|---|---|---|
| 원본 | 4곳 실패 | - | - | - |
| `start_q <= start;` | 정상 | **실패** | 두 번째부터 실패 | 정상 |
| `start_q <= start && (state == IDLE);` (채택) | 정상 | 정상 | 정상 | 정상 |

### 1-2. UART, I2C 준비에서 발견한 것 (8-2)

| # | 문제 | 처리 |
|---|---|---|
| 8-9 | UART TB의 기대 tick 에지가 1주기 어긋남 (`wait_cyc`가 NBA 반영 전 값을 읽음, TB 버그) | 에지 뒤 `#1` 후 읽기 |
| 8-10 | **UART TB가 Icarus는 PASS, xsim은 FAIL.** 같은 시각 `fork` 분기의 실행 순서가 시뮬레이터마다 달라 "전송 중 리셋"이 실제로는 전송 뒤 리셋이었음 | 비트 검사 생략 인자와 실제 전송 중 시점의 리셋으로 수정. Icarus 통과가 xsim 통과를 보장하지 않는 세 번째 사례 |
| 8-13 | I2C TB의 비트 수 기대값 오류 (STOP 직전 SCL 상승 누락, 18 vs 19) | 19/10으로 수정, STOP 직전 SDA=0도 검사 |

---

## 2. 기준선 측정: Agent를 고치지 않은 채 (spi0, uart0, i2c0)

규칙: 첫 SPI 측정 전에는 Agent를 고치지 않는다. 판정 기준은 결과를 보기 전에 정했다.

| 지표 | sync_fifo v0e | SPI spi0 | UART uart0 | I2C i2c0 |
|---|---|---|---|---|
| 위치 exact | 15/17 (88%) | **16/30 (53%)** | 19/30 | 7/30 |
| 8단계를 다 쓴 케이스 | 12/17 | 26/30 | — | — |
| 로그·TB·파형 도구를 쓴 케이스 | 0/17 | 9/30 | — | — |
| 클럭 로직 유령 주장 | 1 (`count <= count`) | **5** ("DONE이 1주기뿐") | — | — |
| 수정안 golden / pass / no_fix | 12 / 2 / 3 | 9 / 4 / 17 | 17 / 1 / 11 | 2 / 1 / 27 |

UART·I2C는 held-out이라 수치만 기록하고 케이스 내용은 수정 설계에 쓰지 않았다.

### 유령 주장의 공통 구조
골든 `Master_FSM`은 TRANSFER 마지막 에지에서 `done <= 1`을 넣고 DONE 상태에서 한 번 더 넣어 spec대로 2주기다. Agent는 DONE 블록만 읽고 "다음 에지에 IDLE로 가므로 1주기"라고 결론냈다.
다섯 케이스 모두 파형을 보지 않았고 수정안을 `rerun_sim`으로 확인하지도 않았다. **"레지스터 값은 이전 상태에서 넣은 값이 유지된다"를 놓친 추론**이고, sync_fifo의 `count <= count`와 같은 계열이다.

---

## 3. Debug Agent 수정 (SPI 개발 세트만 근거)

| ID | 대상 | 변경 | 효과 (측정) |
|---|---|---|---|
| F1 | 단계 부족 | 도구 호출만 단계로 센다 (형식 오류·거부된 보고서는 케이스당 3턴까지 무료), `max_steps` 8 → 10 | 단계 부족 6 → 0, 보고서 없음 2 → 0 |
| F2a | 실패 문맥 손실 | `CHECK_FAIL`의 괄호 문맥(`bit=3 CS=0 busy=1`)을 첫 메시지에 보존 | 정보 손실 제거 |
| F2b | 증거 미사용 | 첫 실패 신호의 실패 시각까지 파형을 첫 메시지에 넣음 (신호 매칭 SPI 29/30, sync_fifo 17/17) | 파형 근거는 받지만 **Agent가 파형 도구를 직접 부르지는 않음** |
| F3a/F3b | 유령 주장 | 규칙 8 + 근거 없는 타이밍 주장 1회 거부 | 실행 간 변동에 묻혀 효과가 측정되지 않음 |
| F4 | 형식 오류 | 의도가 분명한 형식 복구(Python dict, `\'`, 이중 JSON, 다중 액션), 빈 응답 재시도 2회 | 형식 오류 24 → 14, 복구 17건 |
| F5 | 틀린 수정안이 보고서에 실림 (규칙 7 위반) | `rerun_sim` PASS가 아닌 수정안 id를 코드로 제거 | still_fail 모든 세트에서 0 |
| F3c | F3b 구멍 (FAIL한 rerun도 확인으로 인정) | 재시뮬레이션이 모두 FAIL이면 1회 거부 | spi4 18/30으로 하락, **채택 안 함** (태그 `exp/f3c-rejected`에 보존. 2026-12-07 브랜치에서 태그로 옮김) |

| 측정 | 적용 | SPI exact | 비고 |
|---|---|---|---|
| spi0 | 기준선 | 16 | |
| spi1 | F1+F2a | 22 | still_fail 4 → F5 추가 |
| spi2 | +F5+F2b | 25 | 유령 주장 1 |
| spi3 | +F3+F4 | 22 | 유령 주장 3 (F3b 구멍) |
| spi4 | +F3c | 18 | 바뀐 13케이스 대부분이 게이트와 무관 → 변동 |

**최종 Agent = 커밋 `2ef455f`** (F1+F2a+F2b+F3a/F3b+F4+F5). sync_fifo 회귀(v0f·v0g 15/17)까지 확인된 유일한 버전이라 고정했다.

**측정 한계 (8-29):** 측정은 모두 1회 실행이다. 같은 코드에서도 spi3 → spi4 사이에 13케이스가 바뀌었다 (B08: E, W, E, W, E). 미리 정한 잡음 범위 ±3보다 변동이 커서, **1회 측정으로는 작은 개선을 판정할 수 없다.** spi1 → spi2의 큰 개선도 일부는 변동일 수 있다.

---

## 4. 최종 결과 (기준선 → 최종본 `2ef455f`)

| 세트 | 역할 | exact | 수정안 golden | still_fail | 중단 (max_steps·형식 오류) |
|---|---|---|---|---|---|
| sync_fifo | 회귀 | 15 → 15 /17 | 12 → 15 | 0 → 0 | 1 → 1 |
| SPI | 개발 | 16 → 22 /30 (spi3) | 9 → 13 | 0 → 0 | 2 → 0 |
| UART | held-out | 19 → 21 /30 | 17 → 20 | 1 → 0 | 3 → 0 |
| I2C | held-out | 7 → 9 /30 | 2 → 5 | 0 → 0 | 0 → 0 |

**보고서 종류별 신뢰도**

| 보고서 | dev (spi2~4, v0f, v0g) | UART (uart1) | I2C (i2c1) |
|---|---|---|---|
| 검증된 수정안 있음 (사람 TB로 rerun PASS) | 80건, 위치 98% (골든과 동일 86%) | 21건, 95% | 7건, 100% |
| `rtl_bug`인데 검증 안 됨 | 29건, 59% | 8건, 13% | 14건, 14% |
| unknown / 보고서 없음 | 15건 | 1건 | 9건 |

### 해석
- **해결된 것:** 단계 부족, 보고서 없음, 형식 오류 연속 중단, 틀린 수정안 보고(still_fail). 수정안 품질(golden)은 모든 세트에서 올랐다.
- **크게 개선되지 않은 것:** held-out의 위치 정확도는 +2씩이라 1회 측정의 변동 범위 안이다. "위치 정확도가 크게 올랐다"고 주장할 근거는 없다.
- **가장 중요한 결과:** 검증된 수정안이 붙은 보고서는 모든 세트에서 95% 이상 맞았고, 검증 안 된 보고서는 held-out에서 13~14%만 맞았다. 그래서 실사용 리포트는 결과를 등급으로 나눠 보여 준다 (6절).
- **I2C가 낮은 이유 (8-26 감사):** `not_rtl_bug`는 모두 "단계 부족/추가 조사 필요" unknown이고, `wrong_file` 7건 중 6건이 중심 파일 `Master_FSM.v`를 지목했다 (두 모듈 상호작용 추적 실패). TB의 첫 실패 체크가 `bit_count`·`addr_bits` 같은 트랜잭션 집계값이라 RTL 위치로 좁히기 어렵다. TB 정확성 결함은 아니다 (골든 PASS, 30/30). 대응으로 `tb_guide.md`(체크 이름은 RTL 신호 이름으로, 집계 체크에는 괄호 문맥)를 썼다.

---

## 5. 8-3 실사용 진입점: `run_agent`

평가 도구(`run_eval`, `run_debug_eval`, `verify_fixes`)는 골든이 필요하다. 실사용은 **RTL + spec + 사람이 쓴 TB**만 받고, 판정 기준(오라클)은 TB다.

```text
dut/<이름>/rtl/*.v, tb/<TB 1개>, spec.md
  → 입력 검사 (RTL·TB 존재, TB 1개, [TB] 마커, top 추정, timescale, spec)
  → xsim 실행 (종료 크래시면 1회 재실행)
  → PASS면 끝 / FAIL이면 Debug Agent
  → 등급: ✅ 검증됨 (rerun PASS 수정 있음) / ⚠️ 가설 (rtl_bug·tb_issue, 검증 없음 → 한 번 더 실행해 위치 일치 여부 표시) / ❔ 미확인
  → reports/agent_<dut>_<시각>.md + runs/agent_<dut>_<시각>/result.json
```

| 구성 | 파일 |
|---|---|
| 로직 | `core/agent_run.py` (`collect_input`, `run_agent`, `render_report`) |
| CLI | `scripts/run_agent.py` (`--dut`, `--tb`, `--generated-tb`, `--max-steps`, `--no-rerun`, `--check-only`, `--out`) |
| 더블클릭 | `run_agent.bat` (인자 없으면 `dut/` 목록 표시) |
| 데모용 | `scripts/make_mutant_dut.py`: 변형을 적용한 DUT 폴더 생성. 정답은 폴더에 넣지 않고, 폴더 이름도 번호만 (`spi_B09`) |

- 리포트에는 등급별 **측정된 신뢰도**를 함께 적는다. "검증됨"은 제출한 TB를 통과한다는 뜻이라 TB가 검사하지 않는 동작은 보장하지 않는다.
- 생성 TB 모드(`--generated-tb`)는 "신뢰도 낮음"으로 표시한다 (버그 있는 RTL에서 기대값을 만들면 버그를 정상으로 기대한다).
- TIMEOUT이면 파형이 끊겼다고 경고하고, LLM 설정이 없으면 Agent 없이 시뮬레이션 결과만 낸다. 전송 실패(빈 응답 연속)로 끝나면 1회 다시 실행한다.

### 실제 LLM 확인 (2026-12-02, xsim + Gemini, 케이스당 1회)

| 케이스 | 정답 | 결과 | LLM 호출 |
|---|---|---|---|
| SPI B15 | `Master_TX.v:13` LSB first | ✅ 검증됨, 같은 위치, 수정 diff가 골든과 같음 | 4 |
| SPI B09 | `Master_FSM.v:66` | ⚠️ 가설, 재실행에서 "다른 위치" 경고 (80행 → 74행, 둘 다 오답) | 28 |

B09에서 리포트 결함 하나를 찾아 고쳤다 (8-37). Agent 근거를 "도구로 확인한 것"이라는 제목으로 출력하고 있었는데, 실제 근거에는 "step 8 재시뮬레이션 PASS"가 있었고 실제 결과는 FAIL(불일치 81)이었다. 제목을 "Agent가 쓴 설명, 도구 결과와 대조하지 않음"으로 바꿨다. 근거 문장을 도구 결과와 자동으로 대조하는 기능은 v1.5 후보다.

---

## 6. 하네스·환경 결함 (Phase 8 중 발견)

| # | 문제 | 처리 |
|---|---|---|
| 8-35 | xsim이 `[TB] PASS`·`$finish` 뒤 종료 중 크래시(`EXCEPTION_ACCESS_VIOLATION`)하면 FAIL로 판정 (`runs/`에서 3회) | `crashed_after_pass` 판별 → 1회 재실행, 다시 크래시면 PASS + 경고 |
| 8-16 | `--resume`이 엉뚱한 빈 폴더를 이어받음 | 모호하면 거부하고 고른 폴더를 출력, 측정 스크립트 `scripts/run_dbg.ps1` (503이면 대기 후 이어서, 할당량 소진이면 정지) |
| 1-5 | 경로 공백·한글 경로에서 `files.f`가 깨짐 | 따옴표 + Windows 시스템 코드 페이지(`mbcs`)로 기록 |
| 8-18 | 측정 중 Agent 코드를 고치면 `--resume` 때 두 버전이 섞임 | 수정은 별도 worktree·브랜치에서, 측정 완료 후 반영 |

---

## 7. 테스트

`pytest -q` 642개 (Phase 7 종료 586개 → Phase 8에서 SPI·UART·I2C DUT, F1~F5, 8-35/8-16/1-5, `run_agent` 14개 추가). Icarus가 없으면 DUT 테스트 일부는 건너뛴다.

## 8. 한계 (리포트·README에 함께 쓸 것)

- 모든 측정이 1회 실행이고 실행 간 변동이 ±3케이스보다 크다. 작은 개선은 판정하지 못했다.
- 위치 정확도 개선의 대부분은 개발 세트(SPI)에서 나왔고, held-out 개선(+2)은 변동 범위 안이다.
- 클럭 로직 유령 주장은 해결하지 못했다. 검증 안 된 보고서에만 나타나므로 등급 표시로 드러낸다.
- Agent는 파형 도구를 스스로 거의 쓰지 않는다 (F2b가 첫 메시지 파형으로 대체).
- SPI·UART·I2C의 TB와 변형은 Claude가 작성했고, I2C는 RTL까지 Claude 작성이다. mutation score 100%는 낙관적이다.
- `Slave.v`(SPI)는 Claude가 TB 포트에 맞춰 썼다. 사용자의 실제 Slave와 다를 수 있다.
- `run_agent`는 SPI 변형 2개로만 실제 LLM 확인을 했다. `run_agent.bat` 더블클릭 경로와 SPI 외 DUT는 실제 LLM으로 확인하지 않았다.
- 무료 Gemini 일일 한도(약 500회) 때문에 30케이스 세트 1회가 하루 할당량의 대부분을 쓴다.

## 9. 다음

| 순서 | 작업 |
|---|---|
| 1 | async FIFO 적용 사례 (0-5): self-checking TB → `run_agent`로 재현·원인·수정 → 문서화 (수정은 사용자) |
| 2 | v1.5: 반복 측정으로 변동 크기 측정(8-29), 근거-도구 결과 대조(8-37), LLM TB 분포(6-6), 큰 VCD(3-2) |
| 3 | v2: SystemVerilog + UVM, SVA로 실패 시각·신호를 직접 제공 (파형 도구 미사용 문제의 구조적 해결 후보) |
