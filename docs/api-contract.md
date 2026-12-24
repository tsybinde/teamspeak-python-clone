# Контракт API и WebSocket-сигналинга — v1 (заморожен)

> **Статус:** `frozen`, версия **`v1`** (`CONTRACT_VERSION = 1`), дата: 2026-12-24, задача `X-01`.
> **Владелец:** Агент 1 (сервер). **Согласовал:** Агент 2 (клиенты).
> **Основание:** [architecture.md](architecture.md) §4; уточнения — [agent-1-server.md](agent-1-server.md) §2, [agent-2-clients.md](agent-2-clients.md) §3.
> **Правило изменений:** после заморозки контракт меняется только через GitHub issue с меткой `contract` и подтверждением второй стороны. Неизвестные клиенту `type` и поля игнорируются (forward-compatible).

Этот документ — **источник истины** для сервера и всех клиентов (веб, Android, ПК). Расхождения с черновиками в планах решаются в пользу этого документа.

---

## 1. Общие правила

- **Базовый URL REST:** `/api/v1/`. **Все пути заканчиваются на `/`** (стиль Django).
- **Транспорт:** HTTPS/WSS в эксплуатации; `http://localhost` / `ws://localhost` — локальная разработка (исключение для `getUserMedia`).
- **Аутентификация REST:** `Authorization: Bearer <access_token>` (JWT).
- **Формат:** JSON, `Content-Type: application/json; charset=utf-8`. Время — ISO 8601 UTC (`2026-12-24T12:00:00Z`).
- **Идентификаторы:** целые числа (PK). Идентификатор голосовой сессии участника `peer_id` — строка (UUID/hex), уникален в пределах комнаты.
- **Именование:** в JSON используется `server_id` (внутренняя модель Django может называться `Guild`).
- **Ошибки REST:** HTTP-статус + тело:
  ```json
  { "code": "no_permission", "message": "Человекочитаемое описание", "details": { "field": "username" } }
  ```
  `details` опционален. Коды: `validation_error` (400), `invalid_credentials` (401), `invalid_token` (401), `no_permission` (403), `banned` (403), `not_found` (404), `conflict` (409), `rate_limited` (429), `server_error` (500).
- **Пагинация истории чата:** `GET /api/v1/channels/{id}/messages/?before=<id>&limit=50` — `before` опционален (вернуть сообщения с `id < before`), `limit` по умолчанию 50, максимум 100. Ответ: `{ "results": [Message, ...] }` в хронологическом порядке (по возрастанию `id`). Флаг `has_more` не обязателен в v1.
- **CORS (dev):** по умолчанию разрешены `http://localhost:5173`, `http://127.0.0.1:5173`; дополнительные origin (например, `https://<lan-ip>:8443`) — через env `CORS_ALLOWED_ORIGINS`.

---

## 2. REST API

### 2.1. Аутентификация

| Метод | Путь | Тело запроса | Ответ |
|---|---|---|---|
| POST | `/api/v1/auth/register/` | `{username, email, password}` | `201` `User` |
| POST | `/api/v1/auth/login/` | `{username, password}` | `200` `{access, refresh, user: User}` |
| POST | `/api/v1/auth/refresh/` | `{refresh}` | `200` `{access}` |
| POST | `/api/v1/auth/logout/` | `{refresh}` | `204` (refresh отзывается) |
| GET | `/api/v1/auth/me/` | — | `200` `User` |

`User`:
```json
{ "id": 1, "username": "alice", "display_name": "Alice", "email": "alice@example.com", "avatar": null, "created_at": "2026-12-24T12:00:00Z" }
```
`username` — 3–32 символа `[a-zA-Z0-9_.-]`, уникален; `password` — минимум 8 символов. `access` живёт `JWT_ACCESS_MINUTES` (по умолчанию 30 мин), `refresh` — `JWT_REFRESH_DAYS` (по умолчанию 7 дней).

### 2.2. Серверы (Guild)

