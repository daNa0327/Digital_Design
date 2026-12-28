# N-bit Adder-Subtractor with Overflow Flag

04_Adder의 Ripple Carry Adder(`rc_adder`)를 재사용해 `sub` 신호 하나로 덧셈과 뺄셈을 전환하는 가감산기를 작성하고, unsigned 플래그(`cout`)와 signed 플래그(`ovf`)까지 exhaustive self-checking testbench로 검증했습니다.

## Overview
- 목적: 2의 보수 뺄셈(`a - b = a + ~b + 1`), 가산기의 `cin`으로 `+1` 처리, 다른 모듈 재사용, 뺄셈에서 `cout`의 의미(borrow의 반대), signed overflow 감지 실습
- 시뮬레이터: Vivado 2024.2 xsim
- 결과: `[TB] PASS` (입력 512가지, 출력 3개 비교)

## Spec
**Adder-Subtractor** (`addsub`)

| 포트 | 방향 | 폭 | 설명 |
|---|---|---|---|
| `a` | input | `WIDTH` | 피연산자 |
| `b` | input | `WIDTH` | 피연산자 |
| `sub` | input | 1 | 0: `a + b`, 1: `a - b` |
| `result` | output | `WIDTH` | 결과의 아래 `WIDTH`비트 |
| `cout` | output | 1 | unsigned 플래그. 덧셈: 1이면 넘침(carry). 뺄셈: 1이면 빌림 없음(`a >= b`), 0이면 borrow |
| `ovf` | output | 1 | signed 플래그. signed(2의 보수) 결과가 -8~7 범위를 벗어나면 1 |

| 파라미터 | 기본값 | 설명 |
|---|---|---|
| `WIDTH` | 4 | 입력 폭 |

구현
- `b_in = sub ? ~b : b`: 뺄셈일 때만 `b`를 반전
- `rc_adder`에 `b_in`과 `cin = sub`를 넣음: 뺄셈의 `+1`을 별도 회로 없이 `cin`으로 처리
- `ovf = (a[WIDTH-1] == b_in[WIDTH-1]) & (result[WIDTH-1] != a[WIDTH-1])`: 실제로 더해지는 두 값(`a`, `b_in`)의 부호가 같은데 결과의 부호가 다르면 overflow. `b_in` 기준이라 덧셈 규칙 하나로 뺄셈까지 처리된다

## Schematic
![schematic](docs/schematic.png)

- `RTL_INV`(`~b`)와 `RTL_MUX`(`S = sub`)가 `b_in`을 만들고, 재사용한 `rc_adder`(`rca`) 블록의 `b`로 들어간다
- `sub`는 MUX 선택 신호와 `rca`의 `cin`에 함께 연결된다. `+1`을 위한 가산기가 따로 없다
- `ovf`는 `RTL_EQ`(`a`와 `b_in`의 부호 비교) + `RTL_NEQ`(`result`와 `a`의 부호 비교) → `RTL_AND`
- 래치 없음

## File Structure
```text
05_AddSub/
├── rtl/
│   ├── AddSub.sv                  # module addsub
│   ├── RC_Adder.sv                # module rc_adder (04_Adder와 동일)
│   └── Full_Adder.sv              # module full_adder (04_Adder와 동일)
├── tb/
│   └── tb_AddSSub.sv              # module tb_addsub (self-checking)
├── docs/
│   ├── schematic.png
│   └── waveform.png
└── README.md
```

## Testbench
| 구성 | 역할 |
|---|---|
| `dut` | `addsub` 하나, `.*` 연결 |
| `ia`, `ib`, `tmp` (`int`) | unsigned 기대값. `tmp = sub ? ia - ib : ia + ib` |
| `exp_result` | `tmp[WIDTH-1:0]`. 뺄셈 결과가 음수여도 아래 4비트가 2의 보수 결과와 같다 (예: 0 - 1 = -1 → `1111`) |
| `exp_cout` | 뺄셈: `ia >= ib`, 덧셈: `ia + ib >= 2**WIDTH` |
| `sa`, `sb`, `stmp` (`int`) | signed 기대값. `$signed()`로 부호 확장해 계산 |
| `exp_ovf` | `stmp`가 signed 범위(`-(2**(WIDTH-1))` ~ `2**(WIDTH-1) - 1`)를 벗어나면 1. RTL의 부호 비교와 다른 방식 |
| `check()` | `result`, `cout`, `ovf`를 `!==`로 각각 비교 |
| `errors` (`int`) | 실패마다 +1, 마지막에 PASS/FAIL 판정 |

실패 로그: `CHECK_FAIL t=.. mode=ADD|SUB sig=result|cout|ovf a=.. b=.. exp=.. got=..` (`ovf` 줄은 signed 값 `sa`, `sb`)

시나리오: `a` × `b` × `sub` 전부(exhaustive, 16 × 16 × 2 = 512가지). 입력마다 `#1` 뒤 `check()`

## Waveform
![waveform](docs/waveform.png)

- `a`가 커질수록 `cout = 1` 구간이 늘어난다. 덧셈은 넘치기 쉬워지고, 뺄셈은 빌릴 일이 줄어들기 때문
- 마지막 값 `a=15`, `b=15`, `sub=1` → `result=0`, `cout=1`(빌림 없음), `ovf=0`(signed로 -1 - (-1) = 0)
- `errors`는 전 구간 0

## Verification Result
| 항목 | 값 | 결과 (xsim) |
|---|---|---|
| 입력 조합 | 512 (exhaustive) | |
| 비교 출력 | `result`, `cout`, `ovf` | `[TB] PASS`, errors=0 |

## Key Learning
```systemverilog
a - b == a + ~b + 1          // 2의 보수 뺄셈. +1은 가산기의 cin으로

assign b_in = sub ? ~b : b;  // sub = 1일 때만 b를 반전
rc_adder #(.WIDTH(WIDTH)) rca (.b(b_in), .cin(sub), .sum(result), .*);
// .*와 이름 연결을 섞어 쓰면 이름으로 쓴 포트가 우선

// 뺄셈에서 cout = 1은 "빌림 없음"(a >= b), borrow = ~cout
// cout은 unsigned 플래그, ovf는 signed 플래그 — 같은 비트 결과를 다르게 해석한 것
```
- overflow는 "실제로 더해지는 두 값의 부호가 같은데 결과의 부호가 다를 때" 생긴다. `b_in`을 기준으로 보면 덧셈과 뺄셈을 식 하나로 처리할 수 있다
- TB의 `ovf` 기대값은 RTL처럼 부호 비트를 보지 않고, `int`로 계산한 결과가 signed 범위를 벗어났는지로 판정한다
