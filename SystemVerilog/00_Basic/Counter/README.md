# 4-bit Up Counter

SystemVerilog 설계 기초 문법을 익히기 위해 파라미터화한 업 카운터와 self-checking testbench를 작성하고, 버그 주입과 TB 타이밍 실험으로 검증 방식을 확인했습니다.

## Overview
- 목적: Verilog와 달라지는 SV 설계 문법(`logic`, `always_ff`/`always_comb`, `parameter int`, `'0`/`'1`)과 self-checking TB 구조를 실습
- 시뮬레이터: Vivado 2024.2 xsim
- 결과: `[TB] PASS`

## Spec
| 포트 | 방향 | 폭 | 설명 |
|---|---|---|---|
| `clk` | input | 1 | 클럭 |
| `rst` | input | 1 | 비동기 리셋 (high active) |
| `en` | input | 1 | 1일 때만 카운트, 0이면 값 유지 |
| `count` | output | `WIDTH` | 카운트 값, 최댓값 다음 0으로 순환 |
| `max` | output | 1 | `count`가 최댓값(모든 비트 1)일 때 1 (조합 출력) |

| 파라미터 | 기본값 | 설명 |
|---|---|---|
| `WIDTH` | 4 | 카운터 비트 수 |

## Schematic
![schematic](docs/schematic.png)

## File Structure
```text
Counter/
├── rtl/4bit_Up_Counter.sv      # module counter
├── tb/tb_4bit_Up_Counter.sv    # module tb_counter (self-checking)
├── docs/
│   ├── schematic.png
│   ├── waveform.png            # 정상 동작 파형
│   └── bug_waveform.png        # 버그 주입 실험 파형
└── README.md
```

## Testbench
| 구성 | 역할 |
|---|---|
| `exp` (`int`) | 스펙만 보고 TB가 직접 계산한 기대값. `en=1`이면 +1, `% (MAXLEN+1)`로 wrap-around |
| `errors` (`int`) | 기대값과 다를 때마다 +1, 마지막에 PASS/FAIL 판정 |
| `check()` | `count`와 `max`를 기대값과 비교 (`!==`로 X까지 검출), 실패 시 `CHECK_FAIL t=.. sig=.. exp=.. got=..` 출력 |
| `step(en_)` | 하강 에지에 `en` 변경 → 상승 에지 + `#1` 후 기대값 갱신 → `check()` |

시나리오: 리셋 3클럭 → 리셋 직후 확인 → `en=1` 8클럭(카운트) → `en=0` 8클럭(유지) → `en=1` 24클럭(15→0 순환, `max` 확인)

## Waveform
![waveform](docs/waveform.png)

- 120~200 ns `en=0` 구간에서 `count=8` 유지
- 15 다음 0으로 순환, `count=15`일 때만 `max=1`
- `exp`가 `count`보다 1 ns 늦게 바뀜 (`#1` 이후 비교)

## Verification Result
| 실험 | 변경 | 결과 (xsim) | 의미 |
|---|---|---|---|
| 정상 | — | `[TB] PASS`, errors=0 | 스펙대로 동작 |
| ① 버그 주입 | RTL `else if (en)` → `else` | `FAIL: errors=44`, 첫 실패 46 ns | TB가 enable 버그를 잡음 |
| ② `#1`만 제거 | TB `#1` 삭제 | `FAIL: errors=36`, 실패 시각 45·55 ns, `got`은 항상 갱신 전 값 | nonblocking 갱신 전에 읽음 |

**① 버그 주입**

![bug1_waveform](docs/bug1_waveform.png)

**② `#1`만 제거**

![bug2_waveform](docs/bug2_waveform.png)

## Key Learning
```systemverilog
@(negedge clk); en = en_;
// 상승 에지와 같은 시각에 blocking으로 바꾸면 DUT가 이전/새 en 중 무엇을 볼지 정해지지 않아 레이스가 발생한다.
// 반 주기 떨어진 하강 에지에 바꿔서 다음 상승 에지 전에 값이 안정되게 한다.

@(posedge clk); #1;
// nonblocking 갱신이 끝난 뒤 값을 읽어야 한다.
```

