# Register / Shift Register / Register File

load enable 레지스터, SIPO/PISO 겸용 shift register, 2R1W register file을 작성했습니다. register file은 RV32I에서 다시 쓸 수 있도록 `WIDTH`/`DEPTH` 파라미터와 x0 = 0 규칙을 넣었고, 세 모듈 모두 self-checking testbench(directed + random)로 검증했습니다.

## Overview
- 목적: load enable(`en`), 시프트 `{q[WIDTH-2:0], sin}`, SIPO/PISO, unpacked 배열 저장 공간 `mem [DEPTH]`, 2R1W 포트 구조, 조합 읽기와 같은 사이클 읽기/쓰기, 배열 기대값 모델(`ref_mem`) 실습
- 시뮬레이터: Vivado 2024.2 xsim
- 결과: register / shift_register / register_file 모두 `[TB] PASS`

## Spec
**Register** (`register #(WIDTH = 4)`, 비동기 리셋)

| 포트 | 방향 | 폭 | 설명 |
|---|---|---|---|
| `clk` | input | 1 | 클럭 (posedge) |
| `rst_n` | input | 1 | active-low 비동기 리셋 → `q = 0` |
| `en` | input | 1 | 1이면 `d`를 저장, 0이면 유지 |
| `d` | input | `WIDTH` | 데이터 입력 |
| `q` | output | `WIDTH` | 저장된 값 |

**Shift Register** (`shift_register #(WIDTH = 4)`, 비동기 리셋, `WIDTH >= 2`)

| 포트 | 방향 | 폭 | 설명 |
|---|---|---|---|
| `clk`, `rst_n` | input | 1 | 위와 같음 |
| `load` | input | 1 | 1이면 `pdata`를 한 번에 저장 (`en`보다 우선) |
| `pdata` | input | `WIDTH` | 병렬 입력 |
| `en` | input | 1 | 1이면 왼쪽으로 한 칸 시프트, LSB에 `sin` |
| `sin` | input | 1 | 직렬 입력 |
| `q` | output | `WIDTH` | 병렬 출력 |
| `sout` | output | 1 | 직렬 출력 = `q[WIDTH-1]` (MSB) |

| 우선순위 | 조건 | 다음 `q` |
|---|---|---|
| 1 | `rst_n = 0` | 0 (즉시) |
| 2 | `load = 1` | `pdata` |
| 3 | `en = 1` | `{q[WIDTH-2:0], sin}` |
| 4 | 그 외 | 유지 |

**Register File** (`register_file #(WIDTH = 8, DEPTH = 4)`, 2R1W, 비동기 리셋)

| 포트 | 방향 | 폭 | 설명 |
|---|---|---|---|
| `clk`, `rst_n` | input | 1 | 리셋 시 모든 칸 0 |
| `raddr1`, `raddr2` | input | `$clog2(DEPTH)` | 읽기 주소 (포트 2개 독립) |
| `rdata1`, `rdata2` | output | `WIDTH` | `mem[raddrN]`, 조합 읽기 (클럭 없이 즉시) |
| `we` | input | 1 | 쓰기 enable |
| `waddr` | input | `$clog2(DEPTH)` | 쓰기 주소 |
| `wdata` | input | `WIDTH` | 쓰기 데이터 (posedge에서 저장) |

- x0 규칙: `waddr = 0`이면 쓰지 않는다 → `mem[0]`은 항상 0 (RISC-V `x0`)
- 같은 주소를 같은 사이클에 읽고 쓰면 posedge 전에는 옛 값, posedge 후에는 새 값
- `DEPTH`는 2의 거듭제곱이어야 한다. 아니면 존재하지 않는 칸의 주소가 생겨 읽기가 X

## Schematic
**Register**

![register_schematic](docs/register_schematic.png)

- `RTL_REG_ASYNC` 하나: `CE = en`, `D = d`, `CLR = rst_n`. 유지는 MUX 없이 `CE = 0`으로 구현

**Shift Register**

![shift_register_schematic](docs/shift_register_schematic.png)

