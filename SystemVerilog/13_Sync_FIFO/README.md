# Synchronous FIFO

`count`로 full과 empty를 구분하는 동기식 FIFO를 SystemVerilog로 설계하고, 두 단계로 검증했습니다. 먼저 queue를 기준 모델로 쓰는 self-checking testbench로 확인하고, 같은 DUT를 UVM 환경에서 랜덤 자극과 coverage로 다시 검증했습니다. 여기에 SVA checker를 `bind`로 붙이고, 버그 4개를 넣어 scoreboard와 SVA가 각각 무엇을 잡는지 비교했습니다.

## Overview
- 목적: Sync FIFO 설계, queue 기준 모델, 처음부터 만드는 UVM 환경 (sequence, driver, monitor, scoreboard, coverage), SVA `bind`
- 시뮬레이터: Vivado 2024.2 xsim (UVM 1.2, 프로젝트 모드, Behavioral Simulation)
- 결과: self-checking TB `errors = 0`, `checks = 71` / UVM `errors = 0`, `checks = 153`, functional coverage 100%, SVA 에러 0
- 버그 주입: 4개 모두 검출. 그중 2개는 scoreboard와 SVA 중 **한쪽만** 잡았다

## Spec
**Sync FIFO** (`sync_fifo #(WIDTH = 8, DEPTH = 8)`, 단일 클럭, 비동기 리셋)

| 포트 | 방향 | 폭 | 설명 |
|---|---|---|---|
| `clk` | input | 1 | 클럭 (posedge) |
| `rst_n` | input | 1 | active-low 비동기 리셋 → `count`, `wr_ptr`, `rd_ptr` = 0 |
| `wr_en` | input | 1 | 쓰기 요청 |
| `rd_en` | input | 1 | 읽기 요청 |
| `wr_data` | input | `WIDTH` | 쓸 데이터 |
| `rd_data` | output | `WIDTH` | 읽은 데이터. 읽기를 받은 posedge 뒤에 나오는 레지스터 출력 |
| `full` | output | 1 | `count == DEPTH` |
| `empty` | output | 1 | `count == 0` |

| 상황 | 동작 |
|---|---|
| full에서 쓰기 | 무시 |
| empty에서 읽기 | 무시, `rd_data` 유지 |
| 동시 읽기·쓰기 | 둘 다 수행, `count` 유지 |
| full에서 동시 읽기·쓰기 | 읽기만 수행 |
| empty에서 동시 읽기·쓰기 | 쓰기만 수행 |

- `mem`과 `rd_data`는 리셋하지 않는다. 첫 읽기 전까지 `rd_data`가 X인 것은 정상이다
- 포인터가 `DEPTH - 1` 다음에 0으로 자연스럽게 돌아가므로 `DEPTH`는 2의 거듭제곱이어야 한다

## Schematic
![schematic](docs/schematic.png)

## File Structure
```text
13_Sync_FIFO/
├── rtl/
│   └── Sync_FIFO.sv               # DUT
├── tb/
│   └── tb_Sync_FIFO.sv            # self-checking TB
├── uvm/
│   ├── fifo_if.sv                 # interface, clocking block
│   ├── fifo_pkg.sv                # package fifo_pkg (UVM class 전체)
│   ├── tb_fifo_pkg.sv             # top: 클럭, 리셋, DUT 연결, run_test
│   └── uvm_example.sv             # UVM 고정 틀 모음 (시뮬레이션에 쓰지 않음)
├── sva/
│   └── Sync_FIFO_SVA.sv           # SVA checker, bind
├── docs/
│   ├── schematic.png
│   ├── waveform_bugB.png
│   ├── waveform_bugD.png
│   ├── waveform_selfchecking.png
│   └── waveform_uvm.png
└── README.md
```

## Testbench
### 1. Self-checking TB
queue(`exp_mem[$]`)를 기준 모델로 두고, 매 클럭 `rd_data`, `full`, `empty`를 비교한다.

| 순서 | 자극 | 확인하려는 것 |
|---|---|---|
| 1 | 쓰기 10회 | 8개에서 full, 마지막 2회 무시 |
| 2 | 읽기 10회 | 쓴 순서대로 출력, 마지막 2회 무시 |
| 3 | empty에서 동시 읽기·쓰기 | 쓰기만 수행 |
| 4 | 랜덤 50회 | 섞인 동작 |

### 2. UVM
```text
uvm_test_top (fifo_test)
└─ env (fifo_env)
   ├─ agt (fifo_agent)
   │  ├─ sqr (uvm_sequencer)
   │  ├─ drv (fifo_driver)
   │  └─ mon (fifo_monitor)
   └─ scb (fifo_scoreboard)
```

