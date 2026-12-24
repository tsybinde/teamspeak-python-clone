# Уточнения контракта: Агент 2 ↔ Агент 1 (C-07)

- **Дата:** 2026-12-24
- **Основание:** `docs/agent-2-clients.md` §3.2 (9 вопросов), `docs/architecture.md` §4
- **Источник истины:** `docs/api-contract.md` v1 (`frozen`, `CONTRACT_VERSION = 1`, дата 2026-12-24)
- **Итог:** все 9 вопросов закрыты контрактом — статус **`agreed`**; открытых вопросов нет.
- **Влияние на реализацию:** типы C-10 (`src/api/types.ts`) и C-15 (`src/signaling/messages.ts`) строятся строго по `docs/api-contract.md` v1. Отклонения от черновика §3.3 плана (форма `ice`, новые события и поля) учтены ниже.

---

## 1. Откуда клиент берёт `ice_servers` (STUN/TURN)?

- **Вопрос / предложение Агента 2:** ответ `POST /channels/{id}/voice-token/` вида `{voice_token, expires_at, ws_url, ice_servers[]}`, TURN-креденшлы короткоживущие.
- **Статус:** `agreed`
- **Решение по контракту** (`api-contract.md` §2.4, §3.4, §3.6): `ice_servers` возвращается в `POST /api/v1/channels/{id}/voice-token/` (обязательное поле, для LAN может быть `[]`) и дублируется в `joined.ice_servers`. Формат — `RTCIceServer` (`urls` строка или массив; `username`/`credential` для TURN). Путь `/api/v1/room-tokens/` из черновика плана не используется.
- **Тип/пример:**
  ```ts
  interface VoiceTokenResponse {
    voice_token: string;
    expires_at: string;        // ISO 8601 UTC
    channel_id: number;
    server_id: number;
    ws_url: string;            // абсолютный ws(s):// URL; пусто — строить от location.origin
    ice_servers: RTCIceServer[];
  }
  ```
  ```json
  {
    "voice_token": "eyJhbGciOiJIUzI1NiIs...",
    "expires_at": "2026-12-24T12:05:00Z",
    "channel_id": 10,
    "server_id": 1,
    "ws_url": "ws://localhost:8000/ws/signaling/",
    "ice_servers": [{ "urls": ["stun:stun.l.google.com:19302"] }]
  }
  ```

## 2. Кто инициирует offer?

- **Вопрос / предложение:** первичный offer — клиент (`sendrecv` аудио, один m-line); renegotiation-offer — SFU; клиент polite.
- **Статус:** `agreed`
- **Решение по контракту** (§3.5 п. 4–5, §3.6): первичный `offer` — клиент (`addTransceiver('audio', {direction:'sendrecv'})`); SFU отвечает `answer`. При появлении нового участника SFU шлёт renegotiation-`offer` всем существующим клиентам, клиент отвечает `answer`; `mid` существующих m-line не меняются; при коллизии клиент — **polite** (откатывает свой offer, принимает offer SFU), SFU — **impolite**.
- **Тип/пример:**
  ```ts
  // клиент → сервер
  { "type": "offer", "sdp": "v=0\r\no=- ..." }
  // клиент → сервер (ответ на offer SFU)
  { "type": "answer", "sdp": "v=0\r\no=- ..." }
  // сервер → клиент
  { "type": "offer", "sdp": "v=0\r\no=- ...", "track_map": { "1": "peer-bob" } }
  ```

## 3. Как сопоставить входящий трек и участника?

- **Вопрос / предложение:** `stream.id = peer_id` (msid) или `track_map: {mid: peer_id}` в `joined`/`offer`.
- **Статус:** `agreed`
- **Решение по контракту** (§3.5 п. 6, §3.6): **первичный** механизм — SFU обязан установить `track.id = peer_id` и `stream.id = peer_id` источника; клиент определяет участника по `event.track.id` / `event.streams[0].id`. **Резервный** механизм — `track_map: { "<mid>": "<peer_id>" }` в `joined` и renegotiation-`offer` (best-effort). `participant_joined` приходит **до** renegotiation-`offer`. Если трек не удалось привязать — клиент откладывает привязку до `track_map`/`participant_joined` и не показывает «неизвестного участника».
- **Тип/пример:**
  ```ts
  type TrackMap = Record<string, string>; // mid → peer_id
  // pc.ontrack:
  //   const peerId = event.track.id || event.streams[0]?.id || trackMap[event.transceiver?.mid ?? ''];
  ```

## 4. Приходят ли события вне голосового канала?

