# Asynchronous FIFO

쓰기와 읽기가 서로 다른 클럭으로 동작하는 비동기 FIFO를 SystemVerilog로 설계하고 검증했습니다. Gray 포인터와 2단 동기화기로 클럭 경계를 넘기고, self-checking testbench → agent 두 개짜리 UVM → SVA `bind` 순서로 확인했습니다. 버그 4개를 넣어 scoreboard와 SVA가 각각 무엇을 잡는지도 비교했습니다.

## Overview
- 목적: CDC(clock domain crossing) 설계, 클럭이 다른 두 agent로 만드는 UVM 환경, 동기화 구조를 검사하는 SVA
- 시뮬레이터: Vivado 2024.2 xsim (UVM 1.2, 프로젝트 모드, Behavioral Simulation)
- 결과: self-checking TB `errors = 0`, `checks = 47` / UVM `errors = 0`, `checks = 49`, cross coverage 100%, SVA 에러 0
- 버그 주입: 4개 모두 검출. **동기화기 클럭을 잘못 연결한 버그는 scoreboard가 PASS, coverage가 100%인데 SVA만 잡았다**

## Spec
**Async FIFO** (`async_fifo #(WIDTH = 8, DEPTH = 8)`, 클럭 2개, 비동기 리셋)

| 포트 | 방향 | 폭 | 클럭 | 설명 |
|---|---|---|---|---|
| `wr_clk`, `rd_clk` | input | 1 | | 쓰기 클럭, 읽기 클럭 (posedge) |
| `wr_rst_n`, `rd_rst_n` | input | 1 | | 각 클럭 쪽의 active-low 비동기 리셋 |
| `wr_en` | input | 1 | `wr_clk` | 쓰기 요청 |
| `wr_data` | input | `WIDTH` | `wr_clk` | 쓸 데이터 |
| `full` | output | 1 | `wr_clk` | 1이면 쓰기를 무시한다 |
| `rd_en` | input | 1 | `rd_clk` | 읽기 요청 |
| `rd_data` | output | `WIDTH` | `rd_clk` | 읽은 데이터. 읽기를 받은 posedge 뒤에 나오는 레지스터 출력 |
| `empty` | output | 1 | `rd_clk` | 1이면 읽기를 무시하고 `rd_data`를 유지한다 |

**full / empty 판단**

포인터는 주소보다 1비트 넓다 (`DEPTH = 8`이면 4비트). 맨 위 비트로 한 바퀴 돌았는지 구분한다.

| 신호 | 비교 (Gray) | 조건 |
|---|---|---|
| `full` | `wr_gray` ↔ `rd_gray_sync` | 위 두 비트는 반대, 나머지는 같음 |
| `empty` | `rd_gray` ↔ `wr_gray_sync` | 모든 비트가 같음 |

- 상대 포인터는 2단 동기화기를 거쳐 늦게 도착한다. 그래서 `full`과 `empty`는 **켜질 때는 바로, 꺼질 때는 늦게** 바뀐다. 잠깐 더 기다릴 뿐 덮어쓰거나 빈 칸을 읽지는 않는다
- `mem`의 데이터에는 동기화기가 없다. 포인터가 동기화되어 `empty`가 풀렸을 때는 데이터가 이미 `mem`에 자리 잡고 있다

## Schematic
**전체 구조**

![schematic](docs/schematic.png)

클럭 경계를 넘는 제어 신호는 `wr_gray`와 `rd_gray`뿐이고, 둘 다 받는 쪽 클럭으로 동작하는 `sync_2ff`를 거친다.

**CDC 경로** (`u_wr_ctrl` → `u_sync_wr2rd`)

![cdc schematic](docs/schematic_cdc.png)

