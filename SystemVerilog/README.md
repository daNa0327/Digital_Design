# SystemVerilog & UVM
SystemVerilog 설계·검증 문법과 UVM 검증 환경을 학습하고 기록하는 저장소입니다.

각 모듈은 SV RTL 설계, self-checking Testbench 작성, Vivado xsim 시뮬레이션, 그리고 회로도·파형 분석과 버그 주입 실험을 포함하여 학습 내용을 정리합니다.

## 📂 Directory Structure

```text
SystemVerilog/
├── 00_Counter/           # 업 카운터 (logic, always_ff/always_comb, parameter, '0/'1, self-checking TB)
├── 01_Encoder_Decoder/   # 디코더/우선순위 인코더 (unique case, priority casez, function/task)
├── 02_MUX_DEMUX/         # N:1 MUX / 1:N DEMUX (unpacked 배열 포트, $clog2, '{default:'0}, $urandom)
├── 03_Comparator/        # signed/unsigned 비교기 (logic signed, $signed, $onehot)
├── 04_Adder/             # behavioral vs ripple carry adder (generate for, genvar, 전수 비교 TB)
├── 05_AddSub/            # 가감산기 + overflow (a-b = a+~b+1, 모듈 재사용)
├── 06_FlipFlop/          # D/JK/T FF (async vs sync reset, generate if)
├── 07_Register/          # register / shift register / 2R1W register file (load enable, ref_mem 모델)
└── README.md


└──Module/
    ├── rtl/                       # SystemVerilog RTL (.sv)
    ├── tb/                        # self-checking testbench (.sv)
    ├── docs/                      # 시뮬레이션 결과
    │   └── schematic, waveform.png   # 회로도, 파형
    └── README.md
```