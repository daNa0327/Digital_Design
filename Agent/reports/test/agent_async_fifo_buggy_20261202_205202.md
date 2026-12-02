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
- 요약: FIFO empty 플래그가 rd_gray_next 대신 현재 rd_gray를 사용하여 empty 주기가 한 클럭 지연되었습니다.
- 원인: empty 플래그 레지스터가 wr_gray_sync == rd_gray 기반으로 할당되어 있었습니다. FIFO의 마지막 아이템을 읽을 때 rd_ptr은 다음 클럭 에지에서 업데이트되므로 empty가 한 클럭 늦어졌습니다. full이 wr_gray_next를 사용하는 것과 마찬가지로, empty도 마지막 아이템을 읽는 사이클에 즉시 1이 되도록 rd_gray_next를 사용해야 합니다.

근거 (Agent가 쓴 설명이다. 도구 결과와 대조하지 않았으니 실제 확인은 위 시뮬레이션 결과와 검증된 수정으로 한다):
- step 5: Proposed fix replacing rd_gray with rd_gray_next for empty assignment
- step 7: Added rd_ptr_next and rd_gray_next logic to fifo_ctrl.v
- step 8: rerun_sim with proposals [1, 2] returned PASS with 0 mismatches

### 검증된 수정 (제출한 TB로 재시뮬레이션 PASS)

`rtl/fifo_ctrl.v` 84행 — empty flag should be combinational/registered based on the next read pointer or current read pointer? Wait, let's check rd_gray_next for empty generation just like wr_gray_next is used for full! Spec says: empty is a rd_ck domain register. It should become 1 immediately after the clock edge that reads the last item (so on that cycle's edge, or based on rd_ptr_next). Let's define rd_ptr_next and rd_gray_next for empty.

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

`rtl/fifo_ctrl.v` 49행 — Add rd_ptr_next and rd_gray_next for the read domain to correctly compute empty on the cycle the last item is read.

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

## Agent 실행 기록

| 시도 | 상태 | 등급 | 단계 | LLM 호출 |
|---|---|---|---|---|
| 1 | final | verified | 9 | 9 |

---
판정 기준은 제출한 TB다 (골든 없음). TB 품질이 이 리포트의 정확도 상한이다.