| Метод | Путь | Назначение |
|---|---|---|
| GET | `/api/v1/servers/` | список доступных серверов |
| POST | `/api/v1/servers/` | создать сервер `{name, description?}` → `201` `Server` (создатель — владелец) |
| GET | `/api/v1/servers/{id}/` | `Server` |
| PATCH | `/api/v1/servers/{id}/` | изменить `{name?, description?, max_users?, icon?}` (нужно право `server.edit`) |
| DELETE | `/api/v1/servers/{id}/` | удалить сервер (владелец / `server.admin`) → `204` |
| GET | `/api/v1/servers/{id}/channels/` | дерево каналов `{ "results": [ChannelNode, ...] }` |
| POST | `/api/v1/servers/{id}/channels/` | создать канал `{name, kind, parent_id?, position?, max_users?, bitrate?}` → `201` `Channel` |
| GET | `/api/v1/servers/{id}/members/` | `{ "results": [Member, ...] }` |
| GET | `/api/v1/servers/{id}/roles/` | `{ "results": [Role, ...] }` |
| POST | `/api/v1/servers/{id}/roles/` | создать роль `{name, rank?, permissions: [string]}` → `201` `Role` |
| GET | `/api/v1/servers/{id}/bans/` | `{ "results": [Ban, ...] }` |
| POST | `/api/v1/servers/{id}/bans/` | `{user_id?, username?, reason?, expires_at?}` → `201` `Ban` |
| DELETE | `/api/v1/servers/{id}/bans/{ban_id}/` | разбан → `204` |
| GET | `/api/v1/servers/{id}/invites/` | `{ "results": [Invite, ...] }` |
| POST | `/api/v1/servers/{id}/invites/` | `{channel_id?, expires_at?, max_uses?}` → `201` `Invite` |
| POST | `/api/v1/invites/{code}/accept/` | вступить по приглашению → `200` `Server` |
| GET | `/api/v1/servers/{id}/audit-log/` | `{ "results": [AuditEntry, ...] }` (право `server.audit`) |

`Server`:
```json
{ "id": 1, "name": "Golos LAN", "description": "", "owner_id": 1, "max_users": 50, "icon": null, "is_public": true, "created_at": "2026-12-24T12:00:00Z", "member_role": "owner" }
```
`member_role` (необязательное, для клиента) — строковое описание роли текущего пользователя (`"owner"|"admin"|"member"`).

`Channel`:
```json
{ "id": 10, "server_id": 1, "parent_id": null, "name": "Общий", "kind": "voice", "position": 0, "max_users": 8, "bitrate": 64000, "is_default": false, "created_at": "2026-12-24T12:00:00Z" }
```
`kind`: `"voice" | "text" | "category"`. `ChannelNode` = `Channel` + `"children": [ChannelNode, ...]` (для `category`) или `"children": []`.

`Member`:
```json
{ "user_id": 2, "username": "bob", "display_name": "Bob", "nickname": null, "role_ids": [3], "joined_at": "2026-12-24T12:00:00Z", "online": true }
```

`Role`:
```json
{ "id": 3, "name": "Member", "rank": 10, "permissions": ["channel.join", "text.send", "voice.speak"], "color": null }
```

`Ban`: `{ "id": 5, "user_id": 2, "username": "bob", "reason": "spam", "expires_at": null, "created_by": 1, "created_at": "..." }`.

`Invite`: `{ "code": "ab12cd34", "server_id": 1, "channel_id": 10, "expires_at": null, "max_uses": null, "uses": 0, "created_by": 1 }`.

`AuditEntry`: `{ "id": 1, "actor_id": 1, "action": "member.kick", "target_type": "user", "target_id": 2, "meta": {}, "ts": "..." }`.

### 2.3. Каналы и сообщения

