# Предварительный протокол ЛР 46

Исходная версия d195c4b. Проверка исходников и две обязательные пробные проверки выполнены 04.12.2026. Среда: Ubuntu WSL2, Docker Desktop, образ cloud-application:0.8; локальный HTTP 127.0.0.1:8085. app, db, notification healthy; migrate Exited (0); nginx active. Проверка UFW заблокирована ошибкой sudo. Данные ЛР43/45 не подменяют новый прогон.

| ID | Ожидаемый результат | Фактический результат | Статус |
|---|---|---|---|
| TC-001 | 200, корректный JSON по HTTPS | HTTP 200 через Windows curl и Nginx 1.28.3; status=ok, service=Cloud Application, environment, host, port, api_prefix присутствуют | PASS |
| TC-002 | TLS успешно проверен | — | NOT RUN |
| TC-003 | Swagger и OpenAPI доступны | — | NOT RUN |
| TC-004 | 200, корректные данные | — | NOT RUN |
| TC-005 | 201, запись создана | — | NOT RUN |
| TC-006 | 404, User not found | HTTP 404, detail=User not found, GET /access/users/999999 с авторизацией через Swagger по loopback HTTP | PASS |
| TC-007 | 422, запись не создана | — | NOT RUN |
| TC-008 | 401 | — | NOT RUN |
| TC-009 | 200, корректный сеанс | — | NOT RUN |
| TC-010 | 401, неверные данные | — | NOT RUN |

PASS — совпадение с ожиданием; FAIL — несоответствие; BLOCKED — внешнее препятствие; NOT RUN — тест не выполнен.

## Порядок пробных проверок
1. На Linux проверить docker compose ps, nginx, UFW и отсутствие выбранного ID через psql (SELECT EXISTS(SELECT 1 FROM public.users WHERE id=999999)).
2. На разрешённом клиенте отправить GET /status через HTTPS с доверенным CA и актуальным IP, проверить тело.
3. В Swagger выполнить POST /auth/login с существующей учебной учётной записью администратора, Authorize с полученным токеном, затем GET /access/users/{user_id} для проверенного отсутствующего ID. Ожидать 404 и detail=User not found. Если нет нужной учётной записи, отметить BLOCKED, не подменять ожидаемый 404 ответом 401/403.
4. Завершить созданный учебный сеанс, сохранить только обезличенные коды и безопасные тела ответов, время и сведения о стенде. Остальные сценарии оставить NOT RUN до ЛР47.

## Дополнительные наблюдения 04.12.2026

- OpenAPI получен с локального HTTP; подтверждены /status, /auth/register, /auth/login, /access/users/{user_id} и другие маршруты. Swagger открыт. Полный TC-003 по запланированному стенду оставлен на ЛР47.
- SQL SELECT EXISTS для ID 999999 вернул false до теста. Регистрация учебного пользователя вернула 201 при подготовке стенда; полный TC-005 с двумя наборами данных не выполнялся.
- Swagger отображает 404 как Undocumented: фактический обработчик возвращает ожидаемый код, но описание OpenAPI не содержит явного ответа 404. Замечание к документации API.
- TC-006 проверен функционально через локальный HTTP, а не через HTTPS. Токены и пароли в протокол не включены. Завершение учебного сеанса не подтверждено.

- TC-001: 04.12.2026 14:30:17 UTC+5, HTTPS cloudapp.test через 172.25.130.120, curl.exe с --cacert и --ssl-revoke-best-effort. HTTP/1.1 200 OK, Server: nginx/1.28.3 (Ubuntu), JSON status=ok. Проверка цепочки и имени сохранена; отсутствие информации об отзыве учебного CA допускается. Отдельный TC-002 не запускался.

Вывод: обе обязательные пробные проверки функционально пройдены; TC-006 выполнен по локальному HTTP, а не HTTPS. UFW повторно не проверен из-за ошибки sudo. Остальные случаи оставлены для ЛР47.

## Прогон ЛР 47 от 6 декабря 2026 года

