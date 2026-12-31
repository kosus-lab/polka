# Polka

**Launchpad is back, with your old layout.** macOS 26 replaced Launchpad with the Apps window. Polka brings back the full-screen grid with pages and folders, and puts your icons where they used to be.

[Русский ниже](#по-русски) · **[Download](../../releases/latest)**

![Polka](docs/screenshot.png)

- **Restores your layout.** Pages, folders, names and order are read from the old Launchpad database that is usually still on your Mac after the upgrade.
- **Forgiving search.** Just start typing: typos, wrong keyboard layout, Cyrillic spelling and topics like "games" or "video" all work.
- **Folders and drag and drop**, pages with a two-finger swipe, mouse wheel or arrow keys.
- **Light.** Native Swift, a download under 1 MB, 0% CPU when idle.
- **Private.** No network access code, no analytics. The old database is only read, never changed.

### Install
1. Download the `.dmg` from [Releases](../../releases/latest), open it and drag Polka to Applications.
2. Polka is not notarized by Apple, so the first launch is blocked. Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**. This is needed once.

Requires macOS 14 or later, Apple Silicon or Intel. Drag Polka from Applications to the Dock to open it with one click, or press F4 (Fn+F4). Like the original Launchpad, it stays out of Cmd+Tab. Right-click an empty spot to restore the old layout again or to quit.

**If the old layout is not found** (a new Mac or a clean install), apps are sorted by name. Deleted apps are skipped, new ones are added at the end. The grid is always 7 × 5.

**Build it yourself:** `zsh build.sh` (needs Xcode Command Line Tools).

---

## По-русски

**Launchpad вернулся, вместе с твоей раскладкой.** В macOS 26 вместо Launchpad появилось окно «Приложения». Polka возвращает сетку на весь экран со страницами и папками и ставит иконки туда, где они были.

- **Возвращает раскладку.** Страницы, папки, их названия и порядок берутся из базы старого Launchpad: после обновления она обычно остаётся на Mac.
- **Поиск, который прощает.** Просто начни печатать: «хром», «стим», опечатки, забытая раскладка клавиатуры, темы вроде «игры» и «видео».
- **Папки и перетаскивание**, страницы листаются двумя пальцами, колесом или стрелками.
- **Лёгкая.** Меньше 1 МБ, в покое 0% процессора.
- **Ничего не отправляет.** В программе нет кода для работы с сетью и сбора данных. Старая база только читается.

### Установка
1. Скачай `.dmg` в разделе [Releases](../../releases/latest), открой и перетащи Polka в «Программы».
2. Программа не заверена в Apple, поэтому первый запуск Mac заблокирует. Открой **Системные настройки → Конфиденциальность и безопасность**, прокрути вниз и нажми **«Всё равно открыть»**. Это нужно один раз.

Нужна macOS 14 или новее, подходит и Apple Silicon, и Intel. Перетащи Polka из «Программ» в Dock, чтобы открывать одним щелчком, или нажимай F4 (Fn+F4). Как и настоящий Launchpad, она не появляется в Cmd+Tab. Правая кнопка по пустому месту - вернуть старую раскладку ещё раз или завершить программу.

**Если старой раскладки нет** (новый Mac или чистая установка), программы встанут по алфавиту. Удалённые программы пропускаются, новые добавляются в конец. Сетка всегда 7 × 5.
