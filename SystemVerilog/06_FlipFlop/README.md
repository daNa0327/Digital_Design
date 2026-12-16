# D / JK / T Flip-Flop (async vs sync reset)

active-low 리셋(`rst_n`)을 쓰는 D, JK, T 플립플롭을 작성했습니다. D FF는 `ASYNC` 파라미터와 `generate if`로 비동기/동기 리셋을 고를 수 있게 만들고, 두 방식의 차이가 드러나도록 클럭 엣지 사이에 리셋을 거는 self-checking testbench로 검증했습니다.

## Overview
- 목적: 비동기 리셋과 동기 리셋의 차이, active-low `rst_n`, `generate if`로 `always_ff` 블록 자체를 고르기, `case ({j, k})`, `always_ff` 규칙, 상태를 가진 회로의 TB 기대값 모델 실습
- 시뮬레이터: Vivado 2024.2 xsim
- 결과: DFF / JKFF / TFF 모두 `[TB] PASS`

## Spec
**D Flip-Flop** (`dff #(ASYNC)`)

| 포트 | 방향 | 폭 | 설명 |
|---|---|---|---|
| `clk` | input | 1 | 클럭 (posedge) |
| `rst_n` | input | 1 | active-low 리셋. `ASYNC = 1`이면 즉시, `0`이면 다음 posedge에서 `q = 0` |
| `d` | input | 1 | 데이터 입력 |
| `q` | output | 1 | 저장된 값 |

| 파라미터 | 기본값 | 설명 |
|---|---|---|
| `ASYNC` (`bit`) | 0 | 1: 비동기 리셋, 0: 동기 리셋 |

**JK Flip-Flop** (`jkff`, 비동기 리셋)

| `{j, k}` | 다음 `q` |
|---|---|
| `00` | 유지 |
| `01` | 0 |
| `10` | 1 |
| `11` | 반전 |

**T Flip-Flop** (`tff`, 비동기 리셋): `t = 1`이면 반전, `0`이면 유지

## Schematic
**DFF** (기본값 `ASYNC = 0`)

![dff_schematic](docs/dff_schematic.png)

- `RTL_REG_SYNC`: 동기 리셋 레지스터. Vivado 레지스터 셀의 리셋은 active-high라, `RST` 앞의 `RTL_MUX`가 `~rst_n`을 만든다
- 셀 이름 `d_sync.q_reg`: `generate if`의 블록 이름(`d_sync`)이 계층 이름이 된다

**JKFF**

![jkff_schematic](docs/jkff_schematic.png)

- `RTL_REG_ASYNC`: 비동기 리셋 레지스터. `CLR` 핀의 동그라미(active-low)에 `rst_n`이 반전 없이 바로 연결된다
- RTL의 `2'b00: q <= q;`(유지)는 `q`를 되돌리는 MUX가 아니라 **`CE`(clock enable) = 0**으로 구현됐다. `{j, k} = 00`이면 `CE = 0`
- `D`는 MUX가 `01` → 0, `10` → 1, `11` → `~q`(`RTL_INV`)를 고른다

**TFF**

![tff_schematic](docs/tff_schematic.png)

- MUX가 없다: `CE = t`, `D = ~q`(`RTL_INV`), `CLR = rst_n`
- 즉 T FF = D FF + `D = ~q` + `CE = t`

## File Structure
```text
06_FlipFlop/
├── rtl/
│   ├── DFF.sv                     # module dff (ASYNC 파라미터, generate if)
│   ├── JKFF.sv                    # module jkff
│   └── TFF.sv                     # module tff
├── tb/
│   ├── tb_DFF.sv                  # module tb_dff (self-checking, SYNC vs ASYNC)
│   ├── tb_JKFF.sv                 # module tb_jkff (self-checking)
│   └── tb_TFF.sv                  # module tb_tff (self-checking)
├── docs/
│   ├── dff_schematic.png
│   ├── dff_waveform.png
│   ├── jkff_schematic.png
│   ├── jkff_waveform.png
│   ├── tff_schematic.png
│   └── tff_waveform.png
└── README.md
```

## Testbench
공통 구조: 클럭 주기 10 ns(`always #5 clk = ~clk`). `step()`에서 negedge에 입력을 넣고, posedge 뒤 `#1`에 기대값을 갱신하고 `check()`