| Метод | Путь | Назначение |
|---|---|---|
| GET | `/api/v1/channels/{id}/` | `Channel` |
| PATCH | `/api/v1/channels/{id}/` | изменить `{name?, parent_id?, position?, max_users?, bitrate?}` (право `channel.edit`) |
| DELETE | `/api/v1/channels/{id}/` | удалить канал (право `channel.delete`) → `204` |
| GET | `/api/v1/channels/{id}/messages/` | история текстового чата (см. §1) |
| POST | `/api/v1/channels/{id}/messages/` | отправить сообщение `{text}` → `201` `Message` (право `text.send`) |
| POST | `/api/v1/channels/{id}/voice-token/` | получить токен входа в голосовую комнату (см. §2.4) |
| POST | `/api/v1/channels/{id}/kick/` | `{user_id, reason?}` (право `client.kick`) → `204` |
| POST | `/api/v1/channels/{id}/ban/` | `{user_id, reason?, expires_at?}` (право `client.ban`) → `201` `Ban` |
| POST | `/api/v1/channels/{id}/mute/` | `{user_id, muted: bool, reason?}` (право `client.mute`) → `204` |

`Message`:
```json
{ "id": 101, "channel_id": 11, "author": { "id": 2, "username": "bob" }, "text": "Привет!", "ts": "2026-12-24T12:00:00Z" }
```

### 2.4. Токен голосовой комнаты (обязательный контракт)

`POST /api/v1/channels/{id}/voice-token/` (тело пустое или `{}`). Требуется право `channel.join` на канал; пользователь не в бане сервера.

Ответ `201`:
```json
{
  "voice_token": "eyJhbGciOiJIUzI1NiIs...",
  "expires_at": "2026-12-24T12:05:00Z",
  "channel_id": 10,
  "server_id": 1,
  "ws_url": "ws://localhost:8000/ws/signaling/",
  "ice_servers": [
    { "urls": ["stun:stun.l.google.com:19302"] }
  ]
}
```
- `voice_token` — короткоживущий (TTL `ROOM_TOKEN_TTL_SECONDS`, по умолчанию **300 с**), привязан к `user_id`, `channel_id`, `server_id`; передаётся только в WS-сообщении `join`.
- `ws_url` — абсолютный URL сигналинга; клиент добавляет `?token=<access_token>`. Если `ws_url` пуст, клиент строит URL от своего origin: `(location.origin http→ws/https→wss) + "/ws/signaling/"`.
- `ice_servers` — массив в формате WebRTC `RTCIceServer` (`urls` строка или массив; `username`/`credential` для TURN). Для LAN может быть `[]`. TURN-креденшлы короткоживущие, выдаются сервером.
- **Примечание:** путь `/api/v1/channels/{id}/voice-token/` — единственный в v1; путь `/api/v1/room-tokens/` из черновика плана не используется.

### 2.5. Права (каталог v1)

`channel.join`, `channel.create`, `channel.edit`, `channel.delete`, `text.send`, `voice.speak`, `priority_speaker`, `client.kick`, `client.ban`, `client.mute`, `client.move`, `server.edit`, `server.admin`, `server.audit`. Семантика и наследование — [architecture.md](architecture.md) §5. Формат проверки на сервере — единая функция `check_permission(user, permission, channel=None)`.

### 2.6. Служебное

`GET /healthz` → `200 {"status": "ok"}` (без префикса `/api/v1/`).

---

## 3. WebSocket-сигналинг

### 3.1. Подключение

```
ws(s)://<host>/ws/signaling/?token=<access_token>
```

- `token` — **access-токен JWT** (не room-token). Просроченный/неверный токен → закрытие с кодом **`4001`** без установления сессии.
- Бан пользователя → закрытие **`4003`**. Нормальное закрытие клиентом — `1000`. Внутренняя ошибка — `1011`.
- Один WebSocket на клиента; одна активная голосовая комната на соединение.
- **HEARTBEAT (application-level):** сервер шлёт `{"type":"ping","ts":<unix_ms>}` каждые 25 с; клиент отвечает `{"type":"pong"}`. Если от клиента нет никаких сообщений 60 с — сервер закрывает соединение с кодом `4000` (`idle_timeout`). Клиент считает соединение мёртвым, если не получил ничего 30 с, и переподключается (backoff 0,5 → 1 → 2 → 4 → 8 → 15 с + jitter ±20 %).
- **Grace-период голосовой сессии:** при обрыве WS участник остаётся в комнате 10 с; если за это время клиент переподключился и отправил `join` с тем же `channel_id`, сессия восстанавливается; иначе остальным рассылается `participant_left` (`reason: "timeout"`).