- **Вопрос / предложение:** минимум `channel_created/updated/deleted`, `member_updated`, `kicked`, `banned` в том же WS.
- **Статус:** `agreed`
- **Решение по контракту** (§3.4, §3.6): в том же WS приходят `channel_updated` (`{channel: Channel}`, при удалении `channel.deleted === true`; одно событие на создание/изменение/удаление вместо трёх), `member_updated` (`{member: Member}`), `kicked` (`{server_id, reason?}`), `banned` (`{server_id, reason?, expires_at?}`). REST-поллинг как fallback не обязателен.
- **Тип/пример:**
  ```json
  { "type": "channel_updated", "channel": { "id": 12, "server_id": 1, "parent_id": 10, "name": "Новый", "kind": "voice", "position": 1, "max_users": 8, "bitrate": 64000, "is_default": false, "created_at": "2026-12-24T12:00:00Z", "deleted": false } }
  { "type": "member_updated", "member": { "user_id": 2, "username": "bob", "display_name": "Bob", "nickname": null, "role_ids": [3], "joined_at": "2026-12-24T12:00:00Z", "online": true } }
  { "type": "kicked", "server_id": 1, "reason": "spam" }
  { "type": "banned", "server_id": 1, "reason": "spam", "expires_at": null }
  ```

## 5. Ограничения `state_update` и heartbeat

- **Вопрос / предложение:** клиент шлёт `speaking` только при изменении + keepalive раз в 5 с; сервер нормализует и рассылает `{id, muted, deafened, speaking}`.
- **Статус:** `agreed`
- **Решение по контракту** (§3.3, §3.4, §3.1): клиент → сервер: `{type:'state_update', muted, deafened, speaking}` при каждом изменении **и keepalive раз в 5 с**; сервер → клиент: `{type:'state_update', id, muted?, deafened?, speaking?}` — только изменившиеся поля. Дополнительно введён heartbeat: сервер шлёт `{type:'ping', ts}` каждые 25 с, клиент отвечает `{type:'pong'}`; клиент считает соединение мёртвым после 30 с тишины; сервер закрывает соединение `4000` (`idle_timeout`), если от клиента нет сообщений 60 с.
- **Тип/пример:**
  ```ts
  // клиент → сервер
  { "type": "state_update", "muted": false, "deafened": false, "speaking": true }
  // сервер → клиент
  { "type": "state_update", "id": "a3f2c1d4", "speaking": true }
  // heartbeat
  { "type": "ping", "ts": 1798103600000 }   // сервер → клиент
  { "type": "pong" }                        // клиент → сервер
  ```

## 6. Переподключение и срок жизни `voice_token`

- **Вопрос / предложение:** `voice_token` живёт 5 мин; нужен способ получить новый; grace-период обрыва WS 10–15 с.
- **Статус:** `agreed`
- **Решение по контракту** (§2.4, §3.1, §3.5 п. 8, §3.6): TTL `voice_token` — 300 с (`ROOM_TOKEN_TTL_SECONDS`); новый токен — повторным `POST /api/v1/channels/{id}/voice-token/` (отдельного WS-способа нет). Grace-период — **10 с**: если клиент переподключил WS и отправил `join {channel_id, voice_token}` с тем же (или новым) токеном, SFU сохраняет `RTCPeerConnection` и отвечает `joined {..., peer_id: <прежний>, resumed: true}`; клиент **не** создаёт новый PC и **не** шлёт новый offer. После истечения grace — новая сессия, полный `join` + новый offer; остальным приходит `participant_left {reason: "timeout"}`. Коды закрытия WS: `4001` — истёк/неверен access-токен (обновить по REST и переподключиться), `4003` — бан (не ретраить), `4000` — idle_timeout (переподключиться), `1011` — внутренняя ошибка, `1000` — нормальное закрытие. Backoff: 0,5 → 1 → 2 → 4 → 8 → 15 с + jitter ±20 %.
- **Тип/пример:**
  ```json
  { "type": "joined", "room": "channel-10", "peer_id": "a3f2c1d4", "channel_id": 10, "participants": [], "resumed": true }
  ```

## 7. Точный состав `joined` и `Participant`

- **Вопрос / предложение:** `{room, peer_id, participants:[{id, username, muted, deafened, speaking}], ice_servers?}`.
- **Статус:** `agreed`
- **Решение по контракту** (§3.4): `joined` = `{room, peer_id, channel_id, participants: Participant[], ice_servers?, track_map?, resumed?}`; `participants` включает себя; `Participant` = `{id, user_id, username, muted, deafened, speaking}` (добавлен `user_id` для сопоставления с REST).
- **Тип/пример:**
  ```ts
  interface Participant {
    id: string;        // peer_id сессии
    user_id: number;
    username: string;
    muted: boolean;
    deafened: boolean;
    speaking: boolean;
  }
  interface JoinedMessage {
    type: 'joined';
    room: string;
    peer_id: string;
    channel_id: number;
    participants: Participant[];
    ice_servers?: RTCIceServer[];
    track_map?: Record<string, string>;
    resumed?: boolean;
  }
  ```

