# N-bit Adder (Behavioral & Ripple Carry)

같은 N비트 가산기를 `+` 한 줄짜리 동작 수준 설계(`adder_beh`)와, `generate for`로 Full Adder를 이어 붙인 구조 수준 설계(`rc_adder`)로 각각 작성하고, 두 설계에 같은 입력을 넣는 exhaustive self-checking testbench로 비교 검증했습니다.

## Overview
- 목적: 폭 규칙(결과 폭은 피연산자와 왼쪽 중 큰 쪽)과 왼쪽 연결 `{cout, sum}`, `generate for` + `genvar`로 모듈 인스턴스 반복, 이름 붙은 generate 블록, 두 구현 비교 TB 실습
- 시뮬레이터: Vivado 2024.2 xsim
- 결과: `[TB] PASS` (입력 512가지 × DUT 2개 = check 1024회)

## Spec
세 모듈 모두 같은 인터페이스를 가진다 (`full_adder`는 1비트).

| 포트 | 방향 | 폭 | 설명 |
|---|---|---|---|
| `a` | input | `WIDTH` | 더할 수 |
| `b` | input | `WIDTH` | 더할 수 |
| `cin` | input | 1 | 아래에서 들어오는 carry |
| `sum` | output | `WIDTH` | 합의 아래 `WIDTH`비트 |
| `cout` | output | 1 | 위로 넘치는 carry |

`{cout, sum} = a + b + cin`

| 모듈 | 구현 |
|---|---|
| `full_adder` | 1비트. `sum = a ^ b ^ cin`, `cout = ((a ^ b) & cin) \| (a & b)` |
| `adder_beh #(WIDTH)` | `{cout, sum} = a + b + cin;` 한 줄 |
| `rc_adder #(WIDTH)` | `full_adder`를 `WIDTH`개 인스턴스하고 carry 사슬 `c[WIDTH:0]`으로 연결 |

| 파라미터 | 기본값 | 설명 |
|---|---|---|
| `WIDTH` | 4 | 입력 폭 |

## Schematic
**Ripple Carry Adder** (`rc_adder`)

![schematic](docs/schematic.png)

- `generate for`가 `full_adder`를 4개 만들고, 블록 이름대로 `gen_fa[0].u_fa`~`gen_fa[3].u_fa`로 표시됨
- `cin` → FA0 `cin`, FA*i* `cout` → FA*i+1* `cin`, FA3 `cout` → `cout`으로 carry가 이웃끼리 이어진다 (`c[i] → c[i+1]`)
- 앞의 모듈들은 `RTL_MUX`, `RTL_GT` 같은 기본 셀로 나왔지만, 이번에는 직접 만든 모듈의 인스턴스가 블록으로 나온다

## File Structure
```text
04_Adder/
├── rtl/
│   ├── Full_Adder.sv              # module full_adder (1-bit)
│   ├── Adder_beh.sv               # module adder_beh (behavioral)
│   └── RC_Adder.sv                # module rc_adder (structural, generate for)
├── tb/
│   └── tb_RC_Adder.sv             # module tb_rc_adder (self-checking, BEH vs RCA)
├── docs/
│   ├── schematic.png
│   └── waveform.png
└── README.md
```

## Testbench
| 구성 | 역할 |
|---|---|
| `dut_beh`, `dut_rca` | 같은 `a`, `b`, `cin`을 공유. 입력은 `.*`, 출력은 `.sum(sum_beh)`처럼 이름으로 연결해 DUT마다 분리 |
| `check(name, sum_, cout_)` | DUT 이름(`string`)과 출력을 인자로 받아 두 DUT를 같은 task로 검사 |
| `exp` (`int`) | `a + b + cin`. 왼쪽이 32비트라 carry가 잘리지 않는다. RTL의 비트 단위 계산과 다른 방식 |
| 비교 | `{cout_, sum_} !== exp`: 출력 두 개를 5비트 값 하나로 묶어 한 번에 비교 |
| `errors` (`int`) | 실패마다 +1, 마지막에 PASS/FAIL 판정 |

실패 로그: `CHECK_FAIL t=.. dut=BEH|RCA a=.. b=.. cin=.. exp=.. got=..`

시나리오: `a` × `b` × `cin` 전부(exhaustive, 16 × 16 × 2 = 512가지). 입력마다 `#1` 뒤 두 DUT를 각각 `check()`

## Waveform
![waveform](docs/waveform.png)

- `cout_beh` ↔ `cout_rca`, `sum_beh[3:0]` ↔ `sum_rca[3:0]`이 전 구간에서 같은 모양
- 첫 `cout` 펄스(약 31 ns)는 `a=0`, `b=15`, `cin=1` → 16. `a`가 커질수록 넘치는 `b`의 범위가 넓어져 `cout` 폭이 넓어진다
- 마지막 값 `a=15`, `b=15`, `cin=1` → `sum=f`, `cout=1` (31, 4비트 가산기의 최댓값)

## Verification Result
| 항목 | 값 | 결과 (xsim) |
|---|---|---|
| 입력 조합 | 512 (exhaustive) | |
| check 호출 | 1024 (DUT 2개) | `[TB] PASS`, errors=0 |

## Key Learning
```systemverilog
{cout, sum} = a + b + cin;   // 왼쪽 연결이 WIDTH+1비트 → 맨 위 비트가 cout

logic [WIDTH:0] c;           // full_adder는 WIDTH개, carry 선은 WIDTH+1개 (cin 포함)
for (genvar i = 0; i < WIDTH; i++) begin : gen_fa   // 루프는 full_adder 개수만큼
    full_adder u_fa (.a(a[i]), .b(b[i]), .cin(c[i]), .sum(sum[i]), .cout(c[i+1]));
end
```
- `always_comb` 안의 `for`는 대입문을 반복하고, 모듈 본문의 `for`(generate)는 인스턴스를 반복한다. 모듈 인스턴스는 `always` 안에 둘 수 없다
- 비트 연산자(`^`, `&`)는 비트마다 따로 계산해서 옆 비트로 carry를 넘기지 않는다. 그래서 `full_adder`는 1비트로 두고, carry 사슬은 `rc_adder`의 연결로 만든다