### 3.2. Обёртка сообщений

Каждое сообщение — JSON-объект с обязательным строковым полем `type`. Неизвестные `type` и лишние поля игнорируются. Пример: `{"type":"join","channel_id":10,"voice_token":"..."}`.

### 3.3. Клиент → сервер

| `type` | Поля | Назначение |
|---|---|---|
| `join` | `channel_id: int`, `voice_token: string` | войти в голосовую комнату канала (после получения `voice-token`); повторный `join` в течение grace-периода восстанавливает сессию (см. §3.5, п. 8) |
| `leave` | — | выйти из комнаты |
| `offer` | `sdp: string` | WebRTC offer клиента (первичный, `sendrecv` аудио, один m-line) |
| `answer` | `sdp: string` | ответ на renegotiation-offer SFU |
| `ice` | `candidate: IceCandidate \| null` | ICE-кандидат клиента (`null` — end-of-candidates); форма `IceCandidate` — см. ниже |
| `state_update` | `muted: bool`, `deafened: bool`, `speaking: bool` | состояние микрофона/звука/речи; слать при изменении и keepalive раз в 5 с |
| `chat` | `channel_id: int`, `text: string` | сообщение в текстовый чат (право `text.send`) |
| `pong` | — | ответ на `ping` |

**Форма `IceCandidate`** (обязательна для обеих сторон — и клиентов, и SFU):
```json
{ "candidate": "candidate:1 1 UDP 2130706431 192.168.1.10 54400 typ host", "sdpMid": "0", "sdpMLineIndex": 0, "usernameFragment": null }
```
- `candidate` — строка SDP-кандидата; `sdpMid` и `sdpMLineIndex` — `string | null` и `number | null` (передаются как есть из `RTCIceCandidate`/aiortc).
- `null` вместо объекта — end-of-candidates.
- **Буферизация кандидатов:** обе стороны обязаны буферизовать `ice`, пришедшие до `setRemoteDescription`/`setLocalDescription` соответствующего описания, и применять их после него. SFU обязан принимать кандидата к m-line, который ещё не согласован, не разрывая сессию (`addIceCandidate` после появления описания).

Пример `join`:
```json
{ "type": "join", "channel_id": 10, "voice_token": "eyJhbGciOiJIUzI1NiIs..." }
```

### 3.4. Сервер → клиент

| `type` | Поля | Назначение |
|---|---|---|
| `joined` | `room: string`, `peer_id: string`, `channel_id: int`, `participants: Participant[]`, `ice_servers?: RTCIceServer[]`, `track_map?: {[mid: string]: string}`, `resumed?: boolean` | успешный вход в комнату; `peer_id` — собственный id сессии; `participants` — все участники комнаты, включая себя; `resumed: true` — сессия восстановлена в grace-период (см. §3.5, п. 8) |
| `offer` | `sdp: string`, `track_map?: {[mid: string]: string}` | renegotiation-offer SFU (новый участник, изменение состава); `track_map` — резервный маппинг mid → peer_id |
| `answer` | `sdp: string` | ответ SFU на offer клиента |
| `ice` | `candidate: IceCandidate` | ICE-кандидат SFU в форме `IceCandidate` (см. §3.3); может приходить до `answer` — клиент буферизует |
| `participant_joined` | `id: string`, `username: string`, `muted: bool`, `deafened: bool`, `speaking: bool` | в комнату вошёл участник |
| `participant_left` | `id: string`, `reason?: "left" \| "timeout" \| "kicked" \| "banned"` | участник покинул комнату |
| `state_update` | `id: string`, `muted?: bool`, `deafened?: bool`, `speaking?: bool` | изменилось состояние участника (передаются только изменившиеся поля) |
| `chat` | `id: int`, `channel_id: int`, `from: {id: int, username: string}`, `text: string`, `ts: string` | новое сообщение в текстовом канале, на который подписан клиент |
| `channel_updated` | `channel: Channel` | канал создан/изменён/удалён (`deleted: true` в объекте при удалении) — для обновления дерева |
| `member_updated` | `member: Member` | изменился состав/роли участников сервера |
| `kicked` | `server_id: int`, `reason?: string` | текущего клиента кикнули — закрыть комнату и выйти с сервера |
| `banned` | `server_id: int`, `reason?: string`, `expires_at?: string` | текущего клиента забанили |
| `error` | `code: string`, `message: string`, `details?: object` | ошибка обработки сообщения/подключения |
| `ping` | `ts: int` | heartbeat |

