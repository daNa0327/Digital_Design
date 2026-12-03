# v1.5-2: JSON 모드로 MALFORMED_FUNCTION_CALL 줄이기

> 2026-12-03. 계기: 빈 응답 재시도와 "STOP이 아닌 종료"의 원인 조사.

## 1. 원인 조사 (기존 결과 파일, LLM 0)

| 실행 | 호출 | 빈 응답 재시도 | 버린 빈 응답의 종료 사유 | 단계 종료 사유 MALFORMED | 형식 오류 중 MALFORMED |
|---|---|---|---|---|---|
| sync_fifo v15a | 142 | 12 | MALFORMED 10, STOP 2 | 34 | 3/4 |
| sync_fifo v0g | 168 | 33 | MALFORMED 26, STOP 7 | 30 | 6/11 |
| SPI spi4 | 327 | 62 | MALFORMED 55, STOP 7 | 65 | 17/23 |
| UART uart1 | 282 | 48 | MALFORMED 42, STOP 6 | 59 | 10/13 |
| I2C i2c1 | 361 | 59 | MALFORMED 50, STOP 7, MAX_TOKENS 1, RECITATION 1 | 59 | 16/25 |

- "STOP이 아닌 종료"는 거의 전부 `MALFORMED_FUNCTION_CALL`이다 (잘림 `MAX_TOKENS`는 I2C 3회뿐).
- 빈 응답 재시도의 약 85%, 형식 오류의 약 70%가 `MALFORMED_FUNCTION_CALL`이다.
- 5개 실행 모두에서 `MALFORMED_FUNCTION_CALL`은 **도구 호출 턴에서만** 나오고 최종 보고서 턴에서는 0회다.

**가설:** 시스템 프롬프트가 도구를 함수 시그니처 모양(`- search_rtl(pattern: string)`)으로 보여 주므로, 모델이 도구를 부를 때 텍스트 JSON 대신 API 고유의 함수 호출 형식을 내려 한다. API에 도구를 등록하지 않았으므로 서버가 `MALFORMED_FUNCTION_CALL`로 끝낸다.
확인하지 않은 것: 버려진 응답 원문은 저장하지 않아 직접 보지 못했다. "STOP인데 빈 응답"(실행마다 2~7회)의 원인은 모른다.

## 2. 변경

| 변경 | 내용 |
|---|---|
| `LLMRequest.json_mode` | 켜면 Gemini에 `response_mime_type="application/json"`. 캐시 키는 켠 요청만 달라진다 (끈 요청은 예전 키 그대로) |
| `debug_loop(json_mode=True)` | Debug Agent 호출은 기본으로 JSON 모드. `DebugRun.json_mode`로 결과 파일에 기록. 평가(`run_debug_eval`)와 실사용(`run_agent`) 모두 적용 |
| 프롬프트 | 바꾸지 않음 (`prompt_sha` 그대로) |

지원 확인 1회 (2026-12-03): `gemini-3.5-flash-lite`, 실제 Agent 시스템 프롬프트 + JSON 모드 → `STOP`, 프로토콜 그대로의 도구 호출 JSON.
테스트 3개 추가, 전체 `pytest -q` 667개 통과.

## 3. 판정 기준 (측정 전에 정함)

sync_fifo 17케이스 1회 (`run_dbg.ps1 -Dut sync_fifo -Label v15j`), 비교 대상 v15a:

| 지표 | v15a | 기준 |
|---|---|---|
| 단계 종료 사유 `MALFORMED_FUNCTION_CALL` | 34 | 3 이하 |
| 빈 응답 재시도 | 12 | 3 이하 |
| 형식 오류 | 4 | 2 이하 |
| exact | 15/17 | 13/17 이상 |
| still_fail | 0 | 0 |

- 앞의 세 개를 모두 만족하고 exact·still_fail 하한을 지키면 채택한다.
- 정확도 개선은 주장하지 않는다 (변동 폭 미측정, 8-29).