- `CE` MUX(`q_i__0`): `load ? 1 : en` → load나 en 중 하나라도 1이면 저장
- `D` MUX(`q_i`): `load ? pdata : {q[2:0], sin}` → `load` 우선순위가 MUX 선택으로 나타난다
- `sout`은 `q[3]`에서 그대로 꺼낸다 (로직 없음)

**Register File**

![register_file_schematic](docs/register_file_schematic.png)

- 쓰기 조건: `RTL_NEQ`(`waddr != 0`)와 `we`를 `RTL_AND`
- 주소 디코더: `mem_reg[k]_i` MUX 4개가 `waddr == k`일 때만 1 → 쓰기 조건과 합쳐 칸별 `CE`
- 저장: 8비트 `RTL_REG_ASYNC` ×4. `D = wdata`(공유), `CLR = rst_n`
- 읽기: 4:1 `RTL_MUX` 2개(`raddr1`, `raddr2`)
- 즉 register file = 디코더 + `register` ×DEPTH + 읽기 MUX ×2
- `mem_reg[0]`은 `CE`가 켜질 수 없어 항상 0이지만 RTL 회로도(최적화 전)에는 FF로 남아 있다. 합성 결과는 확인하지 않았다

## File Structure
```text
07_Register/
├── rtl/
│   ├── Register.sv                # module register
│   ├── Shift_Register.sv          # module shift_register
│   └── Register_file.sv           # module register_file
├── tb/
│   ├── tb_Register.sv             # module tb_register (self-checking)
│   ├── tb_Shift_Register.sv       # module tb_shift_register (self-checking)
│   └── tb_Register_file.sv        # module tb_register_file (self-checking, ref_mem)
├── docs/
│   ├── register_schematic.png
│   ├── register_waveform.png
│   ├── shift_register_schematic.png
│   ├── shift_register_waveform01.png
│   ├── shift_register_waveform02.png
│   ├── register_file_schematic.png
│   ├── register_file_waveform01.png
│   └── register_file_waveform02.png
└── README.md
```

## Testbench
공통 구조: 클럭 주기 10 ns(`always #5 clk = ~clk`). `step()`에서 negedge에 입력을 넣고, posedge 뒤 `#1`에 기대값을 갱신하고 `check()`. 기대값은 **이전 기대값**으로 계산하고 DUT 내부/출력은 읽지 않는다

**Register** (`tb_register`)
- 기대값: `exp = rst_n ? (en ? d : exp) : 0`
- 시나리오: 리셋 → `en = 1` 로드 → `en = 0` 유지 ×2 → 로드 ×2 → `en = 0`인 리셋 → random 50회

**Shift Register** (`tb_shift_register`)
- 기대값: `exp_q = rst_n ? (load ? pdata : (en ? ((exp_q << 1) | sin) : exp_q)) : 0`, `exp_sout = exp_q[WIDTH-1]` (RTL의 concat과 다른 방식)
- `check()`: `q`와 `sout`을 따로 비교
- 시나리오: 리셋(`load = en = 1` 무시 확인) → SIPO: `sin` 1, 1, 0, 1 → `q = 1101` → 유지 → PISO: `load = en = 1`로 `1011` 로드(load 우선) → 시프트 3번으로 `sout` 1, 0, 1, 1 → random 50회

**Register File** (`tb_register_file`)
- 기대값 모델: `ref_mem [DEPTH]` 배열. DUT와 같은 규칙(리셋 시 전부 0, `we && waddr != 0`일 때만 쓰기)으로 갱신
- `check()`: `rdata1 == ref_mem[raddr1]`, `rdata2 == ref_mem[raddr2]`를 각각 비교, 실패 시 `CHECK_FAIL t=.. sig=.. raddr=.. exp=.. got=..`
- `step()`에서 **두 번** 확인
  - negedge `#1` (posedge 전): 아직 `ref_mem`을 갱신하기 전이라 기대값 = 옛 값. 읽기가 조합인지, 쓰기가 posedge 전에 새지 않는지 확인
  - posedge `#1` (posedge 후): 쓰기 반영, x0 유지, 리셋 확인
  - 리셋 step은 posedge 전 확인을 건너뛴다. 비동기 리셋으로 DUT는 negedge에서 바로 0이 되지만 `ref_mem`은 posedge 뒤에 비워지기 때문
