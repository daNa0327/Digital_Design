# v1.5-1: 여러 곳 수정 검증 (트러블슈팅 8-38)

> 2026-12-02. 계기: async FIFO 적용 사례(`case_async_fifo.md`)에서 Agent가 맞는 수정을 두 조각으로 냈지만
> `rerun_sim`이 제안을 하나씩만 적용해 COMPILE_ERROR → 수정안이 모두 빠지고 등급이 가설에 그쳤다.

## 1. 원인 (코드로 확인)

| # | 원인 | 위치 |
|---|---|---|
| 1 | `rerun_sim(proposal_id)`가 제안 하나만 적용하고 그 id로 캐시 | `core/debug_tools.py` |
| 2 | COMPILE_ERROR여도 컴파일러 메시지를 Agent에게 주지 않음 (`Judged`에 필드 자체가 없음) | `core/evaluator.py`, `core/fix_verify.py` |
| 3 | F5(미검증 수정 제거)가 제안 id 하나씩 PASS를 확인 | `core/debug_loop.py` |
| 4 | 평가용 사후 검증 `check_fix`도 하나씩 적용, "하나라도 PASS면 pass" | `core/fix_verify.py` |

2는 사용자 분석에 없던 원인이다. v1 실행에서 Agent는 `COMPILE_ERROR`만 보고 `rd_gray_next`가 선언되지 않았다는 사실을 알 수 없었다.

## 2. 변경

| 변경 | 내용 |
|---|---|
| 에러 메시지 | `Judged.errors`: COMPILE/ELAB_ERROR면 실패한 단계의 에러 최대 3개를 한 줄씩 (`xvlog VRFC 10-2989: 'rd_gray_next' is not declared [rtl/fifo_ctrl.v:84]`). `rerun_sim`이 경로를 논리 이름으로 바꾼다 (실제 경로의 변형 ID 같은 정답 단서 차단) |
| `rerun_sim` | `proposal_ids=[...]`를 받는다 (`proposal_id` 하나도 계속 받음, 숫자·문자열도 받음). id 순서대로 같은 복사본에 적용, 캐시 키는 정렬한 id 튜플, 케이스당 3회·한 번 한 단계는 그대로. 겹치는 패치(앞 제안이 뒤 제안의 `find`를 바꿈)는 실행 횟수를 쓰지 않고 오류로 돌려준다 |
| F5 | PASS한 **조합** 기준. 보고서 id와 가장 많이 겹치는 PASS 조합(같으면 작은 조합) 하나를 고르고 `fix_proposal_ids`를 그 조합 전체로 바꾼다. 조합 일부만 적었으면 채우고, 조합 밖 id는 뺀다. 남는 id는 정수로 정리된다 (v1은 `"1"` 같은 문자열 id를 그대로 남겼다) |
| 규칙 7 | "여러 곳이면 각각 `propose_fix`한 뒤 `rerun_sim(proposal_ids=[...])`로 함께 확인하고 그 id를 모두 올려라. COMPILE_ERROR면 errors를 읽어라: 패치가 불완전한 것이지 원인이 틀린 것이 아니다" 추가. `rerun_sim` 도구 설명도 같이 바꿈 |
| `check_fix` | 보고서 id를 **함께** 적용해 한 번 시뮬레이션. 겹쳐서 함께 적용할 수 없을 때만 v1처럼 하나씩 (대안을 나열한 옛 보고서) |
| 리포트 | 코드 변경 없음. 원래 보고서 id의 diff를 모두 싣는 구조라 F5가 조합 전체를 남기면 두 diff가 다 나온다 (테스트로 확인) |

### 바뀐 정의 (비교할 때 주의)
- **평가 시스템 프롬프트가 바뀌었다** (규칙 7, 도구 설명). v1 측정(spi4, uart1, i2c1 등)과는 같은 조건이 아니다.
- **`check_fix` 판정 정의가 바뀌었다.** v1 결과 파일을 다시 검증하면 숫자가 달라질 수 있다 (여러 id를 함께 적용).
- F5가 고르는 조합이 하나라서, v1에서 따로따로 PASS한 대안 두 개를 모두 올리던 보고서는 이제 하나만 남는다.

## 3. 테스트

`tests/test_multi_fix.py` 12개 (가짜 sim + 가짜 LLM): 단독 제안 COMPILE_ERROR + 논리 이름 메시지, 조합 PASS와 캐시, 겹치는 패치 거부(실행 횟수 안 씀), id 형식, F5 채우기와 조합 선택, `check_fix` 조합 적용, `run_agent` 전체 흐름(단독 실패 → 조합 PASS → verified, 리포트에 diff 2개). 기존 테스트 1개는 F5의 id 정수 정리에 맞춰 기대값을 바꿨다. 전체 `pytest -q` 655개 통과.

실제 xsim 확인 1회: 수정 전 async FIFO에 84행 제안만 적용 → `COMPILE_ERROR`, errors에 `'rd_gray_next' is not declared [rtl/fifo_ctrl.v:84]` (경로가 논리 이름으로 나옴).

## 4. 실제 LLM 확인 (미리 정한 기준)

| 지표 | 기준 | 결과 |
|---|---|---|
| async FIFO 수정 전 RTL | 3회 중 2회 이상 ✅ 검증됨 | **3/3 검증됨** (조합 사용 2회, 큰 제안 하나 1회. `case_async_fifo.md` 6절) |
| sync_fifo 회귀 (한 줄 버그) | exact 13/17 이상, still_fail 0 | **exact 15/17, still_fail 0** (v1 최종 v0f·v0g와 같은 15/17). 수정안 fixed_golden 14, no_fix 3. Agent의 `rerun_sim` 15회는 모두 제안 하나 (한 줄 버그라 조합이 필요 없었음). LLM 142회. 결과 `runs/dbgeval_v15a_20261202_205853`, 리포트 `reports/test/debug_eval_sync_fifo_v15a.md` |

## 5. 한계

- 조합 기능이 실제로 쓰인 것은 async FIFO 2회뿐이다. COMPILE_ERROR 메시지를 읽고 조합으로 다시 돌리는 경로, F5의 조합 채우기는 실제 LLM 실행에서 아직 나오지 않았다 (테스트로만 확인).
- 조합으로 돌릴지는 여전히 LLM이 정한다. 프롬프트를 무시하면 v1처럼 가설로 끝날 수 있다. 에러 메시지 전달은 그때 스스로 고칠 근거를 준다.
- 1회 측정의 변동(8-29)이 그대로 있다. 회귀 결과는 "해가 크지 않다" 정도로만 읽는다.
- 평가 세트에는 여러 곳 수정 변형이 없다. 추가하려면 카탈로그 형식(`find`/`replace` 한 개)을 넓혀야 한다 (후보).
