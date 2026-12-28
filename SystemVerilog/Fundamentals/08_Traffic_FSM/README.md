# Traffic Light FSM

교차로 신호등(가로/세로)을 `typedef enum` 상태와 3블록 구조로 작성한 Moore FSM입니다. 기존 Verilog 버전(`Verilog/Projects/04_Traffic_Light`)의 분주 클럭(`clk_1hz`) 구동을 **단일 클럭 + `tick` enable**로 바꾸고, 시간은 파라미터로 뺐습니다. TB가 상태·카운터·출력 기대값을 따로 계산하는 self-checking testbench로 검증했습니다.

## Overview
- 목적: `typedef enum` 상태, 3블록 FSM(상태 레지스터 / 다음 상태 / 출력), `unique case`, generated clock 대신 tick enable, 시간 파라미터, enum 메서드(`.next()`)를 쓰는 TB 기대 모델 실습
- 시뮬레이터: Vivado 2024.2 xsim
- 결과: `[TB] PASS`

## Spec
**Traffic FSM** (`traffic_fsm #(G_TIME = 10, Y_TIME = 2)`, Moore, 비동기 리셋)

| 포트 | 방향 | 폭 | 설명 |
|---|---|---|---|
| `clk` | input | 1 | 시스템 클럭 (posedge) |
| `rst_n` | input | 1 | active-low 비동기 리셋 → `HG_VR`, `cnt = 0` |
| `tick` | input | 1 | 1클럭 폭 펄스 (예: 1초마다). `tick = 1`인 클럭에서만 시간이 흐른다 |
| `HG`, `HY`, `HR` | output | 1 | 가로 초록 / 노랑 / 빨강 |
| `VG`, `VY`, `VR` | output | 1 | 세로 초록 / 노랑 / 빨강 |

| 파라미터 | 기본값 | 설명 |
|---|---|---|
| `G_TIME` | 10 | 초록 구간 길이 (tick 수) |
| `Y_TIME` | 2 | 노랑 구간 길이 (tick 수) |

| 상태 | `{HG, HY, HR, VG, VY, VR}` | 머무는 시간 | 다음 상태 |
|---|---|---|---|
| `HG_VR` | `100_001` | `G_TIME` | `HY_VR` |
| `HY_VR` | `010_001` | `Y_TIME` | `HR_VG` |
| `HR_VG` | `001_100` | `G_TIME` | `HR_VY` |
| `HR_VY` | `001_010` | `Y_TIME` | `HG_VR` |

- 전이 조건: `tick && done`. `done`은 현재 상태의 시간을 다 셌을 때(`cnt == 시간 - 1`) 1
- `G_TIME`, `Y_TIME`은 2 이상이어야 한다 (1이면 `cnt` 폭이 0비트)
- tick 생성기(분주 카운터)는 이 모듈에 포함하지 않았다

## Schematic
![schematic](docs/schematic.png)

- RTL 기본값(`G_TIME = 10`, `Y_TIME = 2`)으로 elaborate한 그림이라 `cnt`는 4비트, 비교값은 `0001`(1)과 `1001`(9)
- 카운터: `cnt_reg[3:0]`(`RTL_REG_ASYNC`), `CE = tick`, D는 `done ? 0 : cnt + 1` MUX
- `done`: `state == 01`, `state == 11`을 `RTL_OR`로 묶어 노란불인지 판단 → `cnt == 1` / `cnt == 9` 중 하나를 MUX로 선택
- 상태: `state_reg[1:0]`, `next_i__0` 4:1 MUX가 상태별 다음 값(01, 10, 11, 00)을 고르고 앞의 MUX가 `tick`·`done` 조건을 건다
- 출력: 상수를 입력으로 하는 4:1 `RTL_MUX` 6개(`S = state`). 래치 없음
- RTL 회로도는 enum 값을 그대로 2비트 이진으로 보여 준다. 합성 단계의 FSM 인코딩(one-hot 등)은 확인하지 않았다

## File Structure
```text
08_Traffic_FSM/
├── rtl/
│   └── Traffic_FSM.sv             # module traffic_fsm
├── tb/
│   └── tb_Traffic_FSM.sv          # module tb_traffic_fsm (self-checking)
├── docs/
│   ├── schematic.png
│   └── waveform.png
└── README.md
```

