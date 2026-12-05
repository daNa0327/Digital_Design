# 수정안 사후 검증: spi (dbgeval_v15g2_20261205_174958)

Agent 보고서가 지목한 수정안을 버그 있는 RTL에 적용해 원본 사람 TB로 재시뮬레이션했다. PASS는 TB가 못 잡는 오류가 없다는 뜻이지 수정이 맞다는 증명이 아니다. fixed_pass는 diff를 직접 확인한다.

| 분류 | 개수 |
|---|---|
| fixed_golden | 0 |
| fixed_pass | 1 |
| still_fail | 0 |
| unverified | 0 |
| no_fix | 5 |

| 버그 | 위치 분류 | 수정안 | 제안별 (id: 상태, 골든과 같음) |
|---|---|---|---|
| B06_fsm_9bits | wrong_line | no_fix | - |
| B09_fsm_done_stuck_low | wrong_line | no_fix | - |
| B10_fsm_done_one_cycle | exact | no_fix | - |
| B13_fsm_start_ungated | wrong_line | no_fix | - |
| B14_fsm_start_q_posedge | wrong_file | no_fix | - |
| B30_div_reset_count1 | near | fixed_pass | 1: PASS |