Стенд CloudLabs в Ubuntu WSL 2, Docker Compose cloudapp-lr38, приложение 0.8. Исходный checkout 54b35d8, ревизия реально запущенного образа 673e976. В каталоге app между этими ревизиями нет отличий. Nginx и UFW активны, app, db и notification healthy. Windows 172.30.80.1, HTTPS cloudapp.test через 172.30.86.85. API проверен клиентом HTTPX с учебным CA. Swagger отрисован в Edge через loopback и проверен запросом GET /status. Документация и схема также доступны по HTTPS.

Перед прогоном подтверждены маршруты и схема UserRegister. Для доступа users.manage временно подготовлен отдельный администратор. Созданные записи ID 6, 7 и 8 удалены по совпадению ID и учебного имени вместе с их сеансами. Существующие учётные записи сохранены.

| Тест / данные | Ожидалось | Получено | Статус |
|---|---|---|---|
| TC-001 | 200, status=ok, service=Cloud Application и поля окружения | HTTP 200, status=ok, service=CloudApplication; поля окружения есть | FAIL |
| TC-002 | Проверка CA, имени и срока, HTTP 200 | TLSv1.3, DNS cloudapp.test, доверенный CA, HTTP 200 | PASS |
| TC-003 | Swagger и OpenAPI доступны, список операций отображается | HTTPS /docs=200 и /openapi.json=200. Edge загрузил Swagger, ручной GET /status=200 на loopback | PASS |
| TC-004 | 200, ID, username, administrator, users.manage | HTTP 200, ID=6, роль=administrator, users.manage=True | PASS |
| TC-005 / TD-01 | 201, нормализация, чтение созданной записи, пароль отсутствует | HTTP 201, ID=7, GET 200; одна запись, только id/username/created_at | PASS |
| TC-005 / TD-05 | 201, нормализация, чтение созданной записи, пароль отсутствует | HTTP 201, ID=8, GET 200; одна запись, только id/username/created_at | PASS |
| TC-006 | 404, User not found при достаточных правах | ID=999999 отсутствует до запроса, HTTP 404, User not found | PASS |
| TC-007 / TD-02 | 422, password / string_too_short, запись не создана | HTTP 422, password / string_too_short; запись отсутствует=True | PASS |
| TC-007 / TD-03 | 422, password / missing, запись не создана | HTTP 422, password / missing; запись отсутствует=True | PASS |
| TC-007 / TD-04 | 422, username / string_type, запись не создана | HTTP 422, username / string_type; запись отсутствует=True | PASS |
| TC-007 / TD-06 | 422, username / string_too_short, запись не создана | HTTP 422, username / string_too_short; запись отсутствует=True | PASS |
| TC-008 | 401, WWW-Authenticate: Bearer, только detail | HTTP 401, Authentication required | PASS |
| TC-008 (маршрут ЛР 46) | 401, WWW-Authenticate: Bearer, только detail | HTTP 401, Authentication required | PASS |
| TC-009 | 200, сеанс создан, /auth/me соответствует учебной записи | login HTTP 200, token_type=session; /auth/me 200, роль viewer | PASS |
| TC-010 | 401, Invalid username or password, токен/новый сеанс отсутствуют | HTTP 401, Invalid username or password; количество сеансов не изменилось=True | PASS |
| TC-011 / СРСП | 403 для viewer без roles.manage | HTTP 403, Insufficient permissions: roles.manage | PASS |

Обязательные случаи TC-001–TC-008 дают 7 PASS и 1 FAIL, 0 BLOCKED и 0 NOT RUN. Доля PASS среди завершённых 87,5 %. Варианты TD посчитаны внутри соответствующих случаев. TC-009, TC-010 и TC-011 пройдены отдельно.

TC-001 получил FAIL из-за отличия точного значения service от зафиксированного в ЛР 46. Повтор подтвердил расхождение. TC-006 получил ожидаемый 404, но этот код отсутствует в OpenAPI для данного маршрута. Оба наблюдения записаны в [defects.md](defects.md).

После завершения сеанса учебного viewer /auth/me вернул 401. По контрольным именам после очистки найдено 0 записей. Повторный /status вернул HTTP 200 с status=ok. Безопасные фрагменты и результаты сверки хранятся в [протоколе](../../evidence/lr47-lecture30/lr47-results.json).
