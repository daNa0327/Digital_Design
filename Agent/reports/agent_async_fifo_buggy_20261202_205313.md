# RVA 검증 리포트: async_fifo_buggy

## 결론: ✅ 검증됨 — 원인과, TB를 통과하는 수정을 찾았습니다

> 측정상 이 등급의 원인 위치 정확도는 95% 이상이다 (개발 세트 98%, held-out UART 95%, I2C 100%). 단, '검증됨'은 제출한 TB를 통과한다는 뜻이라 TB가 검사하지 않는 동작은 보장하지 않는다.

## 입력

| 항목 | 값 |
|---|---|
| RTL | async_fifo.v, bin2gray.v, fifo_ctrl.v, fifo_mem.v, synchronizer.v |
| TB | `runs\mutant_dut\async_fifo_buggy\tb\tb_async_fifo_sc.v` (top `async_fifo_sc_tb`) — 사람이 작성 |
| spec | 있음 |
| RTL top | async_fifo |

## 시뮬레이션 (xsim)

- 결과: **FAIL** (TB 마커 FAIL), 체크 186개 중 불일치 86개
- 처음 실패한 체크:
  - t=344000 ps `empty` 기대 1 / 실제 0 (count=0 rd_en=1 empty=0)
  - t=372000 ps `empty` 기대 1 / 실제 0 (count=0 rd_en=1 empty=0)
  - t=520000 ps `empty_settled` 기대 1 / 실제 0 (one item read count=0)
  - t=615000 ps `full` 기대 1 / 실제 0 (count=8 wr_en=1 full=0)
  - t=625000 ps `full` 기대 1 / 실제 0 (count=8 wr_en=1 full=0)

## Agent 결과

- 판정: `rtl_bug`, 확신도 high
- 위치: `rtl/fifo_ctrl.v:84`
- 요약: `empty` 플래그가 마지막 항목을 읽는 클럭 에지에서 즉시 1로 갱신되지 않고 현재 `rd_gray`를 사용하여 비교하였기 때문에 `rd_gray_next` 기반으로 수정하여 해결함.
- 원인: `rtl/fifo_ctrl.v`에서 `empty` 레지스터가 다음 읽기 포인터인 `rd_gray_next`가 아니라 현재 `rd_gray`를 사용하여 비교하도록 작성되어 있어, 마지막 데이터를 읽을 때 `empty`가 한 사이클 늦게 1이 되어 빈 상태 검사가 실패함.

근거 (Agent가 쓴 설명이다. 도구 결과와 대조하지 않았으니 실제 확인은 위 시뮬레이션 결과와 검증된 수정으로 한다):
- step 8: Proposed definition of rd_ptr_next and rd_gray_next using bin2gray.
- step 9: Updated empty to be assigned based on rd_gray_next.
- step 10: rerun_sim with proposals [1, 2] passed with 0 mismatches out of 162 checks.

### 검증된 수정 (제출한 TB로 재시뮬레이션 PASS)

`rtl/fifo_ctrl.v` 49행 — Define rd_ptr_next and rd_gray_next so empty can be registered using the next read pointer state.

```diff
--- a/rtl/fifo_ctrl.v
+++ b/rtl/fifo_ctrl.v
@@ -49,4 +49,13 @@
     assign wr_ptr_next = wr_ptr + (wr_en && !full);
 
+    wire [3:0] rd_ptr_next;
+    wire [3:0] rd_gray_next;
+    assign rd_ptr_next = rd_ptr + (rd_en && !empty);
+
+    bin2gray rd_gray2(
+        .bin_ptr(rd_ptr_next),
+        .gray_ptr(rd_gray_next)
+    );
+
     bin2gray wr_gray2(
         .bin_ptr(wr_ptr_next),
```

`rtl/fifo_ctrl.v` 84행 — Update empty generation to use rd_gray_next instead of rd_gray so it correctly reflects the state on the clock edge when the last item is read.

```diff
--- a/rtl/fifo_ctrl.v
+++ b/rtl/fifo_ctrl.v
@@ -82,5 +82,5 @@
             end
 
-            empty <= (wr_gray_sync == rd_gray);
+            empty <= (wr_gray_sync == rd_gray_next);
         end
     end
```

## Agent 실행 기록

| 시도 | 상태 | 등급 | 단계 | LLM 호출 |
|---|---|---|---|---|
| 1 | final | verified | 11 | 11 |

---
판정 기준은 제출한 TB다 (골든 없음). TB 품질이 이 리포트의 정확도 상한이다.