`wr_gray_reg`와 `ff1_reg` 사이에 조합 논리가 없다. Gray 값을 레지스터에 담은 뒤 넘기므로 XOR에서 생긴 glitch가 상대 클럭에 잡히지 않는다. 이전 [Verilog 버전](../../../Verilog/Projects/08_FIFO/Asynchronous)은 XOR 출력을 동기화기에 바로 넣었고, RTL 시뮬레이션으로는 차이가 보이지 않는 이 부분을 이번에 고쳤다.

## File Structure
```text
02_Async_FIFO/
├── rtl/
│   ├── Async_FIFO.sv              # DUT: 모듈 연결, mem
│   ├── wr_ctrl.sv                 # 쓰기 포인터, full
│   ├── rd_ctrl.sv                 # 읽기 포인터, empty
│   └── sync_2ff.sv                # 2단 동기화기
├── tb/
│   └── tb_Async_FIFO.sv           # self-checking TB
├── uvm/
│   ├── fifo_if.sv                 # interface, clocking block 2개
│   ├── fifo_pkg.sv                # package fifo_pkg (UVM class 전체)
│   └── tb_fifo_pkg.sv             # top: 클럭 2개, 리셋, DUT 연결, run_test
├── sva/
│   └── async_FIFO_SVA.sv          # SVA checker, bind
├── docs/
│   ├── schematic.png
│   ├── schematic_cdc.png
│   ├── waveform_bugA.png
│   ├── waveform_bugC.png
│   ├── waveform_selfchecking.png
│   └── waveform_uvm.png
└── README.md
```

## Testbench
클럭은 두 환경 모두 `wr_clk` 10 ns, `rd_clk` 14 ns다. 주기가 달라 두 엣지의 간격이 계속 바뀐다.

### 1. Self-checking TB
클럭이 다르므로 `write`와 `read` task를 따로 두고, queue(`exp_mem[$]`)로 데이터 순서를 비교한다.

| 순서 | 자극 | 확인하려는 것 |
|---|---|---|
| 1 | 쓰기 10회 | 정확히 8개에서 `full`, 마지막 2회 무시 |
| 2 | 읽기 10회 | 쓴 순서대로 출력, `empty`, 마지막 2회 무시 |
| 3 | 쓰기 50회와 읽기 50회를 `fork`로 동시에 | 포인터가 여러 바퀴 돌아도 순서 유지 |
| 4 | 읽기 20회 | 남은 데이터까지 모두 출력 |

### 2. UVM
```text
uvm_test_top (fifo_test)
└─ env (fifo_env)
   ├─ wr_agt (wr_agent) : sqr → drv, mon ─┐
   ├─ rd_agt (rd_agent) : sqr → drv, mon ─┤
   └─ scb (fifo_scoreboard) ←─────────────┘ wr_imp, rd_imp
```

| class | 역할 |
|---|---|
| `wr_item`, `rd_item` | 각 클럭에서 넣을 입력(`rand`)과 관찰한 출력 |
| `wr_seq`, `rd_seq` | 랜덤 50개. 요청이 1일 확률을 변수 `pct`로 정한다 |
| `wr_driver`, `rd_driver` | item을 받아 `wr_cb`, `rd_cb`로 구동 |
| `wr_monitor`, `rd_monitor` | 자기 클럭마다 실제 신호를 읽어 scoreboard로 보냄 |
| `fifo_scoreboard` | 쓰기와 읽기를 따로 받아 queue로 비교하고 coverage를 센다 |

`run_pair(쓰기 %, 읽기 %)`로 두 sequence를 동시에 실행한다: `(50, 50)` → `(90, 20)` → `(20, 90)` → `(0, 100)`. 마지막은 남은 데이터를 모두 꺼내는 구간이다.

**Scoreboard가 검사하는 것**

| 검사 | 내용 |
|---|---|
| 데이터 | 읽은 값이 쓴 순서와 같은가 |
| overflow | 8개가 찼는데 쓰기가 받아들여졌는가 |
| underflow | 비었는데 읽기가 받아들여졌는가 |
| 남은 데이터 | 끝났을 때 queue가 비어 있는가 |