| class | 역할 |
|---|---|
| `fifo_item` | 한 클럭의 입력(`rand`)과 관찰한 출력 |
| `fifo_seq` | 제약 없는 랜덤 50개 |
| `fifo_wr_seq` | 쓰기 70%, 읽기 30%인 랜덤 50개. full까지 채운다 |
| `fifo_rd_seq` | 쓰기 30%, 읽기 70%인 랜덤 50개. 쌓인 데이터를 비운다 |
| `fifo_driver` | item을 받아 `vif.cb`로 구동 |
| `fifo_monitor` | 매 클럭 실제 신호를 읽어 item으로 만들고 scoreboard로 보냄 |
| `fifo_scoreboard` | queue 모델과 비교하고 coverage를 센다 |

**Coverage:** `wr_en`, `rd_en`, `full`, `empty`와 두 cross (`x_full`: 쓰기 × 읽기 × full, `x_empty`: 쓰기 × 읽기 × empty)

- monitor가 담는 출력은 posedge **직전** 값이다. 그래서 scoreboard는 **비교한 뒤에** queue를 갱신한다. posedge 뒤에 비교하는 self-checking TB와는 순서가 반대다
- `checks > 0`도 PASS 조건에 넣어, monitor 연결이 빠져 한 번도 비교하지 않은 경우를 FAIL로 처리한다

### 3. SVA (bind)
```systemverilog
bind sync_fifo sync_fifo_sva #(.WIDTH(WIDTH), .DEPTH(DEPTH)) u_sva (.*);
```
RTL을 수정하지 않고 checker를 DUT 안에 붙여, 밖에서 안 보이는 `count`, `wr_ptr`, `rd_ptr`까지 검사한다.

| 규칙 | 내용 |
|---|---|
| `a_range` | `count`는 `DEPTH`를 넘지 않는다 |
| `a_full` | full에서 쓰기 요청 → `wr_ptr` 유지 |
| `a_empty` | empty에서 읽기 요청 → `rd_ptr`, `rd_data` 유지 |
| `a_both` | 동시 읽기·쓰기 → `count` 유지 |

- 실패하면 `` `uvm_error ``로 알려 UVM 요약의 `UVM_ERROR`에 함께 집계된다
- scoreboard의 PASS에는 SVA 결과가 들어 있지 않다. 최종 판정은 `[SCB] PASS`와 `UVM_ERROR : 0`을 **둘 다** 본다

## Waveform
**Self-checking TB**

![self-checking waveform](docs/waveform_selfchecking.png)

- 105 ns: 8번째 쓰기(`ed`)로 `full = 1`. 뒤이은 `66`, `1f`는 무시된다
- 135 ~ 205 ns: `d2`부터 `ed`까지 쓴 순서대로 나오고 `empty = 1`이 된다
- 235 ns: empty에서 동시 요청 → `14`가 써져 `empty = 0`, `rd_data`는 `ed` 유지

**UVM** (`fifo_seq` → `fifo_wr_seq` → `fifo_rd_seq`)

![uvm waveform](docs/waveform_uvm.png)

- 27 ~ 527 ns (`fifo_seq`): `empty`는 여러 번 1이 되지만 `full`은 한 번도 1이 되지 않는다
- 527 ~ 1027 ns (`fifo_wr_seq`): 695 ns에 처음 `full = 1`이 되고, 이후 full이 여러 번 반복된다
- 1027 ns부터 (`fifo_rd_seq`): 1035 ns에 `full`이 내려간 뒤 다시 1이 되지 않고, 1265 ns에 `empty = 1`이 된다

## Verification Result
```text
# Self-checking TB
[TB] PASS: errors=0 checks=71

