# SystemVerilog Projects
SystemVerilog로 설계한 RTL을 UVM과 SVA로 검증하는 프로젝트 저장소입니다.

각 프로젝트는 RTL 설계, self-checking Testbench, UVM 검증 환경, SVA checker, 그리고 coverage 분석과 버그 주입 실험까지의 과정을 포함합니다.

## 📂 Directory Structure

```text
Projects/
├── 01_Sync_FIFO/        # 동기식 FIFO, UVM 검증 환경
├── 02_Async_FIFO/       # 비동기식 FIFO, UVM 검증 환경
└── README.md


└──Project/
    ├── rtl/                       # SystemVerilog RTL (.sv)
    ├── tb/                        # self-checking testbench (.sv)
    ├── uvm/                       # UVM 검증 환경 (.sv)
    ├── sva/                       # SVA checker, bind (.sv)
    ├── docs/                      # 시뮬레이션 결과
    │   └── schematic, waveform.png   # 회로도, 파형
    └── README.md
```