`Participant`:
```json
{ "id": "a3f2c1d4", "user_id": 2, "username": "bob", "muted": false, "deafened": false, "speaking": false }
```
`id` — `peer_id` сессии; `user_id` — идентификатор пользователя (для сопоставления с REST). Сессия одного пользователя уникальна в комнате.

**Коды ошибок WS (`error.code`):** `invalid_message` (невалидный JSON/поля), `invalid_token` (просрочен access/voice_token), `voice_token_expired`, `no_permission`, `banned`, `channel_full`, `not_in_channel`, `already_in_channel`, `rate_limited`, `internal_error`.
После `error.code ∈ {invalid_token, voice_token_expired, no_permission, banned, channel_full}` голосовая сессия не создаётся (или завершается, если была), соединение остаётся открытым, если не указано иное.

### 3.5. Порядок установления голосового соединения

1. Клиент: `POST /api/v1/channels/{id}/voice-token/` → `{voice_token, expires_at, ws_url, ice_servers}`.
2. Клиент открывает WS `ws_url + "?token=" + access_token`, отправляет `join {channel_id, voice_token}`.
3. SFU проверяет токен и права, создаёт/находит комнату, отвечает `joined {room, peer_id, channel_id, participants, ice_servers}`; остальным участникам — `participant_joined`.
4. **Первичный offer — клиентский:** `addTransceiver('audio', {direction: 'sendrecv'})` (или `addTrack` локального аудиотрека) → `offer {sdp}` → SFU отвечает `answer {sdp}`; ICE-кандидаты идут сообщениями `ice` в обе стороны. ICE-кандидаты SFU могут прийти раньше `answer` — клиент буферизует их до `setRemoteDescription`. SFU обязан принимать `ice` клиента к ещё не согласованному m-line, не разрывая сессию.
5. **Renegotiation:** при появлении нового участника (и при изменении состава) SFU шлёт `offer {sdp}` всем существующим клиентам; клиент отвечает `answer {sdp}`. Правила: (а) существующие m-line и их `mid` **не меняются** между переговорами; (б) renegotiation-`offer` добавляет ровно по одному новому `audio` m-line на каждого нового участника (SFU не пересоздаёт m-line для уже добавленных треков); (в) клиентский `answer` зеркалит порядок m-line и `mid` из offer; (г) при коллизии offer'ов действует perfect negotiation: **клиент — polite** (при коллизии откатывает свой offer и принимает offer SFU), SFU — impolite.
6. **Маппинг трек ↔ участник (критично):** для каждого исходящего аудиотрека SFU ОБЯЗАН установить **`track.id = peer_id` источника и `stream.id = peer_id` источника** (msid). Клиент определяет участника по `event.track.id` / `event.streams[0].id`; это первичный механизм. `track_map: {"<mid>": "<peer_id>"}` в `joined` и renegotiation-`offer` — **резервный** механизм (best-effort); если `track.id`/`stream.id` не совпал с `peer_id`, клиент откладывает привязку трека до прихода `track_map` или `participant_joined` и не показывает «неизвестного участника». **Порядок сервер→клиент:** `participant_joined` отправляется **до** renegotiation-`offer`; если по техническим причинам offer ушёл раньше, сервер обязан прислать `participant_joined` (с финальным `id`) и/или `track_map` сразу после него.
7. **Уход:** клиент отправляет `leave`, останавливает локальный трек, закрывает `RTCPeerConnection`; остальным — `participant_left`. При `state_update {muted: true}` SFU прекращает ретрансляцию/клиент отключает трек (`track.enabled=false`), остальным рассылается `state_update`.
8. **Переподключение WS внутри grace-периода (10 с):** медиа (UDP/DTLS) идёт отдельно от WS и может пережить краткий обрыв. Если клиент переподключил WS и отправил `join {channel_id, voice_token}` в течение 10 с, SFU **сохраняет существующие `RTCPeerConnection` и очереди ретрансляции** и отвечает `joined {..., peer_id: <прежний>, resumed: true}`; клиент **не** создаёт новый `RTCPeerConnection` и **не** отправляет новый `offer`, а только продолжает `state_update`/приём `state_update` и `participant_*`. Если grace истёк — SFU закрывает сессию (остальным `participant_left {reason: "timeout"}`), клиент после реконнекта делает первичный `join` и полный новый offer. Для `resume` используется тот же `voice_token` (пока не истёк его TTL) либо новый, полученный повторным `POST …/voice-token/`.

