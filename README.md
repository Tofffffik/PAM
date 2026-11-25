# CarPool

Мобильное приложение студенческого райдшеринга: водитель публикует маршрут с
временем выезда, числом мест и ценой, пассажиры бронируют места.

**Стек:** Flutter (клиент), шаблон курса на .NET 9 — Minimal API + SQLite (backend), JWT.

## Документы

| Файл | О чём |
|------|-------|
| [SPEC.md](./SPEC.md) | Экраны, модель данных, endpoint-ы, правила валидации |
| [DESIGN.md](./DESIGN.md) | Цвета, типографика, компоненты, тексты интерфейса |
| [PLAN.md](./PLAN.md) | Порядок разработки по этапам L1–L6 |

## Запуск

Приложение:

```bash
cd app
flutter pub get
flutter run
```

Backend (шаблон курса на .NET 9, Minimal API + SQLite):

```bash
cd dotnet
dotnet run
```

API поднимается на `http://localhost:8080`, при первом запуске создаётся база
с демо-данными (аккаунт `andrei.munteanu@student.utm.md` / `Demo1234`).
Подробнее — [dotnet/README.md](./dotnet/README.md).

Если порт 8080 уже занят другим сервером (например, backend-ом другой
лабораторной), сервер упадёт с ошибкой «address already in use», а `/health`
ответит чужой сервер. Тогда запустите на другом порту — в PowerShell
`$env:PORT = '8081'; dotnet run` — и передайте его же приложению в `API_URL`.

Приложение с backend-ом — адрес API передаётся при запуске (без него
приложение работает на встроенных mock-данных):

```bash
cd app
flutter run --dart-define=API_URL=http://10.0.2.2:8080
```

`10.0.2.2` — это компьютер, видимый из эмулятора Android; для Windows,
браузера и iOS-симулятора — `http://localhost:8080`.

## Структура

```
app/      Flutter-приложение
dotnet/   backend: шаблон курса, расширенный сущностями CarPool
```
