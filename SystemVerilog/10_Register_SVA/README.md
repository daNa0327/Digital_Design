# Register File — SVA Checker

`07_Register`의 2R1W register file에 SVA checker를 `bind`로 붙였습니다. RTL과 TB는 수정하지 않았습니다. 정상 RTL에서 assertion 실패가 0건인지 확인한 뒤, 버그 3종을 넣어 각 property가 맡은 규칙만 정확히 잡는지 확인했습니다.

## Overview
- 목적: `$past`로 "1클럭 전" 표현, `|=>` 안의 중첩 implication, 이름 붙인 `sequence`/`property`, 파라미터를 넘기는 `bind`
- 시뮬레이터: Vivado 2024.2 xsim (프로젝트 모드, Behavioral Simulation)
- 결과: 정상 RTL `[TB] PASS`, assertion 실패 0건 / 버그 3종 모두 해당 property가 FAIL

## Spec
**Checker** (`register_file_sva`)

| property | 규칙 | 식 (포트 1 기준) |
|---|---|---|
| `p_x0_read1/2` | 주소 0을 읽으면 항상 0 | `!raddr1 \|-> !rdata1` |
| `p_write_read1/2` | 0이 아닌 주소에 쓰고 다음 클럭에 같은 주소를 읽으면 쓴 값이 나온다 | `s_write \|=> ((raddr1 == $past(waddr)) \|-> (rdata1 == $past(wdata)))` |
| `a_hold1/2` (`p_hold1/2`) | 1클럭 전에 쓰기가 없고 읽기 주소가 그대로면 읽은 값도 그대로 | `(!$past(we) && $stable(raddr1)) \|-> $stable(rdata1)` |

- `sequence s_write; we && (waddr != 0); endsequence` — RTL 쓰기 조건과 같은 식에 이름을 붙임
- 읽기가 조합 회로(`assign`)라서 주소와 값은 같은 클럭에 보인다 → x0 규칙은 `|->`, 쓰기 결과는 다음 클럭이라 `|=>`
- `p_hold`의 조건은 `we`가 아니라 `$past(we)`. 쓰기 결과가 다음 클럭에 `rdata`로 나타나기 때문
- `p_hold`는 다른 주소에 쓴 경우도 검사에서 뺀다 (엄격한 조건 → 검사 횟수는 줄지만 정상 RTL에서 잘못된 FAIL은 없음)
- 모든 property: `@(posedge clk) disable iff (!rst_n)`


## File Structure
```text
10_Register_SVA/
├── sva/
│   └── Register_File_SVA.sv          # module register_file_sva + bind
└── README.md

# 재사용 (복사하지 않음)
07_Register/rtl/Register_file.sv      # DUT (WIDTH = 8, DEPTH = 4)
07_Register/tb/tb_Register_file.sv    # TB (directed + random 50회)
```

## Verification Result
**정상 RTL**

| 항목 | 결과 (xsim) |
|---|---|
| TB | `[TB] PASS` |
| SVA | `Assertion failed` 0건 |

**버그 주입** (07 RTL을 잠시 수정 → 확인 후 원복)

| 버그 | RTL 수정 | 걸린 property | 안 걸린 property |
|---|---|---|---|
| A | 쓰기 조건에서 `waddr != 0` 제거 | `p_x0_read1/2` | `p_write_read` (`s_write`에 `waddr != 0`이 있어 검사 대상 아님), `p_hold` |
| B | `mem[waddr] <= ~wdata` | `p_write_read1/2` | `p_x0_read`, `p_hold` (틀린 값이어도 그대로 유지됨) |
| C | `rdata2 = mem[raddr1]` | `p_x0_read2`, `p_write_read2`, `a_hold2` | 포트 1 property 전부 |

**TB와 SVA 첫 실패 시각**

| 버그 | TB (`CHECK_FAIL`) | SVA | 최종 TB |
|---|---|---|---|
| A | 26 ns | 35 ns | `errors=58` |
| B | 61 ns | 135 ns (`Started: 125 ns`) | `errors=149` |
| C | 61 ns | 75 ns | `errors=77` |

- A, C: 10강과 같은 패턴. TB는 posedge 1 ns 뒤 비교, concurrent assertion은 다음 엣지 직전 샘플링이라 1클럭 늦다
- B: SVA가 7클럭 늦었다. `p_write_read`는 "쓴 **다음 클럭**에 같은 주소를 읽을 때"만 검사하는데, directed 구간은 같은 클럭에 쓰고 읽는 경우(read-during-write)만 있어서 그 상황이 random 구간(125 ns)에 처음 생겼다. 그 전까지는 vacuous pass. TB는 `ref_mem`으로 어느 주소든 매 step 비교해서 먼저 잡았다
- C, 225 ns `a_hold2`: `raddr2`는 그대로인데 `raddr1`이 바뀌자 `rdata2`가 변했다 → 포트 2가 자기 주소가 아닌 값을 본다는 것을 바로 짚었다

## Key Learning
```systemverilog
sequence s_write; we && (waddr != 0); endsequence
p_write_read1: assert property (@(posedge clk) disable iff (!rst_n)
    s_write |=> ((raddr1 == $past(waddr)) |-> (rdata1 == $past(wdata))));   // 다음 클럭에 (같은 주소면 → 쓴 값)
```
- 조건 하나만으로는 부족할 때 `|=>` 오른쪽에 `|->`를 한 번 더 넣는다. 다른 주소를 읽는 정상 동작에서 잘못된 FAIL을 막기 위해
- `$past(x)`는 주소·데이터·제어 신호 모두에 쓴다. "쓰기가 없었다"도 지금 `we`가 아니라 `$past(we)`
- xsim 2024.2는 인자 있는 `property`/`sequence`를 지원하지 않는다 (타입 없는 인자는 경고 후 assertion 무시, 타입 있는 인자는 xelab 멈춤) → 포트별로 `p_hold1`, `p_hold2`를 따로 만들었다