### 3.6. Итоговая таблица для реализации (must)

| Вопрос | Решение v1 |
|---|---|
| Источник `ice_servers` | `POST /api/v1/channels/{id}/voice-token/` и `joined` |
| Инициатор offer | Первичный — клиент; renegotiation — SFU (offer), клиент отвечает `answer` |
| Роль при коллизии | Клиент — polite, SFU — impolite |
| Маппинг трека | `track.id = peer_id` И `stream.id = peer_id` (обязательно, первично); `track_map {mid: peer_id}` — резерв |
| Порядок сервер→клиент | `participant_joined` до renegotiation-`offer`; `mid` существующих m-line не меняются |
| Форма ICE | объект `IceCandidate {candidate, sdpMid, sdpMLineIndex, usernameFragment?}`, `null` = end-of-candidates; буферизация до описания — обязательна с обеих сторон |
| События вне комнаты | `channel_updated`, `member_updated`, `kicked`, `banned` в том же WS |
| `state_update` | при изменении + keepalive раз в 5 с; сервер шлёт только изменившиеся поля |
| Переподключение | grace 10 с: `join` → `joined {resumed: true, peer_id}` без нового PC/offer; после grace — новая сессия и новый offer; новый `voice_token` — повторным `POST …/voice-token/` |
| Ошибки | REST `{code, message, details?}`; WS `{type:"error", code, message}` |
| История чата | `?before=<id>&limit=50`, по возрастанию `id` |
| CORS dev | `http://localhost:5173`, `http://127.0.0.1:5173`; остальное — env `CORS_ALLOWED_ORIGINS` |
| WS-токен | access JWT в query `?token=`; `voice_token` — только в `join` |
| `voice-token` endpoint | `POST /api/v1/channels/{id}/voice-token/` |

---

## 4. Версионирование и изменения

- Текущая версия: **`v1`**; клиенты передают `CONTRACT_VERSION = 1` в типах/документации.
- Обратно совместимые расширения (новые необязательные поля, новые `type` для событий) допускаются в пределах `v1`; клиенты обязаны игнорировать неизвестное.
- Несовместимые изменения — только `v2` и только через issue с меткой `contract` + подтверждение обеих сторон + обновление этого файла.

## 5. Открытые вопросы (не блокируют v1)

1. Выход в интернет и coturn — Фаза 2 (в v1 `ice_servers` может быть пустым для LAN).
2. Целевое число участников в комнате — уточняется владельцем (по умолчанию 8, см. `max_users` канала).
3. Публикация Android-приложения в RuStore/Google Play.