## 8. Формат ошибок и пагинация истории

- **Вопрос / предложение:** HTTP `{code, message, details?}`; WS `error {code, message}` с кодами `invalid_token, no_permission, banned, channel_full, voice_token_expired, rate_limited`; история `?before=<id>&limit=50`.
- **Статус:** `agreed` (уточнено: в WS `error` добавлено опциональное `details`; набор кодов расширен)
- **Решение по контракту** (§1, §3.4):
  - REST: HTTP-статус + `{code, message, details?}`; коды: `validation_error` (400), `invalid_credentials` (401), `invalid_token` (401), `no_permission` (403), `banned` (403), `not_found` (404), `conflict` (409), `rate_limited` (429), `server_error` (500).
  - WS: `{type:'error', code, message, details?}`; коды: `invalid_message`, `invalid_token`, `voice_token_expired`, `no_permission`, `banned`, `channel_full`, `not_in_channel`, `already_in_channel`, `rate_limited`, `internal_error`.
  - История: `GET /api/v1/channels/{id}/messages/?before=<id>&limit=50` (`limit` по умолчанию 50, максимум 100), ответ `{ "results": [Message, ...] }` в хронологическом порядке (по возрастанию `id`); `has_more` не обязателен.
- **Тип/пример:**
  ```json
  { "code": "no_permission", "message": "Нет права channel.join", "details": { "permission": "channel.join" } }
  { "type": "error", "code": "voice_token_expired", "message": "Токен комнаты истёк" }
  { "results": [ { "id": 101, "channel_id": 11, "author": { "id": 2, "username": "bob" }, "text": "Привет!", "ts": "2026-12-24T12:00:00Z" } ] }
  ```

## 9. CORS для dev

- **Вопрос / предложение:** разрешить origins `http://localhost:5173`, `https://<lan-ip>:8443` в dev-профиле.
- **Статус:** `agreed` (частично через env — см. решение)
- **Решение по контракту** (§1): по умолчанию разрешены `http://localhost:5173` и `http://127.0.0.1:5173`; дополнительные origin (в т. ч. `https://<lan-ip>:8443`) добавляются через переменную окружения сервера `CORS_ALLOWED_ORIGINS`. Со стороны клиента: dev-прокси Vite (`/api` → `http://localhost:8000`) обходит CORS для `localhost:5173`; при прямом обращении с LAN-IP на `https://<lan-ip>:8443` Агенту 1 нужно добавить этот origin в `CORS_ALLOWED_ORIGINS` (зафиксировано в `docs/environment-report.md`, LAN-IP `192.168.31.176`).
- **Пример (env сервера, Агент 1):**
  ```text
  CORS_ALLOWED_ORIGINS=https://192.168.31.176:8443,http://localhost:5173,http://127.0.0.1:5173
  ```

---

## Сводка

| № | Тема | Статус | Ключевое решение контракта v1 |
|---|---|---|---|
| 1 | `ice_servers` | agreed | `voice-token` и `joined`; TURN-креды от сервера |
| 2 | Инициатор offer | agreed | первичный — клиент; renegotiation — SFU; клиент polite |
| 3 | Трек ↔ участник | agreed | `track.id = peer_id`, `stream.id = peer_id`; `track_map` — резерв |
| 4 | События вне комнаты | agreed | `channel_updated`, `member_updated`, `kicked`, `banned` в WS |
| 5 | `state_update` | agreed | при изменении + keepalive 5 с; ping/pong 25 с; таймаут клиента 30 с |
| 6 | Переподключение | agreed | grace 10 с, `resumed: true`; новый токен — повторный POST `voice-token` |
| 7 | Состав `joined` | agreed | `{room, peer_id, channel_id, participants, ice_servers?, track_map?, resumed?}`; `Participant` с `user_id` |
| 8 | Ошибки и пагинация | agreed | REST `{code, message, details?}`, WS `error {code, message, details?}`, `?before=<id>&limit=50` → `results` по возрастанию `id` |
| 9 | CORS dev | agreed | `localhost:5173`, `127.0.0.1:5173` по умолчанию; LAN-origin — через `CORS_ALLOWED_ORIGINS` |

**Открытых пунктов нет.** Для C-10/C-15 важно использовать форму `ice` из контракта (объект `IceCandidate {candidate, sdpMid, sdpMLineIndex, usernameFragment?}`, `null` — end-of-candidates) и буферизацию ICE до `setRemoteDescription` — это отличие от черновика §3.3 плана (`RTCIceCandidateInit`).
