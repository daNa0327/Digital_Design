# Traffic Light FSM — SVA Checker

`08_Traffic_FSM`의 신호등 FSM에 SystemVerilog Assertions(SVA) checker를 `bind`로 붙였습니다. RTL과 TB는 수정하지 않았고, 정상 RTL에서 assertion이 하나도 실패하지 않는지 확인한 뒤, 버그를 일부러 넣어 각 property가 실제로 버그를 잡는지 확인했습니다.

## Overview
- 목적: concurrent assertion, `disable iff`, `|=>`, `$stable`, `$onehot`, `bind`로 RTL 밖에서 checker 붙이기, 버그를 넣어서 assertion이 실제로 동작하는지 확인
- 시뮬레이터: Vivado 2024.2 xsim (프로젝트 모드, Behavioral Simulation)
- 결과: 정상 RTL `[TB] PASS`, assertion 실패 0건 / 버그 3종 모두 해당 property가 FAIL

## Spec
**Checker** (`traffic_sva`, `bind traffic_fsm traffic_sva u_sva (.*);`)

| property | 규칙 | 식 |
|---|---|---|
| `p_no_both_green` | 두 방향이 동시에 초록이 되지 않는다 | `!(HG && VG)` |
| `p_h_onehot` | 가로 신호등은 항상 하나만 켜진다 | `$onehot({HG, HY, HR})` |
| `p_v_onehot` | 세로 신호등은 항상 하나만 켜진다 | `$onehot({VG, VY, VR})` |
| `p_hold_no_tick` | `tick`이 없으면 다음 클럭에 상태 유지 | `!tick \|=> $stable(state)` |
| `p_move_on_done` | `tick && done`이면 다음 클럭에 상태가 바뀐다 | `tick && done \|=> !$stable(state)` |

- 모든 property: `@(posedge clk) disable iff (!rst_n)`, 실패 시 `$error("...")`로 규칙 이름이 드러나는 메시지
- 포트 이름을 DUT 신호와 같게 맞춰 `.*`로 내부 신호(`state`, `done`)까지 연결. DUT 안의 enum 타입은 checker에서 못 쓰므로 `state`는 `logic [1:0]`
- `next`, `cnt`는 받지 않았다. `next`는 RTL의 계산 과정이라 결과(`state`)를 다음 클럭에 보는 쪽으로 검사

## File Structure
```text
09_Traffic_SVA/
├── sva/
│   └── Traffic_SVA.sv             # module traffic_sva + bind
└── README.md

# 재사용 (복사하지 않음)
08_Traffic_FSM/rtl/Traffic_FSM.sv  # DUT
08_Traffic_FSM/tb/tb_Traffic_FSM.sv  # TB (G_TIME = 5, Y_TIME = 2)
```

## Verification Result
**정상 RTL**

| 항목 | 결과 (xsim) |
|---|---|
| TB | `[TB] PASS` |
| SVA | `Assertion failed` 0건 |

**버그 주입** (08 RTL을 잠시 수정 → 확인 후 원복)

| 버그 | RTL 수정 | 걸린 property | 안 걸린 property |
|---|---|---|---|
| A | 다음 상태 블록에서 `if (tick)` 제거 | `p_hold_no_tick` | `p_move_on_done` (`tick && done`일 때 전이는 여전히 정상) |
| B | `HR_VG` 출력을 `6'b100_100` | `p_no_both_green` | `p_h_onehot`, `p_v_onehot` (방향별로는 불이 하나씩이라 onehot은 지켜짐) |
| C | `HR_VG` 출력을 `6'b110_100` | `p_no_both_green`, `p_h_onehot` | `p_v_onehot` |

**TB와 SVA 비교**

| 버그 | TB (`CHECK_FAIL`) | SVA |
|---|---|---|
| A | 첫 실패 376 ns. 상태가 한 번 어긋나면 이후 거의 매 step 실패 (최종 `errors=147`) | 첫 실패 385 ns (`Started: 375 ns`). 0~1000 ns에서 6번(385, 485, 545, 815, 905, 965 ns), 규칙이 깨진 클럭만 짚는다 |
| B, C | 첫 실패 86 ns | 첫 실패 95 ns |

- 세 버그 모두 TB가 1클럭 먼저 찍었다. 값은 posedge(A: 375 ns, B/C: 85 ns)에 바뀌고, TB는 1 ns 뒤에 바로 비교하지만 concurrent assertion은 다음 엣지 직전에 샘플링한다. SVA의 `Started`는 원인이 된 클럭(375 ns)을 가리킨다
- 상태 전이 버그(A)는 TB가 증상을 계속 찍는 동안, SVA는 "tick 없이 상태가 바뀌었다"는 원인을 그 클럭에 알려 줬다
- 첫 실패는 tick을 1, 0 번갈아 넣는 구간(375 ns)이다. tick 연속 구간에서는 `tick = 0`인 클럭이 없어서 이 버그가 드러나지 않는다

## Key Learning
```systemverilog
p_no_both_green: assert property (@(posedge clk) disable iff (!rst_n) !(HG && VG))
    else $error("both directions green");                 // assert에는 "항상 참이어야 하는 것"을 쓴다

p_hold_no_tick: assert property (@(posedge clk) disable iff (!rst_n) !tick |=> $stable(state))
    else $error("state changed without tick");

bind traffic_fsm traffic_sva u_sva (.*);                  // RTL 수정 없이 checker를 DUT 안에 붙인다
```
- property마다 맡는 규칙이 다르다: 두 방향 동시 초록(B)은 onehot 규칙으로는 못 잡고, `p_no_both_green`만 잡는다
- SVA가 TB보다 먼저 잡는 것은 아니다. 샘플링 시점 때문에 이번 버그 3개 모두 1클럭 늦었고, 대신 어떤 규칙이 깨졌는지 이름으로 알려 준다
- immediate `assert (...)`는 절차 블록 안에서만 쓸 수 있다. 모듈 본문에서 매 클럭 검사하려면 `assert property`