| 구성 | 역할 |
|---|---|
| 기대값 (`logic`) | TB가 따로 들고 있는 상태 변수. **이전 기대값**으로 다음 값을 계산하고, DUT 출력 `q`는 읽지 않는다 |
| `check()` | `q`와 기대값을 `!==`로 비교, 실패 시 `CHECK_FAIL t=.. dut=../sig=q rst_n=.. exp=.. got=..` |
| `errors` (`int`) | 실패마다 +1, 마지막에 PASS/FAIL 판정 |

**DFF** (`tb_dff`)
- `dut_sync`(`ASYNC = 0`), `dut_async`(`ASYNC = 1`)에 같은 `clk`, `rst_n`, `d`를 넣고 출력은 `q_sync`, `q_async`로 분리
- `step()`: posedge 기준이라 두 기대값의 규칙이 같다 (`rst_n ? d : 0`)
- `reset_mid()`: negedge 2 ns 뒤(posedge 3 ns 전)에 `rst_n = 0`. posedge **전**에 한 번 확인(`q_async = 0`, `q_sync` = 이전 값), posedge **후**에 한 번 더 확인(둘 다 0)
- 시나리오: 리셋 → 정상 동작으로 `q = 1` → `reset_mid()` → 리셋 유지 → 해제 후 정상 동작

**JKFF** (`tb_jkff`)
- 기대값: 특성 방정식 `Q⁺ = JQ' + K'Q` (RTL의 `case`와 다른 방식)
- 시나리오: 리셋 중 `j = k = 1`(입력 무시 확인) → `q` (0, 1) × `{j, k}` (4가지) 8칸을 `step` 8번으로 모두 채움. 상태를 안 바꾸는 입력을 먼저, 바꾸는 입력은 다음 상태로 넘어갈 때 사용

**TFF** (`tb_tff`)
- 기대값: `t ^ exp` (RTL의 `? :`와 다른 방식)
- 시나리오: 리셋 중 `t = 1` → `q` (0, 1) × `t` (0, 1) 4칸

## Waveform
**DFF**

![dff_waveform](docs/dff_waveform.png)

- 52 ns에 `rst_n`이 내려가면 `q_async`는 즉시 0, `q_sync`는 55 ns(다음 posedge)에 0. 3 ns 동안 두 DFF가 다르다
- 0~5 ns: `q_sync`는 첫 posedge까지 X, `q_async`는 0 ns부터 0 (`rst_n`이 X → 0으로 바뀐 것도 negedge). 첫 posedge 전 구간은 검사 대상에서 뺐다

**JKFF**

![jkff_waveform](docs/jkff_waveform.png)

- 10~20 ns: 리셋 중 `{j, k} = 11`이어도 `q = 0`
- 45 ns `10` → 1, 75 ns `01` → 0, 85 ns `11` → 1, 95 ns `11` → 0

**TFF**

![tff_waveform](docs/tff_waveform.png)

- 10~20 ns: 리셋 중 `t = 1`이어도 `q = 0`
- 35 ns `t = 1` → 1, 55 ns `t = 1` → 0. `t = 0`인 구간은 유지

## Verification Result
| 모듈 | 검사 | 결과 (xsim) |
|---|---|---|
| DFF | `check` 10회 × DUT 2개 (엣지 사이 리셋 포함) | `[TB] PASS`, errors=0 |
| JKFF | `check` 9회 (리셋 1 + 8칸) | `[TB] PASS`, errors=0 |
| TFF | `check` 5회 (리셋 1 + 4칸) | `[TB] PASS`, errors=0 |

## Key Learning
```systemverilog
always_ff @(posedge clk or negedge rst_n)   // 비동기: 감도 리스트에 리셋
always_ff @(posedge clk)                    // 동기: 클럭만
    if (!rst_n) q <= '0;                    // negedge rst_n이면 if (!rst_n) — 극성을 맞춘다

if (ASYNC) begin : d_async                  // 모듈 본문의 if = generate if
    always_ff @(posedge clk or negedge rst_n) ...
end else begin : d_sync                     // elaboration 뒤에는 한쪽 always_ff만 남는다
    always_ff @(posedge clk) ...
end

exp = rst_n ? ((j & ~exp) | (~k & exp)) : 1'b0;  // 기대값은 이전 기대값으로 계산 (DUT의 q를 읽지 않는다)
```
- 비동기와 동기의 차이는 리셋이 **클럭 엣지 사이**에 걸릴 때만 보인다. posedge 뒤에만 확인하면 두 방식이 똑같아 보여서, `ASYNC`가 아무 의미 없는 설계도 PASS가 나온다
- 리셋 전에 `q = 1`로 만들어 둬야 "리셋돼서 0"과 "원래 0"을 구별할 수 있다
