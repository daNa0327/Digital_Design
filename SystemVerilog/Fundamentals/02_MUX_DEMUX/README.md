# N:1 MUX & 1:N DEMUX

데이터 폭(`WIDTH`)과 입력·출력 개수(`N`)를 파라미터로 받는 MUX와 DEMUX를 unpacked 배열 포트로 작성하고, 선택 신호는 전부, 데이터는 무작위로 넣는 self-checking testbench로 검증했습니다.

## Overview
- 목적: unpacked 배열 포트, `$clog2`로 선택 신호 폭 계산, `case` 없이 배열 인덱스로 고르기, 배열 전체 기본값 대입(`'{default: '0}`), TB의 `$urandom` / `$urandom_range` 실습
- 시뮬레이터: Vivado 2024.2 xsim
- 결과: MUX `[TB] PASS` (40회), DEMUX `[TB] PASS` (40회, 출력 비교 160회)

## Spec
**N:1 MUX** (`mux_nx1`)

| 포트 | 방향 | 폭 | 설명 |
|---|---|---|---|
| `in` | input | `WIDTH` × `N` (unpacked 배열) | 후보 데이터 N개 |
| `sel` | input | `$clog2(N)` | 몇 번째 입력을 고를지 |
| `out` | output | `WIDTH` | `in[sel]` |

**1:N DEMUX** (`demux_1xn`)

| 포트 | 방향 | 폭 | 설명 |
|---|---|---|---|
| `in` | input | `WIDTH` | 보낼 데이터 |
| `sel` | input | `$clog2(N)` | 몇 번째 출력으로 보낼지 |
| `out` | output | `WIDTH` × `N` (unpacked 배열) | `out[sel] = in`, 나머지 출력은 0 |

| 파라미터 | 기본값 | 설명 |
|---|---|---|
| `WIDTH` | 8 | 데이터 폭 |
| `N` | 4 | MUX 입력 개수 / DEMUX 출력 개수 |

## Schematic
**MUX**

![mux_schematic](docs/mux_schematic.png)

- `out = in[sel]` 한 줄이 4:1 `RTL_MUX` 하나(8비트, `S[1:0]`)로 elaborate됨. 래치 없음
- `N`을 바꾸면 같은 코드가 N:1 MUX 하나로 바뀐다

**DEMUX**

![demux_schematic](docs/demux_schematic.png)

- 출력마다 2:1 `RTL_MUX`가 하나씩, 총 4개. 각 MUX는 `S`가 자기 번호(`2'b00`~`2'b11`)일 때 `in`을, 그 외(`default`)에는 0(접지)을 고른다
- `sel` 비교는 별도 비교기 셀 없이 MUX의 선택 조건으로 표현됨
- 셀 이름 `out_reg[i]_i`의 `reg`는 `always` 블록에서 대입한 변수에 Vivado가 붙인 이름일 뿐이고, `RTL_REG`/`RTL_LATCH` 셀은 없다

## File Structure
```text
02_MUX_DEMUX/
├── rtl/
│   ├── MUX.sv                     # module mux_nx1
│   └── DEMUX.sv                   # module demux_1xn
├── tb/
│   ├── tb_MUX.sv                  # module tb_mux_nx1 (self-checking)
│   └── tb_DEMUX.sv                # module tb_demux_1xn (self-checking)
├── docs/
│   ├── mux_schematic.png
│   ├── mux_waveform.png
│   ├── demux_schematic.png
│   └── demux_waveform.png
└── README.md
```

## Testbench
| 구성 | 역할 |
|---|---|
| `exp_out()` (MUX) | 기대값 함수. `for`로 `k == sel`인 원소를 찾아 `in[k]`를 `return` (RTL은 `in[sel]`로 바로 인덱싱) |
| `exp_out(i)` (DEMUX) | 출력 번호 `i`의 기대값. `(i == sel) ? in : '0` (RTL은 전체를 0으로 채운 뒤 `out[sel]`만 덮어쓰기) |
| `errors` (`int`) | 기대값과 다를 때마다 +1, 마지막에 PASS/FAIL 판정 |
| `check()` (MUX) | `out`과 기대값을 `!==`로 비교, 실패 시 `CHECK_FAIL t=.. sig=out sel=.. exp=.. got=..` 출력 |
| `check()` (DEMUX) | `out[0]`~`out[N-1]`을 루프로 **전부** 비교. 선택된 출력뿐 아니라 나머지가 0인지도 확인. 실패 시 `sig=out[i]` 출력 |

시나리오: `sel`은 0~N-1 전부(exhaustive), 데이터는 무작위. 입력마다 `#1` 뒤 `check()`
- MUX: `sel` 4개 × 10회. 매회 `in[0]`~`in[3]`을 모두 `$urandom`으로 바꿈 → 40회
- DEMUX: `sel` 4개 × (무작위 9회 + `in = '0` 1회) → 40회, 출력 비교 160회
  - 무작위 값은 `$urandom_range(1, 2**WIDTH - 1)`. `in`이 우연히 0이면 잘못된 출력으로 보내도 모든 출력이 0이라 버그가 숨기 때문
  - 대신 0을 뺀 만큼 `in = '0` 경계값을 `sel`마다 따로 1회 넣음

## Waveform
**MUX**

![mux_waveform](docs/mux_waveform.png)

- 10 ns마다 `sel`이 0→1→2→3으로 바뀌고, `out`이 해당 `in[sel]`을 따라감 (예: 0 ns `in[0]=cf`→`out=cf`, 10 ns `in[1]=c8`→`out=c8`)
- 선택되지 않은 입력이 매번 바뀌어도 `out`에 영향 없음

**DEMUX**

![demux_waveform](docs/demux_waveform.png)

- `sel=0` 구간에는 `out[0]`만 `in`을 따라가고 `out[1]`~`out[3]`은 00. `sel`이 바뀌면 `in`을 따라가는 출력이 `out[1]`→`out[2]`→`out[3]`으로 옮겨 감
- 각 구간 마지막 1 ns(`in=00`)에는 선택된 출력도 00

## Verification Result
| 모듈 | 검사 횟수 | 결과 (xsim) |
|---|---|---|
| MUX | 40 | `[TB] PASS`, errors=0 |
| DEMUX | 40 (출력 비교 160) | `[TB] PASS`, errors=0 |

## Key Learning
```systemverilog
input logic [WIDTH-1:0] in [N]
// 이름 앞 [WIDTH-1:0]: packed, 원소 하나의 폭
// 이름 뒤 [N]: unpacked, 원소 개수 ([0:N-1]과 같음)

input logic [$clog2(N)-1:0] sel
// N개 중 하나를 고르는 데 필요한 비트 수 (N=4 → 2비트, N=8 → 3비트)

out = '{default: '0};   // unpacked 배열은 '0을 바로 대입할 수 없다
out[sel] = in;          // 기본값을 먼저 넣고 하나만 덮어쓴다 → 래치 없음
```
- 같은 DEMUX를 `for (int i = 0; i < N; i++) out[i] = (i == sel) ? in : '0;`로도 쓸 수 있다.
- `N`이 2의 거듭제곱이 아니면(예: N=5) `sel`이 범위 밖 값(5~7)을 가질 수 있다. 이때 `in[sel]`은 원소 타입의 기본값, 즉 `logic`이면 X를 돌려준다
- TB의 무작위 데이터에서 0처럼 버그를 가리는 값은 빼고, 그 값은 경계값으로 따로 검사한다