## 4. 결과 (v15j, 2026-12-03, `runs/dbgeval_v15j_20261203_201356`)

| 지표 | v15a | v15j | 기준 | 판정 |
|---|---|---|---|---|
| 단계 종료 사유 `MALFORMED_FUNCTION_CALL` | 34 | **5** | 3 이하 | ❌ 미달 |
| 빈 응답 재시도 | 12 | **2** | 3 이하 | ✅ |
| 형식 오류 | 4 (3.1%) | **1** (0.8%) | 2 이하 | ✅ |
| exact | 15/17 | **16/17** | 13/17 이상 | ✅ |
| still_fail | 0 | **0** | 0 | ✅ |
| (참고) 수정안 fixed_golden / fixed_pass / no_fix | 14 / 0 / 3 | 12 / 2 / 3 | — | 기준 아님 |
| (참고) LLM 호출 | 142 | 134 | — | — |

- **미리 정한 기준 중 1개(MALFORMED 3 이하)를 지키지 못했다.** 34 → 5로 85% 줄었지만 0이 되지는 않았다.
- 남은 MALFORMED 5회: 도구 턴 4회(텍스트 JSON도 함께 와서 정상 처리), 형식 오류 1회. 버린 빈 응답 2회도 모두 MALFORMED. → JSON 모드로도 함수 호출 시도가 완전히 막히지는 않는다. 가설(도구 턴의 함수 호출 시도)과는 맞는다.
- fixed_golden 14 → 12는 PASS하지만 골든과 글자가 다른 수정 2건(fixed_pass) 때문이다. 1회 측정이라 의미를 두지 않는다.
- exact 16/17은 변동 폭 안일 수 있어 개선으로 주장하지 않는다.

**채택 (2026-12-03 사용자 결정).** 기준 1(MALFORMED 3 이하)은 미달이지만, 목적인 낭비 호출(빈 응답 재시도)과 형식 오류 감소는 달성했다고 판단. 기준을 결과를 본 뒤 바꾼 것이므로 여기에 기록한다.
이후 측정(v15s1~)은 JSON 모드 조건이다. v15a 이전 결과와는 조건이 다르다.

## 5. 후속: 종료 설명 저장 (진단용, 측정 조건 변경 없음)

`MALFORMED_FUNCTION_CALL`의 실제 내용을 보려고 Gemini 응답의 `finish_message`(앞 500자)를 `LLMResponse.finish_message`로 받고,
각 단계 기록(`steps[]`)에 `finish_message`, 버려진 빈 응답의 `retry_messages`로 남긴다. 프롬프트·호출 설정은 그대로다.
SDK `Candidate`에 이 필드가 있는 것은 확인했지만, 무료 티어가 실제로 내용을 채우는지는 SPI v15s1에서 처음 확인한다. 전체 `pytest -q` 669개.

## 6. SPI에서의 확인 (v15s1, 2026-12-03, 변동 폭 측정 1회차를 겸함)

| 지표 | v1 spi4 (JSON 모드 없음, 평가 프롬프트도 다름) | v15s1 |
|---|---|---|
| 단계 종료 사유 MALFORMED | 65 | 13 |
| 빈 응답 재시도 | 62 | 10 |
| 형식 오류 | 23 | 4 |
| no_report (형식 오류 등으로 보고서 없음) | 4 | 0 |
| LLM 호출 | 327 | 265 |

- sync_fifo와 같은 방향으로 크게 줄었다. 조건이 JSON 모드 하나만 다른 비교가 아니므로(8-38 프롬프트 변경 포함) 크기는 참고로만 본다.
- **종료 설명(`finish_message`)은 무료 티어에서 비어 온다.** v15s1의 MALFORMED 13단계와 버린 빈 응답 10회 모두 `None`. 그래서 함수 호출 시도의 실제 내용은 여전히 직접 확인하지 못했다 (가설 그대로). 저장 코드는 해가 없어 그대로 둔다.