## Testbench
클럭 주기 10 ns(`always #5 clk = ~clk`). TB 파라미터는 `G_TIME = 5`, `Y_TIME = 2`로 줄여 한 바퀴를 14 tick으로 만들었다. `step(rst_n, tick)`에서 negedge에 입력을 넣고, posedge 뒤 `#1`에 기대값을 갱신하고 `check()`

| 구성 | 역할 |
|---|---|
| `exp_state` (TB 자체 enum), `exp_cnt` | 기대 상태와 카운터. `tick`일 때 `case`로 상태별 `limit`(`G_TIME`/`Y_TIME`)을 고르고, `exp_cnt == limit - 1`이면 `exp_state.next()` + `exp_cnt = 0` (RTL의 `done` 식, `case` 전이와 다른 방식) |
| `exp_light` | `exp_state`에서 매 step 계산하는 6비트 기대 출력 |
| `check()` | `dut.state`, `dut.cnt`(계층 이름), 출력 6비트를 각각 `!==`로 비교, 실패 시 `CHECK_FAIL t=.. sig=state/cnt/light rst_n=.. exp=.. got=..` |

| 시나리오 | step | 확인하는 것 |
|---|---|---|
| 리셋 | 1 | `HG_VR`, `cnt = 0` |
| tick 연속 | 28 | 4상태를 두 바퀴. 상태별 5 / 2 / 5 / 2 tick, 마지막 상태 다음 `HG_VR` |
| tick 1, 0 번갈아 | 28 | `tick = 0`인 클럭은 상태와 `cnt` 유지 (`done = 1`이어도 넘어가지 않음) |
| 도중 리셋 | 8 + 1 + 3 | `HR_VG`(`cnt = 1`)에서 `tick = 1`과 함께 리셋 → 리셋 우선, 처음부터 다시 |
| random tick | 50 | 불규칙한 tick 간격 |

## Waveform
![waveform](docs/waveform.png)

- ~20–295 ns (tick 연속): HG 50 ns → HY 20 ns → VG 50 ns → VY 20 ns, 140 ns(14 tick) 한 바퀴가 두 번
- ~295–575 ns (tick 번갈아): 같은 순서, 상태마다 머무는 시간이 2배
- ~660 ns: VG가 켜진 직후 `rst_n`이 내려가고 바로 HG/VR
- 전 구간 HG와 VG가 동시에 1인 순간이 없다
- 시간은 캡처에서 읽은 대략값

## Verification Result
| 모듈 | 검사 | 결과 (xsim) |
|---|---|---|
| traffic_fsm | `check` 119회 × (state, cnt, 출력 6비트) | `[TB] PASS`, errors=0 |

- 검증은 `G_TIME = 5`, `Y_TIME = 2`에서만 했다. 기본값(10, 2)은 시뮬레이션하지 않았다
- random tick은 50 step이다

## Key Learning
```systemverilog
typedef enum logic [1:0] {HG_VR, HY_VR, HR_VG, HR_VY} state_t;   // 상태에 이름, 파형에도 이름으로

assign done = (state == HY_VR || state == HR_VY) ? cnt == Y_TIME-1 : cnt == G_TIME-1;

exp_state = exp_state.next();   // TB: 선언 순서로 다음 상태, 마지막 다음은 처음
```
- 분주한 클럭(`clk_1hz`)으로 FSM을 돌리지 않고, 단일 클럭에 1클럭짜리 `tick`을 enable로 쓴다. 클럭 도메인이 하나라 타이밍 분석과 CDC 문제가 생기지 않는다
- 카운터를 0으로 돌리는 조건과 상태 전이 조건은 반드시 같아야 한다(`tick && done`). 상태 쪽에서 `tick`을 빼면 `done`인 다음 클럭에 tick 없이 넘어가고 `cnt`는 돌아가지 않아 노란불이 길어진다 — tick 번갈아 시나리오가 이 경우를 검사한다
- `{HG, HY, HR, VG, VY, VR} = 6'b100_001`처럼 왼쪽 연결 + `_` 구분으로 출력 표를 한 줄씩 옮긴다
- TB 기대 출력은 저장하는 상태가 아니라 `exp_state`에서 매번 계산한다 (리셋 step 포함)
