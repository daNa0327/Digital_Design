# 2:4 Decoder & 4:2 Priority Encoder

`unique case`와 `priority casez`로 조합회로를 작성하고, 모든 입력 조합을 넣는 self-checking testbench로 검증했습니다.

## Overview
- 목적: 조건 분기의 의도를 도구에 알려 주는 `unique case` / `priority case` / `casez`와, 기본값을 먼저 대입해 래치를 막는 `always_comb` 패턴을 실습
- 시뮬레이터: Vivado 2024.2 xsim
- 결과: Decoder `[TB] PASS` (8/8), Priority Encoder `[TB] PASS` (32/32)

## Spec
**2:4 Decoder** (`decoder_2x4`)

| 포트 | 방향 | 폭 | 설명 |
|---|---|---|---|
| `en` | input | 1 | 1일 때만 출력, 0이면 `out=0` |
| `in` | input | 2 | 선택 입력 |
| `out` | output | 4 | one-hot 출력. `out[i]`는 `in == i`일 때 1 |

**4:2 Priority Encoder** (`priority_encoder_4x2`)

| 포트 | 방향 | 폭 | 설명 |
|---|---|---|---|
| `en` | input | 1 | 1일 때만 출력, 0이면 `out=0`, `valid=0` |
| `in` | input | 4 | 요청 입력 |
| `out` | output | 2 | 1인 비트 중 가장 높은 비트의 위치 (`in[3]` 우선) |
| `valid` | output | 1 | `en=1`이고 `in` 중 하나라도 1이면 1. `in=0000`과 `in=0001`(둘 다 `out=00`)을 구분 |

## Schematic
**Decoder**

![decoder_schematic](docs/decoder_schematic.png)

- `unique case`가 4:1 MUX(`out_i`)로, `out = '0;` + `if (en)`이 2:1 MUX(`out_i__0`)로 elaborate됨. 래치 없음

**Priority Encoder**

![encoder_schematic](docs/encoder_schematic.png)

- `priority casez`가 우선순위 MUX 사슬이 아니라 `RTL_ROM`(16개 입력 → 2비트 출력 진리표)으로 elaborate됨. `priority`는 동작(먼저 맞는 항목이 이김)을 정할 뿐 하드웨어 구조를 정하지 않는다
- `valid`는 `RTL_REDUCTION_OR`(`|in`)와 `RTL_AND`(`en &`)

## File Structure
```text
01_Encoder_Decoder/
├── rtl/
│   ├── Decoder.sv                 # module decoder_2x4
│   └── Priority_Encoder.sv        # module priority_encoder_4x2
├── tb/
│   ├── tb_Decoder.sv              # module tb_decoder_2x4 (self-checking)
│   └── tb_Priority_Encoder.sv     # module tb_priority_encoder_4x2 (self-checking)
├── docs/
│   ├── decoder_schematic.png
│   ├── decoder_waveform.png
│   ├── encoder_schematic.png
│   └── encoder_waveform.png
└── README.md
```

## Testbench
| 구성 | 역할 |
|---|---|
| `exp(en_, in_)` (Decoder) | 기대값 함수. RTL의 `case`와 다른 방식인 시프트로 계산: `en_ ? (4'b0001 << in_) : 4'b0000` |
| `exp_out(en_, in_)` (Encoder) | 기대값 함수. `for`로 3번 비트부터 내려가며 처음 1인 위치를 `return` (RTL은 `casez`) |
| `exp_valid(en_, in_)` (Encoder) | 기대값 함수. `in_ != '0`으로 계산 (RTL은 `\|in`) |
| `errors` (`int`) | 기대값과 다를 때마다 +1, 마지막에 PASS/FAIL 판정 |
| `check()` | 출력과 기대값을 `!==`로 비교, 실패 시 `CHECK_FAIL t=.. sig=.. in=.. exp=.. got=..` 출력 |

시나리오: 이중 `for` 루프로 `en` × `in`의 모든 조합을 넣고(exhaustive), 입력마다 `#1` 뒤 `check()`
- Decoder: 2 × 4 = 8가지
- Priority Encoder: 2 × 16 = 32가지

## Waveform
**Decoder**

![decoder_waveform](docs/decoder_waveform.png)

- 0~4 ns `en=0`: `in`이 바뀌어도 `out=0000`
- 4~8 ns `en=1`: `in` 00→11에 따라 `out` `0001`→`0010`→`0100`→`1000`

**Priority Encoder**

![encoder_waveform](docs/encoder_waveform.png)

- 0~16 ns `en=0`: `out=00`, `valid=0`
- 16 ns `in=0000` → `out=00`, `valid=0` / 17 ns `in=0001` → `out=00`, `valid=1`: `out`이 같아도 `valid`로 구분
- 24~31 ns `in=1xxx`: 하위 비트와 상관없이 `out=11` (우선순위)

## Verification Result
| 모듈 | 입력 조합 | 결과 (xsim) |
|---|---|---|
| Decoder | 8 | `[TB] PASS`, errors=0 |
| Priority Encoder | 32 | `[TB] PASS`, errors=0 |

## Key Learning
```systemverilog
valid = en & |in;
// reduction OR (|in): 4비트 중 하나라도 1인가

priority casez (in)
    4'b1???: out = 2'b11;
// casez를 쓰면 ?를 "상관없음(don't care)"으로 쓸 수 있다.

function automatic logic [3:0] exp(...);   // function: 시간이 필요 없다. 값을 return
task automatic check();                    // task: 시간을 쓸 수 있다 (#, @)
```
