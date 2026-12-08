# ЛР 48 — Автоматизация тестирования

Исходная версия проекта: 54b35d8. Контракт проверен по маршрутам system.py, auth.py и authorization.py. Использованы протокол ЛР46 и [протокол ЛР47 от 06.12.2026 (PR № 15)](https://github.com/athebest318-ctrl/cloud-application/blob/work/lr47-lecture30/docs/testing/test-results.md#прогон-лр-47-от-6-декабря-2026-года). В ЛР47 пройдены 7 из 8 обязательных случаев. TC-001 получил HTTP 200 и `status=ok`, но `service=CloudApplication` вместо ожидаемого `Cloud Application`. Это результат ЛР47, а не новый прогон ЛР48. Точное ожидание в автотесте сохранено до уточнения контракта. TC-008 адаптирован на GET /auth/me согласно методичке.

| Функция | Случай | Ожидание | Реальный учебный стенд |
|---|---|---|---|
| test_tc001_status | TC-001 | 200, `status=ok`, `service=Cloud Application` | NOT RUN |
| test_tc002_https | TC-002 | TLS и 200 | NOT RUN |
| test_tc003_docs | TC-003 | 200, HTML Swagger | NOT RUN |
| test_tc003_openapi | TC-003 | 200, OpenAPI | NOT RUN |
| test_tc008_unauthenticated | TC-008 | 401, Authentication required | NOT RUN |

## Запуск на разрешённом Windows-клиенте

```powershell
py -m venv .venv-test
.\.venv-test\Scripts\python.exe -m pip install pytest httpx
$env:CLOUDAPP_URL = "https://cloudapp.test"
$env:CLOUDAPP_CA = "$env:USERPROFILE\Downloads\cloudapp-lab-ca.crt"
Test-Path $env:CLOUDAPP_CA
.\.venv-test\Scripts\python.exe -m pytest tests/test_lr48_api.py -v
.\.venv-test\Scripts\python.exe -m pytest tests/test_lr48_api.py -q
```

Имя cloudapp.test должно разрешаться в актуальный адрес учебного WSL. Не отключать TLS. Если обе переменные отсутствуют, тесты пропускаются, чтобы не ломать существующий локальный pytest suite; SKIPPED не считается PASS.

Для контролируемого отказа временно заменить только первое ожидание 200 на 201, выполнить test_tc001_status отдельно, вернуть 200 и повторить весь набор. Сохранить вывод всех четырёх запусков. Никаких изменений серверных данных. Результаты реального стенда пока не получены.

## Фактический демонстрационный прогон 08.12.2026

Отдельный минимальный FastAPI-сервис, воспроизводящий контракт /status и /auth/me, запущен через Uvicorn с учебным TLS-сертификатом на 127.0.0.1:18081. Это не исходный Cloud Application и не Windows/WSL стенд; Nginx, PostgreSQL и UFW не проверялись. Python 3.13.5, pytest 9.0.2, HTTPX 0.28.1.

| Запуск | PASSED | FAILED | ERROR | SKIPPED |
|---|---:|---:|---:|---:|
| Первый | 5 | 0 | 0 | 0 |
| Второй | 5 | 0 | 0 | 0 |
| Намеренное ожидание 201 | 0 | 1 | 0 | 0 |
| Итоговый | 5 | 0 | 0 | 0 |

Первый и второй запуски: 0,16 с каждый. Контролируемый отказ: AssertionError, assert 200 == 201. При немедленном возврате исходника Python повторно использовал устаревший bytecode (1 failed, 4 passed); после очистки локального __pycache__ итоговый запуск 5 passed за 0,16 с. Это проблема демонстрационного процесса, не дефект сервера. Исходное ожидание 200 восстановлено. Самостоятельные задания с записью в изолированную БД не проводились. Реальные результаты Cloud Application остаются NOT RUN.
