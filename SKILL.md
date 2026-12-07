---
name: udec-build-deploy
description: Сборка, установка и диагностика децентрализованного мессенджера udec на Windows и Linux. Использовать, когда нужно собрать проект, выкатить установщик, проверить прямой P2P-канал или понять, почему сообщения или голос не идут.
---

# udec: сборка, выкатка, диагностика

Проект: `udec` — P2P-мессенджер (сообщения + голос) на .NET, каталог участников на PostgreSQL
(Supabase). Решение: `Udec.slnx`, проекты `Udec.Core`, `Udec.Crypto`, `Udec.Storage`,
`Udec.Catalog`, `Udec.Net`, `Udec.Audio`, `Udec.App` (интерфейс на Avalonia).
Сборка ведётся SDK 10.0.401; целевые фреймворки `net8.0` и `net10.0` (многоцелевость через
`Directory.Build.props`, версии пакетов в `Directory.Packages.props`).

Важно: в проекте `TreatWarningsAsErrors=true`. Предупреждение ломает сборку, поэтому любой
новый код обязан собираться без предупреждений.

## 1. Сборка и тесты

```powershell
cd 'E:\qwen DeC'
dotnet build Udec.slnx -c Release            # ожидаем: ошибок 0, предупреждений 0
dotnet test Udec.slnx -c Release --no-build  # зелёные: Udec.Core.Tests (25), Udec.Storage.Tests (15)
```

Тесты `Udec.Net.Tests` и `Udec.Catalog.Tests` требуют внешнего PostgreSQL и в обычной сборке
пропускаются (среда сообщает «нет доступных тестов») — это ожидаемое состояние, а не поломка.

## 2. Выкатка Windows

Порядок шагов (каждый шаг обязателен, пропуск даёт устаревшую копию в `C:\DeC`):

```powershell
# 1. Публикация автономной сборки
dotnet publish src\Udec.App\Udec.App.csproj -c Release -f net10.0 -r win-x64 `
  --self-contained true -o 'E:\qwen DeC\publish\relN'

# 2. Файлы приложения получают имя udec.* (оболочка запуска ищет udec.dll)
#    копируются Udec.App.exe/.dll/.deps.json/.runtimeconfig.json/.pdb -> udec.*
#    плюс catalog.json (218 байт, настройки каталога) из C:\DeC

# 3. Обновление папки с исходными материалами установщика
Copy-Item -Path $pub\* -Destination 'C:\Users\<user>\Desktop\DeC\bin' -Recurse -Force

# 4. Перезаписьpayload установщика (плоские имена внутри архива!)
#    ZipFile::Open(payload.zip,'Update') -> entry.Delete() -> CreateEntryFromFile
# 5. Пересборка установщика (артефакт называется udec-setup.exe)
Remove-Item 'installer\setup\bin','installer\setup\obj','installer\out' -Recurse -Force
dotnet publish installer\setup\Setup.csproj -c Release -f net10.0-windows -o 'E:\qwen DeC\installer\out'

# 6. Тихая установка на своё же machine
Stop-Process -Name udec -Force -ErrorAction SilentlyContinue
Start-Process 'installer\out\udec-setup.exe' -ArgumentList '/target:C:\DeC','/silent','/norun' -Wait
```

Контроль: даты `C:\DeC\udec.exe` и `C:\DeC\Udec.Net.dll` должны совпадать со временем сборки.
Проверка, что архив установщика полный: список записей `payload.zip` обязан совпадать со списком
файлов `publish\relN` (265 файлов программы + `КАК ЗАПУСТИТЬ.txt` + `uninstall.ps1`).

## 3. Выкатка Linux

```powershell
dotnet publish src\Udec.App\Udec.App.csproj -c Release -f net10.0 -r linux-x64 `
  --self-contained true -p:InvariantGlobalization=true -o 'E:\qwen DeC\publish\linuxN'
```

Потом: удалить `.pdb`, сделать копии `Udec.App` -> `udec`, `Udec.App.deps.json` -> `udec.deps.json`,
`Udec.App.runtimeconfig.json` -> `udec.runtimeconfig.json`, **не удаляя** оригиналы `Udec.App.*`
(оболочка запуска Linux вшита с именем `Udec.App.dll`), положить `catalog.json`, уложить в папку
`udec/` и архивировать **через `ZipFile::Open($zip,'Create')` и `CreateEntry("udec/...")`**:
`Compress-Archive` пишет обратные слеши, и на Linux такая распаковка даёт файлы с `\` в имени
вместо папок. Файлу `udec` выставить флаг исполнения: `entry.ExternalAttributes = [int]0x81ED0000`.

## 4. Диагностика

- Журнал: `%APPDATA%\udec\logs\udec-YYYYMMDD.log` (новый файл каждый день).
- Самопроверка интерфейса: `udec.exe window`, результат в `%APPDATA%\udec\selftest.txt`
  (ожидаемое финальное сообщение «ok: настройки открываются, страницы переключаются»).
- Самопроверка голоса: `udec rtcloop`, результат в `%APPDATA%\udec\rtcselftest.txt`
  (ожидаемо «ok: голос идёт через WebRTC», ~45 кадров за 2,5 с, адреса host + srflx).
- Состояние сети: `C:\DeC\udec.exe netinfo` — что показал STUN, какой адрес публикуется в каталог.
- Строк статуса в окне: `прямой канал: Direct / nat=... / public=[...]:порт — прямой UDP`
  означает, что как минимум с одним узлом пройден `HELLO`/`HELLO_ACK`, то есть UDP-путь
  двусторонний и подтверждён криптографически.

Ключевые строки журнала для сообщений:

| Строка | Значение |
| --- | --- |
| `MSG <id> pushed to N peer(s)` | сообщение ушло узлам напрямую по UDP |
| `MSG <id>: stored locally, no reachable peer yet (it will sync on connect)` | прямых адресов нет, запись уйдёт при рукопожатии |
| `MSG from the mailbox ignored: ...` | письмо из ящика отброшено (переписка идёт мимо ящика) |
| `link: Direct ...` | хотя бы с одним узлом установлен прямой UDP-канал |

## 5. Известные ловушки

- Флаг `TransitForMessages` в `src\Udec.App\Workspace.cs` (`false` = переписка не кладётся в ящик).
  Объявлен как `static readonly bool`, а не `const`: при `const false` включается анализ
  недостижимости, CS0162 превращается в ошибку из-за `TreatWarningsAsErrors`.
- Подписи RTC между разными сборками несовместимы: участники должны быть на одной сборке.
- `Copy-Item -LiteralPath (Join-Path $pub '*')` ничего не копирует — нужен `-Path`.
- Консоль Windows портит кириллицу в выводе программ — это только отображение, файл журнала корректен.
- Пул Supabase работает только с `sslmode=disable`; с TLS соединение отваливается.
