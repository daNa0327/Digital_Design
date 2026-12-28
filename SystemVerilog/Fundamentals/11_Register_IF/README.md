# Register File — Interface / Clocking Block Testbench

`07_Register`의 2R1W register file을 검증하던 TB를 `interface`와 `clocking block` 기반으로 다시 만들었습니다. RTL은 수정하지 않았고, 07 TB와 같은 시나리오와 같은 검사(posedge 전 옛 값, posedge 후 새 값)를 유지했습니다.

## Overview
- 목적: 신호 묶음(`interface`), 방향 선언(`modport`), 입력·샘플링 시점 고정(`clocking block`)
- 시뮬레이터: Vivado 2024.2 xsim (프로젝트 모드, Behavioral Simulation)
- 결과: directed 10 + random 50 step, `errors = 0` / 버그 2종을 옛 값 검사와 새 값 검사가 각각 하나씩 검출

## Spec
**Interface** (`rf_if`, 파라미터 `WIDTH = 8`, `DEPTH = 4`)

| 구성 | 내용 |
|---|---|
| 포트 | `clk` (TB에서 생성) |
| 신호 | `rst_n`, `we`, `raddr1/2`, `waddr`, `wdata`, `rdata1/2` |
| `modport dut` | `rdata1/2`만 output, 나머지 input |
| `modport tb` | `clk`, `rdata1/2`는 input, 나머지 output |
| `clocking cb` | `@(posedge clk)`, `input #1step`, `output #2` |

- `modport`는 선언만 했다. DUT가 일반 포트를 쓰기 때문에 아직 modport로 받는 모듈이 없다

**07 TB와 달라진 점**

| | 07 TB | 11 TB |
|---|---|---|
| 신호 선언 | TB에 하나씩 | `rf_if` 안에 한 번 |
| DUT 연결 | `.*` | `.we(bus.we)`처럼 포트별로 |
| 입력 넣기 | `@(negedge clk)`, `=` | `@(bus.cb)`, `bus.cb.we <= ...` (posedge 2 ns 뒤) |
| 옛 값 검사 | negedge `#1` 뒤 `rdata` | `bus.cb.rdata` (posedge 직전 샘플) |
| 새 값 검사 | posedge `#1` 뒤 `rdata` | posedge `#1` 뒤 `bus.rdata` (동일) |
| step 길이 | 1클럭 | 2클럭 |

## File Structure
```text
11_Register_IF/
├── if/
│   └── Register_IF.sv             # interface rf_if (modport, clocking)
├── tb/
│   └── tb_Register_IF.sv
├── docs/
│   └── waveform.png
└── README.md

# 재사용 (복사하지 않음)
07_Register/rtl/Register_file.sv   # DUT
```

## Testbench
한 step의 순서

| 시점 | 동작 |
|---|---|
| 엣지 A + 2 ns | `bus.cb`로 넣은 입력이 DUT에 들어간다 |
| 엣지 B | `bus.cb.rdata1/2`(엣지 직전 값)를 갱신 전 `ref_mem`과 비교 → 옛 값 검사 |
| 엣지 B | `ref_mem` 갱신 |
| 엣지 B + 1 ns | `bus.rdata1/2`를 갱신된 `ref_mem`과 비교 → 새 값 검사 |

- `check(rdata1_, rdata2_)`는 비교할 값을 인자로 받아 두 검사에 같이 쓴다
- 리셋 step은 옛 값 검사를 건너뛴다. 비동기 리셋이라 `ref_mem`보다 DUT가 먼저 0이 되기 때문
- 시나리오: 리셋 → x0 쓰기 무시 → 주소 1, 2, 3 쓰기 → 읽기 → 같은 주소 동시 읽기·쓰기 → `we = 0` 유지 → 리셋 → random 50회

## Waveform
![waveform](docs/waveform.png)

- directed 구간만 보이도록 random을 잠시 빼고 캡처. 위쪽 `rdata1/2`(하늘색)는 `bus`, 아래쪽(초록)은 `bus.cb`
- 입력은 7, 27, 47 ns ... 에 바뀐다 → posedge 2 ns 뒤 (`output #2`)
- 147 ns: 1번을 읽으면서 `55` 쓰기를 넣으면 `bus.rdata1`은 아직 `11`
- 155 ns posedge: `bus.rdata1`은 바로 `55`, `bus.cb.rdata1`은 직전 값 `11` → 같은 시각에 옛 값과 새 값을 둘 다 읽을 수 있다
- 165 ns: `bus.cb.rdata1`도 `55`. `cb`의 input은 매 posedge마다 직전 값으로 갱신된다

## Verification Result
**정상 RTL**

| 검사 | 결과 (xsim) |
|---|---|
| `check` 118회 × 읽기 포트 2개 (step 60회, 옛 값 58 + 새 값 60) | `errors = 0` |

- random은 50회로, 모든 입력 조합을 다 확인한 것은 아니다

**버그 주입** (07 RTL을 잠시 수정 → 확인 후 원복)

| 버그 | RTL 수정 | 의미 | 첫 `CHECK_FAIL` | 잡은 검사 |
|---|---|---|---|---|
| A | `always_ff @(negedge clk ...)` | 쓰기가 반 클럭 일찍 일어남 | 155 ns, exp=`11` got=`55` | 옛 값만 |
| B | `mem[waddr] <= #3 wdata` | 쓰기 결과가 3 ns 늦게 나타남 | 156 ns, exp=`55` got=`11` | 새 값만 |

- 1000 ns까지 각각 15건. A는 전부 posedge 시각(옛 값 검사), B는 전부 posedge + 1 ns(새 값 검사)
- 두 버그의 FAIL은 같은 step, 같은 포트에서 났고 exp와 got만 서로 바뀌었다. 쓰는 주소를 같은 step에서 읽을 때만 드러나는 버그이기 때문
- 둘 중 한 검사만 있었다면 A나 B 중 하나는 PASS로 지나간다

## Key Learning
```systemverilog
@(bus.cb); if (rst_n_) check(bus.cb.rdata1, bus.cb.rdata2);   // 엣지 직전에 샘플링한 값
...                                                           // ref_mem 갱신
#1 check(bus.rdata1, bus.rdata2);                             // 지금 DUT 출력
```
- `@(bus.cb)`에서 깨어났을 때 DUT의 `mem`은 이미 바뀐 뒤다. 옛 값은 `bus.rdata`가 아니라 `bus.cb.rdata`로 읽어야 한다
- `clocking block`의 output은 `<=`로만 넣는다. 넣은 값은 바로 들어가지 않고 skew(`#2`) 뒤에 들어가므로, 그 전에 검사하면 이전 step의 주소를 보게 된다
- `.*`는 interface 안의 신호까지 찾아 주지 않으므로 DUT 포트를 하나씩 연결한다
