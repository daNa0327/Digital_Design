# v1.5: 반복 측정으로 실행 간 변동 폭 측정 (트러블슈팅 8-29)

> 조건: 커밋 `85704d3` (v1 최종 + 8-38 조합 검증 + 8-37 근거 대조 + JSON 모드 + 종료 설명 저장), SPI 30케이스, 캐시 없음, 최대 10단계.
> v1 측정(spi0~spi4)과는 평가 프롬프트(8-38)와 JSON 모드가 달라 직접 비교하지 않는다. 이 3회가 v1.5 기준선이다.
> 판정 기준 (측정 전): 합격 기준 없음. 회차 간 exact 범위(최소~최대)를 변동 폭으로 정하고, 이후 개선은 "3회 평균 차이가 변동 폭보다 클 때만" 주장한다.

## 회차별 결과

| 회차 | 날짜 | 결과 폴더 | exact | wrong_line | wrong_file | not_rtl_bug | no_report | 수정안 golden / pass / no_fix | still_fail | LLM 호출 | 빈 응답 재시도 | 형식 오류 | MALFORMED 단계 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| v15s1 | 2026-12-03 | `runs/dbgeval_v15s1_20261203_204056` | 19/30 | 5 | 3 | 3 | 0 | 12 / 3 / 15 | 0 | 265 | 10 | 4 | 13 |
| v15s2 | 2026-12-03~04 | `runs/dbgeval_v15s2_20261203_235616` | 17/30 | 6 | 1 | 4 | 2 | 9 / 5 / 16 | 0 | 264 | 6 | 3 | 9 |
| v15s3 | | | | | | | | | | | | | |

(참고, 조건 다름) v1 spi4: exact 18/30, no_report 4, 수정안 14 / 3 / 13, LLM 327, 빈 응답 재시도 62, 형식 오류 23, MALFORMED 단계 65.

v15s1 위치 오답 11건: B03(wrong_file), B06(not_rtl_bug), B07, B09(wrong_line), B10(not_rtl_bug), B12(wrong_line), B13(wrong_file), B14(wrong_line), B20(wrong_file), B26(wrong_line), B30(not_rtl_bug). 모두 수정안 없음.

v15s2 실행 경과: 12-03에 7케이스 → 503 1회(자동 재시도) → B08에서 일일 한도로 중단, 12-04 17시 이후 `-Resume`으로 나머지 23케이스. 한도로 끊긴 B08은 처음부터 다시 돌렸다. LLM 호출 264는 저장된 케이스 기준이다 (끊긴 B08 시도의 약 8회는 빠짐).

v15s2 위치 오답 13건: B01(wrong_line), B05(not_rtl_bug), B06(wrong_line), B09(wrong_line), B10(not_rtl_bug), B12(wrong_line), B13(wrong_file), B14(wrong_line), B20(no_report), B23(not_rtl_bug), B25(no_report), B26(wrong_line), B30(not_rtl_bug). no_report 2건(B20, B25)은 형식 오류가 아니라 10단계 안에 보고서를 내지 못한 `max_steps` 종료다 (v15s1에는 없음).

2회 중간 비교 (3회 후 다시 정리): 두 번 모두 틀림 B06, B09, B10, B12, B13, B14, B20, B26, B30 (9건). exact 여부가 바뀐 케이스 6건 (v15s1만 exact: B01, B05, B23, B25 / v15s2만 exact: B03, B07). exact 19 → 17이지만 케이스 6건이 뒤바뀐 결과라 합계 차이보다 케이스 단위 변동이 크다.

## 케이스별 안정성 (3회 후 작성)

## 결론 (3회 후 작성)