- 시나리오: 리셋 → x0에 `AA` 쓰기(무시) → 1/2/3번에 11/22/33 → 읽기만 (1, 2), (3, 0) → 1번을 같은 사이클에 읽고 쓰기(`55`) → `we = 0` → 쓰기 중 리셋 → random 50회

## Waveform
**Register**

![register_waveform](docs/register_waveform.png)

- 25 ns `en = 1` → 5, 35~45 ns `en = 0`이라 `d`가 바뀌어도 5 유지, 55 ns → 9
- 70 ns `rst_n`이 내려가자마자 0 (비동기)

**Shift Register**

![shift_register_waveform01](docs/shift_register_waveform01.png)

- 10~20 ns: 리셋 중 `load = en = 1`, `pdata = 1111`이어도 `q = 0000`
- SIPO: 25 / 35 / 45 / 55 ns에 `0001` → `0011` → `0110` → `1101`
- PISO: 75 ns `load` 우선으로 `1011`, 이후 `0110` → `1100` → `1000`. `sout`은 1 → 0 → 1 → 1

![shift_register_waveform02](docs/shift_register_waveform02.png)

- random 구간, `errors = 0`

**Register File**

![register_file_waveform01](docs/register_file_waveform01.png)

- 20 ns: x0에 `aa`를 써도 `ref_mem[0]`, `rdata` 모두 00
- 60 ns: `raddr`가 바뀌는 negedge에서 바로 11, 22 → 조합 읽기
- 80 ns: 1번을 읽으면서 `55`를 쓰면 posedge(85 ns) 전에는 11, 후에는 55
- 100 ns: 리셋 → `rdata`는 100 ns에 즉시 00, `ref_mem`은 106 ns에 비워진다. 이 6 ns 때문에 리셋 step에서는 posedge 전 확인을 건너뛴다

![register_file_waveform02](docs/register_file_waveform02.png)

- random 50회 구간, `errors = 0`

## Verification Result
| 모듈 | 검사 | 결과 (xsim) |
|---|---|---|
| register | `check` 57회 (directed 7 + random 50) | `[TB] PASS`, errors=0 |
| shift_register | `check` 60회 × (`q`, `sout`) (directed 10 + random 50) | `[TB] PASS`, errors=0 |
| register_file | `check` 118회 × 읽기 포트 2개 (step 60회, posedge 전 58 + 후 60) | `[TB] PASS`, errors=0 |

- random 횟수는 50회로, 모든 입력 조합을 다 확인한 것은 아니다

## Key Learning
```systemverilog
else if (en) q <= d;                          // 유지는 MUX가 아니라 CE로 합성된다

q <= {q[WIDTH-2:0], sin};      // 시프트 = concat

logic [WIDTH-1:0] mem [DEPTH];                // 저장 공간은 포트가 아니라 내부 배열
mem <= '{default: '0};                        // 배열 전체 리셋
else if (we && (waddr != 0)) mem[waddr] <= wdata;  // x0은 쓰기에서 막는다
assign rdata1 = mem[raddr1];                  // 조합 읽기 = 주소로 고르는 MUX
```
- register file은 새로운 회로가 아니라 지금까지 만든 것(디코더, `register`의 `en`, MUX)의 조합이다
- posedge 뒤에만 확인하면 "읽기가 한 사이클 늦는 설계"나 "쓰기가 posedge 전에 새는 설계"를 못 잡는다. posedge 전 확인을 추가해야 같은 사이클 읽기/쓰기 동작이 고정된다
- 비동기 리셋은 TB 기대값 모델보다 먼저 반영되므로, 그 구간의 비교는 따로 처리해야 한다