# UVM + SVA: fifo_seq → fifo_wr_seq → fifo_rd_seq
[SCB] PASS: errors=0 checks=153
[SCB] coverage=100.00% x_full=100.00% x_empty=100.00%
UVM_ERROR :    0
```

**Coverage로 찾은 빈틈**

| 실행 | 결과 | 전체 | `x_full` | `x_empty` |
|---|---|---|---|---|
| `fifo_seq` | PASS, `checks = 53` | 83.33% | **50%** | 100% |
| `fifo_seq` → `fifo_wr_seq` → `fifo_rd_seq` | PASS, `checks = 153` | 100% | **100%** | 100% |

- 읽기와 쓰기가 각각 50%면 데이터가 쌓이지 않아 full이 나오지 않았다. PASS였지만 full 동작은 시험하지 않은 상태였다
- 쓰기와 읽기 비율을 바꾼 sequence만 추가했고 driver, monitor, scoreboard는 수정하지 않았다
- full에서 동시 읽기·쓰기는 self-checking TB에서 확인하지 못했던 경우다. `x_full` 100%로 이 조합이 실제로 나왔고, 그때도 `errors = 0`이다
- `x_empty`는 `fifo_seq`만으로 이미 100%라, `fifo_rd_seq`가 full에서 empty까지 비우는 것은 파형으로 확인했다
- `checks` 153회 = 랜덤 150회 + 첫 입력 전 1회 + 마지막 입력을 유지한 2회

**버그 주입** (RTL을 한 번에 하나씩 수정 → 확인 후 원복)

| 버그 | RTL 수정 | scoreboard 첫 검출 | SVA 첫 검출 | `UVM_ERROR` |
|---|---|---|---|---|
| A. full이어도 쓰기 | `do_wr = wr_en && !full` → `wr_en` | 715 ns (`full`) | 715 ns (`a_range`, `a_full`) | 65 |
| B. 동시 읽기·쓰기에서 `count` 증가 | `2'b11`에 `count <= count + 1` 추가 | 225 ns (`empty`) | **75 ns** (`a_both`) | 102 |
| C. full에서 `mem` 덮어쓰기 | `if (do_wr) mem[wr_ptr]` → `if (wr_en)` | 775 ns (`rd_data`) | **못 잡음** | 6 |
| D. empty에서 `rd_data` 변경 | `if (do_rd) rd_data` → `if (rd_en)` | **못 잡음 (PASS)** | 325 ns (`a_empty`) | 6 |

`UVM_ERROR`에는 scoreboard의 마지막 FAIL 한 줄도 포함된다 (A, B, C).

- **A:** `count`가 9가 되면 `full = (count == DEPTH)`가 0으로 떨어져 계속 써진다. 4비트 `count`가 15 다음에 0으로 돌아간 뒤에는 `a_range`가 조용해지지만 scoreboard 에러는 이어진다. SVA가 조용해졌다고 정상으로 돌아온 것이 아니므로 **첫 에러**부터 본다
- **C:** full이면 `wr_ptr == rd_ptr`이라 가장 오래된 데이터가 덮어써진다 (`exp=dc got=45`). 포인터와 `count`는 정상이라 SVA 규칙은 모두 지켜진다

**버그 B: SVA가 15클럭 먼저 잡는다**

![bug B](docs/waveform_bugB.png)

- 65 ns: 동시 읽기·쓰기인데 `count`가 3 → 4로 늘고, 다음 클럭인 75 ns에 `a_both`가 실패한다
- 225 ns: FIFO가 비었어야 하는데 `count = 6`이라 `empty = 0`이다. scoreboard는 `count`를 보지 못해 이때 처음 알아챈다

**버그 D: scoreboard는 PASS, SVA만 잡는다**

![bug D](docs/waveform_bugD.png)

- 315 ns: `empty = 1`인데 `rd_en = 1`에 `rd_data`가 37 → 46으로 바뀐다. 46은 이미 읽어 간 옛날 데이터다
- scoreboard는 받아들여진 읽기 다음에만 `rd_data`를 비교하므로 놓친다

**만들면서 고친 문제**

| 증상 | 원인 | 수정 |
|---|---|---|
| PASS인데 `x_full` 50% | 자극이 full 상태를 만들지 못함 | `fifo_wr_seq` 추가 |

## Key Learning
```systemverilog
case ({do_wr, do_rd})               // 동시 읽기·쓰기에서 count가 유지된다
    2'b01: count <= count - 1;      // if 두 개로 나누면 마지막 <= 만 남아 count가 틀어진다
    2'b10: count <= count + 1;
```
```systemverilog
if (prev_rd && (item.rd_data !== exp_data)) ...   // rd_data는 앞 item에서 요청한 읽기의 결과
prev_rd = do_rd_;                                 // 이번에 읽었는지 다음 비교를 위해 기억
```
- 포인터만으로는 full과 empty가 똑같이 `wr_ptr == rd_ptr`이라 구분할 수 없다. `count`를 따로 두면 구분된다
- UVM에서는 자극(sequence)이 구동(driver)과 분리되어 있어, 새 시나리오를 sequence 추가만으로 만들 수 있다
- component는 class를 쓰는 것만으로 동작하지 않는다. 선언, `create`, `connect`를 모두 해야 하고, 빠뜨려도 에러가 나지 않을 수 있다
- PASS는 비교한 것이 맞았다는 뜻이고, 무엇을 비교했는지는 coverage가 알려 준다
- scoreboard는 출력 **값**이 맞는지, SVA는 내부 신호가 **규칙**을 지키는지 본다. 버그 C와 D처럼 한쪽만 잡는 버그가 있어 둘 다 필요한 경우가 있다.
