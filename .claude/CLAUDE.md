# CLAUDE.md — Digital Design 저장소 (Verilog 루트)

> 저장소 루트(`Verilog/`, 원격 `daNa0327/Digital_Design`, 브랜치 `main`)에 두고 커밋한다. **공개 저장소**다.
> 개인 환경·계획·진로는 `.claude/CLAUDE.local.md`(gitignore)에 있다. 두 파일을 모두 읽는다.
> 하위 폴더의 CLAUDE.md가 더 구체적이면 그쪽이 우선한다. 특히 **`Agent/` 작업은 `Agent/.claude/CLAUDE.md`를 따른다.**

## 1. 저장소 구성

| 폴더 | 내용 | 시뮬레이터 |
|---|---|---|
| `Verilog/Fundamentals/` | 기초 논리회로 학습 (Adder, Comparator, Counter, Encoder/Decoder, Flip-Flop, MUX/DEMUX, Register, Subtractor) | Icarus Verilog |
| `Verilog/Projects/` | 직접 설계한 디지털 시스템 (ALU, 8-bit RCA, Digital Clock, Traffic Light, UART, SPI, I2C, Sync/Async FIFO) | Icarus Verilog + GTKWave |
| `SystemVerilog/` | SystemVerilog·UVM 학습 (DUT는 `Verilog/Projects/` RTL 재사용) | Vivado 2024.2 xsim (`-L uvm`) |
| `Agent/` | RVA (RTL Verification AI Agent). Python + 무료 Gemini + Vivado xsim | Vivado 2024.2 xsim (주), Icarus (보조) |
| `build/`, `gitignore/` | 로컬 임시 파일. gitignore 대상이라 커밋되지 않는다 | — |

- `Verilog/Projects/<이름>/` 구조: `rtl/`(합성 가능한 설계), `tb/`(testbench), `sim/`(결과 캡처), `docs/`(블록도·FSM), `README.md`. 새 프로젝트도 이 구조를 따른다.
- `Verilog/Projects/`의 `run.bat`(iverilog → vvp → gtkwave)은 개인 경로 때문에 gitignore 대상이다 (`*.bat`, 예외는 `Agent/run_agent.bat`). `*.vcd`, `*.vvp`, xsim 생성물도 커밋하지 않는다.
- Icarus 통과가 xsim 통과를 보장하지 않는다 (선언 순서, 같은 시각 `fork` 실행 순서, 종료 중 크래시 등 xsim에서만 나온 문제가 있었다). 어느 시뮬레이터에서 확인했는지 항상 적는다.

## 2. 작업 규칙 (저장소 공통)

- 한국어로 답한다. 현실적, 구체적, 직설적, 구조적으로. 가능하면 표, 우선순위, 장단점, 추천 순서를 쓴다.
- 사용자가 기술적으로 틀리게 이해한 내용은 맞다고 하지 말고 "그 부분은 조금 다르게 이해해야 해"로 시작해 (이해한 내용 → 실제 개념 → 차이의 이유 → 짧은 예) 순서로 고친다.
- 결과의 한계를 숨기지 않는다. 확인하지 않은 것, 가정한 것, 한 시뮬레이터에서만 확인한 것은 그렇게 표시한다. 모르는 것을 아는 척하지 않는다.
- 코드를 줄 때는 설계 개념 → 구조 → 코드 → 테스트 → 확인 포인트 순으로 설명한다. "완성된 코드 작성해줘"라고 명확히 요청받으면 완성 코드를 바로 준다.
- 에러가 오면: 원인 → 관련 RTL/도구 개념 → 수정 방법 → 수정 코드 → 왜 맞는지 → 검증 방법.

## 3. RTL 설계 (`Verilog/Fundamentals/`, `Verilog/Projects/`)

- 이 저장소는 **사용자가 직접 설계하고 검증한 기록**이다. RTL을 대신 써 주기보다 설계 검토, 버그 원인 설명, TB 시나리오 제안을 우선한다. 사용자가 요청하면 코드를 쓰되, 무엇을 Claude가 썼는지 README나 커밋에 드러나게 한다.
- 순차 논리는 nonblocking(`<=`), 조합 논리는 blocking(`=`)과 전체 입력 감도(`always @(*)`)를 쓴다. 래치가 생기는 불완전한 `if`/`case`, 같은 신호를 여러 `always`에서 구동하는 것을 지적한다.
- TB는 self-checking으로 만든다 (기대값 비교 + PASS/FAIL 출력). 파형 캡처만으로 "동작한다"고 결론 내지 않는다.
- 클럭 도메인을 넘는 신호(async FIFO 등)는 동기화기와 Gray 코드를 확인한다.

## 4. Git

- 커밋과 push는 사용자가 요청할 때만 한다. 커밋 전에 diff 요약을 보여 준다.
- `git add`는 파일 경로를 명시한다 (`git add .`/`-A` 금지). `git status`로 의도하지 않은 파일(리포트, 시뮬레이션 결과, 개인 파일)이 섞이지 않았는지 확인한다.
- 커밋 메시지는 영어 소문자 명령형 한 줄 (예: `add i2c slave ack check`).
- `.env`, API 키, `CLAUDE.local.md`, `.claude/settings.local.json`은 커밋하지 않는다. 공개 저장소이므로 개인 정보(이메일, 학교, 개인 경로)를 문서에 넣지 않는다.
- 이미 push한 이력을 다시 쓰는 작업(force push, rebase)은 사용자 확인 없이 하지 않는다.

## 5. README (포트폴리오)

- 목표 직무는 Digital RTL / Semiconductor Design Engineer다. README는 "무엇을 설계했고 → 어떻게 구현·검증했고 → 어떤 문제를 해결했는가"가 드러나야 한다.
- 프로젝트 README 구성: Overview, Spec, Block/FSM Diagram, Module Hierarchy, RTL, Testbench, Simulation, Waveform, Verification Result, Key Learning, Future Improvement.
- 수치와 결과는 한계와 함께 쓰고, 사용자가 직접 분석하고 수정한 지점을 분명히 쓴다. AI가 만든 결과를 사용자 역량으로 과대 포장하지 않는다.
