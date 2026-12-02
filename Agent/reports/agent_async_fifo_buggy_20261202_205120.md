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
- 요약: empty 플래그가 다음 읽기 그레이 포인터(rd_gray_next) 대신 현재 읽기 그레이 포인터(rd_gray)를 사용하여 계산되어, FIFO가 빌 때 비동기 빈 상태 플래그가 한 클럭 늦게 반영되거나 불일치 검사를 실패했습니다.
- 원인: rtl/fifo_ctrl.v에서 empty 플래그가 `empty <= (wr_gray_sync == rd_gray);`로 할당되었습니다. 쓰기 도메인의 full 플래그가 wr_gray_next를 사용하는 것과 달리, 읽기 도메인에서 rd_en에 의해 포인터가 증가할 때 현재의 rd_gray와 비교하여 empty를 갱신함으로써 비어 있는 상태가 되는 타이밍이 1 클럭 어긋나는 버그가 있었습니다.

근거 (Agent가 쓴 설명이다. 도구 결과와 대조하지 않았으니 실제 확인은 위 시뮬레이션 결과와 검증된 수정으로 한다):
- step 2: Read rtl/fifo_ctrl.v showing empty flag was assigned using rd_gray instead of rd_gray_next.
- step 7: Rerunning simulation with proposal 1 (using rd_gray_next for empty) resulted in PASS with 0 mismatches.

### 검증된 수정 (제출한 TB로 재시뮬레이션 PASS)

`rtl/fifo_ctrl.v` 74행 — Use rd_gray_next for empty flag generation in the read domain, matching the full flag logic in the write domain.

```diff
--- a/rtl/fifo_ctrl.v
+++ b/rtl/fifo_ctrl.v
@@ -72,4 +72,13 @@
     end
 
+    wire [3:0] rd_ptr_next;
+    wire [3:0] rd_gray_next;
+    assign rd_ptr_next = rd_ptr + (rd_en && !empty);
+
+    bin2gray rd_gray2(
+        .bin_ptr(rd_ptr_next),
+        .gray_ptr(rd_gray_next)
+    );
+
     always @(posedge rd_ck or posedge reset) begin
         if (reset) begin
@@ -82,5 +91,5 @@
             end
 
-            empty <= (wr_gray_sync == rd_gray);
+            empty <= (wr_gray_sync == rd_gray_next);
         end
     end
```

## Agent 실행 기록

| 시도 | 상태 | 등급 | 단계 | LLM 호출 |
|---|---|---|---|---|
| 1 | final | verified | 8 | 9 |

---
판정 기준은 제출한 TB다 (골든 없음). TB 품질이 이 리포트의 정확도 상한이다.