- 요청이 받아들여졌는지는 **DUT의 `full`, `empty`** 로 판단하고, queue는 규칙을 어겼는지 볼 때만 쓴다. `full`과 `empty`는 늦게 꺼지는 것이 정상이라 queue 개수와 매 클럭 비교하면 정상 DUT도 FAIL이 된다
- `checks`는 실제로 비교한 읽기 데이터의 개수다

**Coverage:** `x_full` (`wr_en` × `full`), `x_empty` (`rd_en` × `empty`)

### 3. SVA (bind)
```systemverilog
bind async_fifo async_fifo_sva #(.WIDTH(WIDTH), .DEPTH(DEPTH)) u_sva (.*);
```

| 규칙 | 클럭 | 내용 |
|---|---|---|
| `a_full` | `wr_clk` | full에서 쓰기 요청 → `wr_ptr` 유지 |
| `a_empty` | `rd_clk` | empty에서 읽기 요청 → `rd_ptr`, `rd_data` 유지 |
| `a_wr_gray` | `wr_clk` | `wr_gray`는 한 번에 최대 1비트만 바뀐다 |
| `a_rd_gray` | `rd_clk` | `rd_gray`는 한 번에 최대 1비트만 바뀐다 |
| `a_wr2rd` | `rd_clk` | `wr_gray_sync`는 2 `rd_clk` 전의 `wr_gray`와 같다 |
| `a_rd2wr` | `wr_clk` | `rd_gray_sync`는 2 `wr_clk` 전의 `rd_gray`와 같다 |

최종 판정은 `[SCB] PASS`와 `UVM_ERROR : 0`을 **둘 다** 본다.

## Waveform
**Self-checking TB**

![self-checking waveform](docs/waveform_selfchecking.png)

- 125 ns: 8번째 쓰기와 동시에 `full = 1`. 161 ns에 읽었지만 `full`은 `wr_clk` 두 번 뒤인 175 ns에 내려간다
- 55 ns에 처음 썼지만 `empty`는 `rd_clk` 두 번 뒤인 77 ns에 내려간다
- 동시 구간: 쓰기가 더 빨라 `full`이 11번 뜬다. 쓰기 50회 중 39회만 받아들여져 `checks`는 8 + 39 = 47이다

**UVM**

![uvm waveform](docs/waveform_uvm.png)

- `(90, 20)` 구간 (약 0.75 ~ 1.45 us): `full`이 반복해서 뜬다
- `(20, 90)` 구간 (약 1.45 ~ 2.15 us): `full`이 풀리고 `empty`가 반복해서 뜬다

## Verification Result
```text
# Self-checking TB
[TB] PASS: errors=0 checks=47

# UVM + SVA
[SCB] PASS: errors=0 checks=49
[SCB] x_full=100.00% x_empty=100.00%
UVM_ERROR :    0
```

**버그 주입** (RTL을 한 번에 하나씩 수정 → 확인 후 원복)

| 버그 | RTL 수정 | scoreboard 첫 검출 | SVA 첫 검출 | `UVM_ERROR` |
|---|---|---|---|---|
| A. `full` 비교 오류 | 위 두 비트 반전 → 맨 위 한 비트만 반전 | 1045 ns (overflow) | **못 잡음** | 33 |
| B. Gray 변환 없음 | `wr_gray <= wr_ptr_next` | 385 ns (overflow) | **65 ns** (`a_wr_gray`) | 73 |
| C. 동기화기 클럭 오류 | `u_sync_wr2rd`에 `wr_clk`, `wr_rst_n` 연결 | **못 잡음 (PASS)** | 77 ns (`a_wr2rd`) | 22 |
| D. empty여도 읽기 | `do_rd = rd_en` | 145 ns (overflow) | 77 ns (`a_empty`) | 122 |

`UVM_ERROR`에는 scoreboard의 마지막 FAIL 한 줄도 포함된다 (A, B, D).

