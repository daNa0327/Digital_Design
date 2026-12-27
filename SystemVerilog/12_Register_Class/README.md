# Register File — Class-based Testbench

`11_Register_IF`의 `step` task 하나가 하던 입력 생성, 구동, 비교를 역할별 class로 나눴습니다. UVM 없이 generator → driver → monitor → scoreboard 구조를 직접 만들었고, RTL과 `rf_if`는 수정하지 않고 재사용했습니다.

## Overview
- 목적: `class`, `rand` / `constraint`, `mailbox`, `virtual interface`, `covergroup`으로 UVM과 같은 구조의 TB 만들기
- 시뮬레이터: Vivado 2024.2 xsim (프로젝트 모드, Behavioral Simulation)
- 결과: random 50회, `errors = 0`, `checks = 51`, `we` × `waddr` coverage 100% / 버그 주입으로 scoreboard의 검출과, PASS만으로는 놓치는 경우를 확인

## Spec
```text
generator ─mb1→ driver ─rf_if→ DUT ─rf_if→ monitor ─mb2→ scoreboard
```

| class | 역할 | UVM에서 |
|---|---|---|
| `rf_txn` | 동작 하나(`we`, 주소, 데이터)와 읽은 결과를 담는다 | `uvm_sequence_item` |
| `rf_gen` | 랜덤 `rf_txn`을 만들어 `mb1`에 넣는다 | `uvm_sequence` + `uvm_sequencer` |
| `rf_drv` | `mb1`에서 꺼내 `rf_if` 신호로 DUT에 넣는다 | `uvm_driver` |
| `rf_mon` | 매 클럭 신호를 관찰해 `mb2`에 넣는다 | `uvm_monitor` |
| `rf_scb` | `mb2`에서 꺼내 `ref_mem`과 비교하고 coverage를 센다 | `uvm_scoreboard` |

**랜덤 조건:** `we`는 1이 70%, 0이 30%. 주소와 데이터는 제약 없음 (x0 쓰기도 시험하기 위해 `waddr != 0` 제약을 넣지 않음)

**Coverage:** `we`(2칸), `waddr`(4칸), 둘의 cross(8칸)

## File Structure
```text
12_Register_Class/
├── tb/
│   ├── rf_pkg.sv                  # package rf_pkg (class 5개)
│   ├── tb_Register_CLASS.sv       # top: 연결, 리셋, 실행, 결과 출력
│   └── tb_rf_txn.sv               # rf_txn 랜덤 값 확인용
├── docs/
│   ├── waveform.png               # 정상
│   ├── waveform_bugA.png
│   └── waveform_bugB.png
└── README.md

# 재사용 (복사하지 않음)
07_Register/rtl/Register_file.sv   # DUT
11_Register_IF/if/Register_IF.sv   # interface rf_if
```

## Testbench
| 순서 | 동작 |
|---|---|
| 1 | mailbox 2개와 class 4개를 만들고 연결 |
| 2 | 리셋: `rst_n`, `we`, `raddr1/2`를 0으로 넣고 2클럭 대기 |
| 3 | driver, monitor, scoreboard를 `fork ... join_none`으로 동시에 실행 |
| 4 | generator가 `rf_txn` 50개를 생성, 52클럭 대기 |
| 5 | `errors == 0`이고 `checks > 0`일 때만 PASS, coverage 출력 |

- monitor는 driver가 넣은 값을 받지 않고 실제 신호를 다시 읽는다. driver의 실수도 드러나게 하기 위해서다
- `rdata`는 `vif.cb`로 읽은 posedge 직전 값(옛 값)이다. 그래서 scoreboard는 **비교한 뒤에** `ref_mem`을 갱신한다
- `checks`를 세어, 한 번도 비교하지 않고 `errors = 0`으로 통과하는 경우를 막는다

## Waveform
![waveform](docs/waveform.png)

- 입력은 27 ns부터 매 클럭 하나씩, posedge 2 ns 뒤에 바뀐다
- 27 ns: 주소 1에 `a8`을 쓰면서 `raddr2`로 같은 주소를 읽는다 → `rdata2`는 35 ns posedge 전까지 `00`, 후에 `a8`
- 37, 47 ns: 주소 0에 `c8`, `d0` 쓰기 → `mem[0]`은 끝까지 `00` (x0 쓰기 무시)
- `we = 0`인 클럭에는 `mem`이 바뀌지 않는다 (예: 57 ns, 주소 2, `fd`)

