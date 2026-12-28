# SystemVerilog & UVM
SystemVerilog 설계·검증 문법과 UVM 검증 환경을 학습하고 기록하는 저장소입니다.

각 모듈은 SV RTL 설계, self-checking Testbench 작성, Vivado xsim 시뮬레이션, 그리고 회로도·파형 분석과 버그 주입 실험을 포함하여 학습 내용을 정리합니다.

## 📂 Directory Structure

```text
SystemVerilog/
├── 00_Counter/          # 업 카운터
├── 01_Encoder_Decoder/  # 디코더, 우선순위 인코더
├── 02_MUX_DEMUX/        # N:1 MUX, 1:N DEMUX
├── 03_Comparator/       # signed/unsigned 비교기
├── 04_Adder/            # behavioral, ripple carry 가산기
├── 05_AddSub/           # 가감산기, overflow
├── 06_FlipFlop/         # D/JK/T 플립플롭
├── 07_Register/         # 레지스터, 시프트 레지스터, 레지스터 파일
├── 08_Traffic_FSM/      # 신호등 FSM
├── 09_Traffic_SVA/      # 신호등 FSM SVA checker
├── 10_Register_SVA/     # 레지스터 파일 SVA checker
├── 11_Register_IF/      # interface 기반 레지스터 파일 TB
├── 12_Register_Class/   # class 기반 레지스터 파일 TB
├── 13_Sync_FIFO/        # 동기식 FIFO, UVM 검증 환경
└── README.md


└──Module/
    ├── rtl/                       # SystemVerilog RTL (.sv)
    ├── tb/                        # self-checking testbench (.sv)
    ├── sva/                       # SVA checker (.sv, 해당 모듈만)
    ├── if/                        # interface (.sv, 해당 모듈만)
    ├── uvm/                       # UVM 검증 환경 (.sv, 해당 모듈만)
    ├── docs/                      # 시뮬레이션 결과
    │   └── schematic, waveform.png   # 회로도, 파형
    └── README.md
```