- **B:** SVA가 320 ns 먼저, 원인을 바로 가리킨다. scoreboard에는 overflow, underflow, 데이터 오류처럼 결과만 나온다
- **D:** SVA는 12번, scoreboard는 109번 울렸다. `rd_ptr`이 `wr_ptr`을 지나치면 두 값이 달라져 `empty`가 꺼지므로, SVA는 한 바퀴 돌아 다시 같아질 때만 울린다. 그 사이의 잘못된 읽기는 queue로 세는 scoreboard가 잡는다

**버그 A: scoreboard만 잡는다**

![bug A](docs/waveform_bugA.png)

- 900 ~ 959 ns: `wr_ptr = 10`, `rd_ptr = 5`로 5개만 찼는데 `full = 1`이다
- 1045 ns: `wr_ptr`이 0 → 1, `rd_ptr = 8`로 9개가 찼는데 `full = 0`이다. 아직 읽지 않은 칸을 덮어써 1099 ns부터 데이터가 틀린다 (`exp=0a got=2f`)
- `a_full`은 "`full`이면 움직이지 않는다"만 보므로, `full`이 **제때 떴는지**는 알 수 없다

**버그 C: scoreboard는 PASS, SVA만 잡는다**

![bug C](docs/waveform_bugC.png)

- 75 ns: `rd_clk = 0`인데 `wr_gray_sync`가 바뀐다. `wr_clk`의 엣지에서 바뀐 것이고, 77 ns에 `a_wr2rd`가 실패한다
- 값은 순서대로 넘어가 데이터가 모두 맞고 coverage도 100%다. 실제 하드웨어에서는 `rd_clk` 쪽이 동기화되지 않은 신호를 받아 metastability가 생길 수 있다

**만들면서 고친 문제**

| 문제 | 영향 | 수정 |
|---|---|---|
| `sync_2ff` 두 개의 클럭을 서로 바꿔 연결 | 동기화가 되지 않음. 데이터 비교로는 보이지 않음 | 받는 쪽 클럭으로 수정. 같은 실수를 버그 C로 재현해 SVA가 잡는지 확인 |
| `mem[wr_ptr]`에 4비트 포인터를 그대로 사용 | 9번째 쓰기부터 없는 주소에 접근 | 아래 3비트만 주소로 사용 |
| scoreboard가 `full`, `empty`를 queue 개수와 매 클럭 비교 | 정상 DUT도 FAIL | 받아들여졌는지는 DUT 신호로, 규칙 위반은 queue로 판단 |
| TB가 `full`이 뜨는지만 확인 | 7개에서 일찍 떠도 PASS | `exp_mem.size() != DEPTH` 조건 추가 |

## Key Learning
```systemverilog
wr_gray <= wr_ptr_next ^ (wr_ptr_next >> 1);   // Gray 값을 레지스터에 담은 뒤 상대 클럭으로 넘긴다
```
```systemverilog
assign full = (wr_gray == {~rd_gray_sync[AW:AW-1], rd_gray_sync[AW-2:0]});   // 내 포인터 ↔ 동기화한 상대 포인터
```
```systemverilog
do_wr_ = item.wr_en && !item.full;             // 받아들여졌는지는 DUT 신호로
if (do_wr_ && exp_mem.size() == DEPTH) ...     // 규칙을 어겼는지는 queue로 (overflow)
```
- Gray 코드는 여러 비트가 섞여 읽히는 것을 막고, 2단 동기화기는 metastability가 퍼지는 것을 줄인다. 역할이 달라 둘 다 필요하다
- 클럭이 다르면 agent, clocking block, assertion을 모두 클럭별로 나눈다. `` `uvm_analysis_imp_decl ``로 scoreboard의 입구도 둘로 나눈다
- CDC 버그는 데이터가 맞고 coverage가 100%여도 남아 있을 수 있다. 동기화 구조 자체를 SVA로 검사해야 한다