## Verification Result
**정상 RTL**
```text
[TB] PASS: errors=0 checks=51
[TB] coverage=100.00% we_x_waddr=100.00%
```

| 항목 | 결과 (xsim) |
|---|---|
| 비교 | 51회 × 읽기 포트 2개, `errors = 0` |
| `we` × `waddr` 조합 | 8칸 중 8칸 |

- 51회 = random 50회 + 리셋 직후 첫 입력이 들어가기 전의 빈 클럭 1회
- coverage 100%는 `we`와 `waddr`의 조합에 대한 것이다. 읽기 주소와 데이터 값, 같은 주소 동시 읽기·쓰기는 coverage로 세지 않았다
- 비교하는 것은 posedge 직전의 옛 값뿐이다. 11의 posedge 직후 새 값 검사는 넣지 않았다

**버그 주입** (07 RTL과 `rf_txn`을 잠시 수정 → 확인 후 원복)

| 실험 | 수정 | 결과 | `we` × `waddr` |
|---|---|---|---|
| A | RTL: `if (we && (waddr != 0))` → `if (we)` (x0에도 쓰기) | **FAIL**, `errors = 30` | 100% |
| B | A의 버그를 둔 채 `constraint c_addr { waddr != 0; }` 추가 | **PASS**, `errors = 0` | 87.5% |

```text
# A: 첫 FAIL
CHECK_FAIL t=55000 sig=rdata2 raddr=00 we=1 exp=00000000 got=11001000
```

![bug A](docs/waveform_bugA.png)

- A: 45 ns에 `mem[0]`이 `c8`이 되고, 다음 클럭에 `raddr2 = 0`으로 읽어 55 ns에 검출. FAIL 30건은 모두 주소 0을 읽을 때 났다

![bug B](docs/waveform_bugB.png)

- B: 버그는 그대로지만 주소 0에 쓰는 동작이 나오지 않아 `mem[0]`이 끝까지 `00`이고 PASS가 된다
- B에서 빈 칸은 `we = 1`, `waddr = 0` 하나로, 버그가 숨은 경우와 같다. 결과는 PASS여도 coverage가 시험하지 않은 곳을 알려 준다
- 제약으로 막은 `waddr = 0`인데 `we = 0` 쪽 칸은 채워졌다. 첫 입력 전 빈 클럭의 `waddr` X가 `bit` 필드에 담기면서 0으로 세어졌기 때문이다. coverage가 실제보다 한 칸 높게 나온 것이다

**만들면서 고친 문제**

| 증상 | 원인 | 수정 |
|---|---|---|
| 정상 DUT인데 25 ns에 FAIL 2건 | 첫 입력 전 `raddr`가 X | 리셋할 때 `raddr1/2`도 0으로 |
| TB만 고치고 다시 실행하면 `'rf_txn' is not declared` | 바뀐 파일만 다시 컴파일되어 밖에 둔 class가 안 보임 | class를 `package`에 넣고 `import` |
| covergroup을 넣자 xsim이 `Unsupported construct`로 종료 | covergroup이 있는 class의 `new`에서 `ref_mem = '{default: '0}` 대입 (xsim 2024.2) | 선언할 때 초기화 |

## Key Learning
```systemverilog
bus.cb.rst_n <= 0;
repeat (2) @(bus.cb);      // 1클럭이면 0과 1이 같은 시각에 나가 리셋이 걸리지 않는다
bus.cb.rst_n <= 1;
```
- mailbox에는 객체의 복사본이 아니라 핸들이 들어간다. 보낼 때마다 `new()`로 새 객체를 만들어야 앞에 보낸 값이 바뀌지 않는다
- class 안에는 interface를 만들 수 없어 `virtual interface` 핸들로 받는다. clocking의 output은 `cb`로 읽을 수 없어 monitor는 `vif.we`처럼 직접 읽는다
- generator는 0 ns에 끝난다. 기다리지 않고 `$finish`하면 driver가 신호를 넣기 전에 시뮬레이션이 끝난다
- scoreboard는 값이 맞는지, coverage는 무엇을 시험했는지 알려 준다. 둘 다 봐야 PASS를 믿을 수 있다
