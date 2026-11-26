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

## Тесты

Приложение — 82 теста, без сервера и без устройства:

```bash
cd app
flutter test
```

- `validators_test.dart` — правила полей форм;
- `repositories_test.dart` — mock-репозитории и состояние Riverpod;
- `api_client_test.dart`, `rest_repositories_test.dart` — HTTP-клиент и
  REST-репозитории на подменённом адаптере Dio: разбор JSON, коды ошибок
  шаблона, токен, загрузка фото;
- `offline_test.dart` — кэш на устройстве, восстановление сессии без сети,
  плашка «Нет соединения»;
- `widget_test.dart` — сценарии на экранах: вход, навигация, поиск, бронь,
  отмена, публикация, ошибки сервера.

Backend — сквозная проверка API на запущенном сервере (только стандартная
библиотека Python):

```bash
cd dotnet
python tests/api_smoke.py http://localhost:8080
```

## Релизная сборка

APK под каждую архитектуру, код Dart обфусцирован, символы для расшифровки
стека ошибок остаются в `build/symbols` (в репозиторий не попадают):

```bash
cd app
flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/symbols --dart-define=API_URL=http://10.0.2.2:8081
```

Результат — `app/build/app/outputs/flutter-apk/`: `app-arm64-v8a-release.apk`
для современных телефонов (~18 МБ), `app-x86_64-release.apk` для эмулятора.
`API_URL` вшивается при сборке: для телефона в той же Wi-Fi сети укажите
IP компьютера, например `http://192.168.1.10:8081`, и разрешите `dotnet`
в брандмауэре Windows для частной сети.

Подпись. Без своего ключа релиз подписывается отладочным — ставится на
эмулятор и телефон, но не в магазин. Свой ключ создаётся один раз:

```bash
keytool -genkey -v -keystore carpool-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias carpool
```

Файл ключа кладётся в `app/android/app/`, рядом в `app/android/key.properties`:

```
storeFile=carpool-release.jks
storePassword=<пароль>
keyAlias=carpool
keyPassword=<пароль>
```

Оба файла перечислены в `.gitignore` и в репозиторий не попадают;
`build.gradle.kts` подхватывает ключ сам, если `key.properties` есть.

Backend для демонстрации без исходников:

```bash
cd dotnet
dotnet publish -c Release -o publish
```

Запуск — `publish/PamBackend.exe` (порт и секрет JWT — переменные `PORT`
и `JWT_SECRET`; для показа задайте свой `JWT_SECRET`, а не значение по
умолчанию).

## Структура

```
app/      Flutter-приложение
dotnet/   backend: шаблон курса, расширенный сущностями CarPool
```
