# .NET + Minimal API — portul C#

Portul .NET al backend-șablonului PAM. Implementează exact
[`../openapi.yaml`](../openapi.yaml); vezi README-ul șablonului
(`../README_RO.md` / `_RU` / `_EN`) pentru contract și reguli.

## Pornire

```bash
dotnet run
```

Atât. Pachetele NuGet se restaurează automat, iar `app.db` (SQLite) și
folderul `uploads/` se creează automat la prima pornire. Cerință: .NET SDK 9
(`dotnet --version`).

- Env: `PORT` (implicit 8080), `JWT_SECRET` (implicit `dev-secret-change-me`).
  `PORT` câștigă întotdeauna — URL-ul e forțat din cod (`app.Run(...)` în
  `Program.cs`), deci `ASPNETCORE_URLS` sau `launchSettings.json` nu îl pot
  suprascrie.
- Upload-urile sunt limitate la 5 MB per fișier (`POST /files` răspunde 400
  `VALIDATION_ERROR` peste limită). Setările implicite — CORS deschis,
  secretul JWT de dev, limita de 5 MB — sunt pentru laborator, nu pentru
  producție.
- Descărcările (`GET /files/{id}`) pleacă cu `Content-Disposition: attachment`
  și `Content-Security-Policy: default-src 'none'; sandbox`: oricine poate
  încărca `text/html` sau `image/svg+xml`, iar fără aceste antete un link
  deschis direct în browser ar rula scriptul atacatorului pe originea API-ului
  (stored XSS). `Image.network`/`<img>` ignoră ambele antete, deci afișarea
  imaginilor în laborator nu se schimbă — dar șablonul rămâne o configurație
  de laborator, nu de producție.

## Verificarea contra contractului

```bash
# cu serverul pornit:
cd ../conformance
dart pub get
dart run bin/conformance.dart --base-url http://localhost:8080
```

## Structura

```
Program.cs — pornire: env, toate rutele, middleware (erori, CORS)
Db.cs      — schema SQLite, aplicată automat la pornire + helperul Cmd()
Auth.cs    — register/login/me, parole PBKDF2, JWT (HS256, scris de mână)
Notes.cs   — entitatea-exemplu: CRUD + paginare + căutare
Files.cs   — upload multipart, download binar
Errors.cs  — formatul standard de eroare + middleware-ul global de erori
```

Fără controllere MVC și fără EF Core: rute Minimal API și SQL parametrizat
prin `Microsoft.Data.Sqlite` — fiecare interogare rămâne vizibilă în cod.

Parolele sunt hash-uite cu PBKDF2-HMAC-SHA256 (100k iterații, salt aleatoriu)
prin `Rfc2898DeriveBytes.Pbkdf2` din BCL — niciun pachet extern; formatul
stocat este `iterații:salt:hash` (identic cu referința Dart). JWT-ul este
implementat manual (~40 de linii în `Auth.cs`), ca să vezi exact ce este un
token — fără pachetele `JwtBearer`/`System.IdentityModel`, deci și fără
capcana lor `MapInboundClaims`, care redenumește pe tăcute claim-ul `sub`.

Corpurile JSON invalide devin 400 `VALIDATION_ERROR` (nu 500): legarea
parametrilor aruncă excepție (`ThrowOnBadRequest`, în `Program.cs`), iar
middleware-ul din `Errors.cs` o transformă în formatul standard de eroare.

## Adaugă-ți propria entitate

`Notes.cs` este șablonul — copiază-l:

1. Adaugă un `CREATE TABLE` pentru entitatea ta în `Db.cs` (cu o coloană
   `user_id` dacă aparține unui utilizator).
2. Copiază `Notes.cs` în, de exemplu, `Recipes.cs`; redenumește tabelul,
   recordurile și câmpurile JSON.
3. Înregistrează noile rute în `Program.cs`, lângă grupul `/notes`
   (păstrează `.AddEndpointFilter(Auth.RequireAuth)` pe grup).
4. Repornește, testează cu `curl` sau cu aplicația ta Flutter, apoi rulează
   din nou suita de conformitate ca să confirmi că contractul de bază încă
   trece.

---

## CarPool: что добавлено к шаблону (RU)

Шаблон расширен сущностями темы CarPool. Вход по JWT, `/me`, загрузка файлов,
пагинация `{items, page, limit, total}` и формат ошибок
`{"error": {"code", "message"}}` — из шаблона без изменений.

| Файл | Что делает |
|---|---|
| `Routes.cs` | маршруты водителей: список с фильтрами и пагинацией, CRUD |
| `Bookings.cs` | брони пассажиров: создание в транзакции, список своих, отмена |
| `Users.cs` | публичный профиль водителя, фото профиля |
| `Seed.cs` | демо-данные при первом запуске на пустой базе |

### Эндпоинты (все — с `Authorization: Bearer <token>`)

| Метод и путь | Ответ |
|---|---|
| `GET /routes?page&limit&from&to&departFrom&departTo&seatsOnly&maxPrice&mine` | `{items, page, limit, total}`, по времени выезда |
| `GET /routes/{id}` | маршрут: `driverId`, `driverName`, `seatsTotal`, `seatsTaken`, `freeSeats`, … |
| `POST /routes` `{fromCity, toCity, departureAt, seatsTotal, price}` | 201 маршрут |
| `PUT /routes/{id}` / `DELETE /routes/{id}` | только водитель: 200 / 204, чужой — 403 |
| `GET /bookings?page&limit&status` | свои брони, новые первыми, с маршрутом |
| `POST /bookings` `{routeId, seats}` | 201 бронь |
| `POST /bookings/{id}/cancel` | 200, статус `cancelled`, запись остаётся |
| `GET /users/{id}` | `{id, name, avatarUrl}` — без почты |
| `PUT /me/avatar` `{fileId}` | фото профиля из своей загрузки `POST /files` |

`departureAt` — ISO-8601 со смещением (`2026-11-27T17:40:00+02:00`); хранится
в UTC. `departFrom`/`departTo` — границы дня в часовом поясе клиента.

### Коды ошибок сверх шаблона

| Код | Статус | Когда |
|---|---|---|
| `FORBIDDEN` | 403 | изменить или удалить чужой маршрут |
| `OWN_ROUTE` | 409 | водитель бронирует свой маршрут |
| `ROUTE_DEPARTED` | 409 | рейс уже уехал |
| `NOT_ENOUGH_SEATS` | 409 | мест меньше, чем просят; `details.seatsLeft` — сколько осталось |
| `ROUTE_HAS_BOOKINGS` | 409 | удалить маршрут с активными бронями |

Свободные места не хранятся — каждый запрос считает их из активных броней.
Бронь пишется в транзакции `BEGIN IMMEDIATE`: подсчёт мест и вставка идут под
одной блокировкой, последнее место не достанется двоим.

### Демо-данные

При первом запуске на пустой базе создаются 4 пользователя, 10 маршрутов и
11 броней. Пароль у всех — `Demo1234`, основной аккаунт —
`andrei.munteanu@student.utm.md`. Время выезда отсчитывается от момента
запуска: перед демонстрацией удалите `app.db` и перезапустите сервер.
`SEED=0` — запуск без демо-данных.
