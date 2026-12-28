# Comparator (unsigned / signed)

`SIGNED` 파라미터로 unsigned 비교와 signed(2의 보수) 비교를 고르는 비교기를 작성하고, 두 모드의 DUT에 같은 입력을 넣는 exhaustive self-checking testbench로 검증했습니다.

## Overview
- 목적: `logic signed` / `$signed()`로 같은 비트를 다르게 해석하기, signed·unsigned를 섞을 때 식 전체가 unsigned가 되는 규칙, `parameter bit`로 모드 선택, TB의 `int` 기대값과 `$onehot` 성질 검사 실습
- 시뮬레이터: Vivado 2024.2 xsim
- 결과: `[TB] PASS` (입력 256가지 × DUT 2개 = check 512회)

## Spec
**Comparator** (`comparator`)

| 포트 | 방향 | 폭 | 설명 |
|---|---|---|---|
| `a` | input | `WIDTH` | 비교할 값 (unsigned로 선언, 해석은 `SIGNED`가 정함) |
| `b` | input | `WIDTH` | 비교할 값 |
| `gt` | output | 1 | `a > b` |
| `eq` | output | 1 | `a == b` |
| `lt` | output | 1 | `a < b` |

| 파라미터 | 기본값 | 설명 |
|---|---|---|
| `WIDTH` | 4 | 입력 폭 |
| `SIGNED` | 0 | 0: unsigned 비교 (0~15), 1: signed 비교 (-8~7) |

`gt`, `eq`, `lt`는 항상 정확히 하나만 1이다.

## Schematic
![schematic](docs/schematic.png)

- `RTL_EQ`, `RTL_GT`, `RTL_LT` 비교기 3개로 elaborate됨. 래치 없음
- `if (SIGNED)`의 두 갈래를 고르는 `RTL_MUX`가 없다. `SIGNED`는 elaboration 때 정해지는 상수라 한쪽 갈래만 남는다
- RTL 파일을 top으로 elaborate한 그림이라 기본값 `SIGNED = 0`(unsigned)으로 추정. RTL 단계의 비교기 기호는 signed/unsigned가 같게 그려져서 그림만으로는 모드를 구별할 수 없다

## File Structure
```text
03_Comparator/
├── rtl/
│   └── Comparator.sv              # module comparator
├── tb/
│   └── tb_Comparator.sv           # module tb_comparator (self-checking)
├── docs/
│   ├── schematic.png
│   └── waveform.png
└── README.md
```

## Testbench
| 구성 | 역할 |
|---|---|
| `dut_u`, `dut_s` | `SIGNED(0)`, `SIGNED(1)` 인스턴스 두 개. 같은 `a`, `b`를 공유하고 출력은 `_u`, `_s`로 분리 (`.*` 대신 이름 연결) |
| `check(signed_mode, gt_, eq_, lt_)` | 모드와 DUT 출력을 인자로 받아 두 DUT를 같은 task로 검사 |
| `ia`, `ib` (`int`) | 기대값 계산용. signed 모드는 `$signed(a)`(부호 확장), unsigned 모드는 `a`(제로 확장)를 대입해 32비트 정수끼리 비교. RTL의 4비트 비교와 다른 방식 |
| 기대값 비교 | `gt_`/`eq_`/`lt_`를 `ia > ib`, `ia == ib`, `ia < ib`와 `!==`로 비교 |
| 성질 검사 | `$onehot({gt_, eq_, lt_})`: 기대값과 상관없이 셋 중 정확히 하나만 1인지 확인 |
| `errors` (`int`) | 실패마다 +1, 마지막에 PASS/FAIL 판정 |

실패 로그: `CHECK_FAIL t=.. mode=SIGNED|UNSIGNED sig=gt|eq|lt|onehot a=.. b=.. exp=.. got=..` (`a`, `b`는 해당 모드로 해석한 `ia`, `ib`)

시나리오: `a` × `b` 전부(exhaustive, 16 × 16 = 256가지). 입력마다 `#1` 뒤 두 DUT를 각각 `check()`

## Waveform
![waveform](docs/waveform.png)

- 16 ns마다 `a`가 0→15, 그 안에서 `b`가 0→15를 한 바퀴 돈다
- unsigned(`_u`): `a`가 커질수록 `gt_u` 폭이 넓어지고 `lt_u` 폭이 좁아지는 계단 모양
- signed(`_s`): `a=0~7` 구간은 뒤쪽 절반(`b=8~15`, 즉 -8~-1)이 `gt_s`, `a=8~15`(-8~-1) 구간은 앞쪽 절반(`b=0~7`)이 `lt_s`
- 241 ns (`a=4'b1111`, `b=4'b0001`): unsigned는 15 > 1로 `gt_u=1`, signed는 -1 < 1로 `lt_s=1`. 같은 비트인데 결과가 반대
- `eq_u`와 `eq_s`는 전 구간에서 같다

## Verification Result
| 항목 | 값 | 결과 (xsim) |
|---|---|---|
| 입력 조합 | 256 (exhaustive) | |
| check 호출 | 512 (DUT 2개) | `[TB] PASS`, errors=0 |

## Key Learning
```systemverilog
logic        [3:0] u = 4'b1111;   // unsigned: 15
logic signed [3:0] s = 4'b1111;   // signed:   -1 (비트는 같고 해석만 다르다)

gt = $signed(a) > $signed(b);     // $signed()는 양쪽 모두에 붙인다
// 하나라도 unsigned면 식 전체가 unsigned로 계산된다 (a > 4'd0, a[3:0], {a}도 unsigned)

ia = $signed(a);   // 오른쪽이 signed → 부호 확장 (1111 → -1)
ia = a;            // 오른쪽이 unsigned → 제로 확장 (1111 → 15)
// ia = mode ? $signed(a) : a;  ← a가 unsigned라 식 전체가 unsigned, 부호 확장이 사라진다

if (!$onehot({gt, eq, lt}))       // 기대값 비교가 아닌 성질(property) 검사
```

- TB 기대값을 `int`에 담으면 해석 문제가 정수 값으로 바뀌어 평범한 수학 비교가 된다. 단, `int`는 32비트 signed라 `WIDTH = 32`의 unsigned 값은 담지 못한다 (`longint` 필요)
