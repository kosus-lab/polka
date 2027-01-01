# Polka

**Launchpad is back, with your old layout.** macOS 26 replaced Launchpad with the Apps window. Polka brings back the full-screen grid with pages and folders, and puts your icons where they used to be.

[Русский ниже](#по-русски) · **[Download](../../releases/latest)**

![Polka](docs/screenshot.png)

- **Restores your layout.** Pages, folders, names and order are read from the old Launchpad database that is usually still on your Mac after the upgrade.
- **Forgiving search.** Just start typing: typos, wrong keyboard layout, Cyrillic spelling and topics like "games" or "video" all work.
- **Folders and drag and drop**, pages with a two-finger swipe, mouse wheel or arrow keys.
- **Opens your way.** ⌥Space or F4, any other shortcut you choose, a hot corner or the Dock. Can open at login.
- **Hide or trash apps** with a right-click. Search still finds hidden ones.
- **Light.** Native Swift, a download under 1 MB, 0% CPU when idle.
- **Updates itself if you want.** A small badge tells you about a new version. Automatic updates are off until you turn them on.
- **Private.** No analytics, nothing about you or your apps is sent. The only network request asks GitHub for the latest version, and you can turn it off. The old database is only read, never changed.

### Install
1. Download the `.dmg` from [Releases](../../releases/latest), open it and drag Polka to Applications.
2. Polka is not notarized by Apple, so the first launch is blocked. Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**. This is needed once.

Requires macOS 14 or later, Apple Silicon or Intel. Drag Polka from Applications to the Dock to open it with one click, or press ⌥Space (F4 works too, Fn+F4 on a MacBook). Like the original Launchpad, it stays out of Cmd+Tab.

**Updating from 1.0 or 1.1:** open the new `.dmg` and launch Polka right from it. It replaces the old version and keeps your layout and settings. From 1.1.1 on, Polka can update itself.

### Settings
Right-click an empty spot in the grid:
- **Open at Login** is off by default. Turn it on so that the shortcut works right after a restart.
- **Shortcut** is ⌥Space or F4. Your own one replaces both: any key with ⌃, ⌥ or ⇧⌘, or a single key from the F1-F12 row.
- **Hot Corner** is off by default. Pick a corner and move the pointer all the way into it.
- **Close by Clicking an Empty Spot** is on by default, like in the original Launchpad. Turn it off if Polka closes when you don't want it to: Esc, the shortcut and the Dock icon still close it.
- **Show Hidden Apps** puts hidden apps back. To hide one, right-click its icon.
- **Updates**: check now, notify about new versions (on by default, asks GitHub at launch and once a day) and update automatically (off by default). With both switched off Polka never goes online by itself. Every update is signed, and Polka installs only files with a valid signature. After an update, a note in the grid tells you what has changed.
- **Restore Old Launchpad Layout** and **Quit**.

**Move to Trash** is in the menu of an app icon. Built-in macOS apps can't be removed, and settings of removed apps stay on your Mac.

**If the old layout is not found** (a new Mac or a clean install), apps are sorted by name. Deleted apps are skipped, new ones are added at the end. The grid is always 7 × 5.

**Build it yourself:** `zsh build.sh` (needs Xcode Command Line Tools).

---

## По-русски

**Launchpad вернулся, вместе с твоей раскладкой.** В macOS 26 вместо Launchpad появилось окно «Приложения». Polka возвращает сетку на весь экран со страницами и папками и ставит иконки туда, где они были.

- **Возвращает раскладку.** Страницы, папки, их названия и порядок берутся из базы старого Launchpad: после обновления она обычно остаётся на Mac.
- **Поиск, который прощает.** Просто начни печатать: «хром», «стим», опечатки, забытая раскладка клавиатуры, темы вроде «игры» и «видео».
- **Папки и перетаскивание**, страницы листаются двумя пальцами, колесом или стрелками.
- **Открывается как удобно.** ⌥Пробел или F4, своё сочетание клавиш, угол экрана или значок в Dock. Может запускаться при входе в систему.
- **Скрыть или удалить программу** можно правой кнопкой. Скрытые поиск всё равно находит.
- **Лёгкая.** Меньше 1 МБ, в покое 0% процессора.
- **Обновляется сама, если захочешь.** О новой версии скажет маленькая плашка в сетке. Автообновление выключено, пока не включишь.
- **Ничего о тебе не отправляет.** Сбора данных нет. В сеть Polka обращается только за одним: спросить у GitHub номер последней версии, и это можно выключить. Старая база только читается.

### Установка
1. Скачай `.dmg` в разделе [Releases](../../releases/latest), открой и перетащи Polka в «Программы».
2. Программа не заверена в Apple, поэтому первый запуск Mac заблокирует. Открой **Системные настройки → Конфиденциальность и безопасность**, прокрути вниз и нажми **«Всё равно открыть»**. Это нужно один раз.

Нужна macOS 14 или новее, подходит и Apple Silicon, и Intel. Перетащи Polka из «Программ» в Dock, чтобы открывать одним щелчком, или нажимай ⌥Пробел (F4 тоже работает, на MacBook - Fn+F4). Как и настоящий Launchpad, она не появляется в Cmd+Tab.

**Обновление с 1.0 и 1.1:** открой новый `.dmg` и запусти Polka прямо оттуда. Она заменит старую версию, раскладка и настройки сохранятся. Начиная с 1.1.1 Polka умеет обновляться сама.

### Настройки
Правая кнопка по пустому месту сетки:
- **Запускать при входе в систему** - по умолчанию выключено. Включи, чтобы клавиша работала сразу после перезагрузки.
- **Клавиша** - ⌥Пробел или F4. Своя заменит обе: любая клавиша вместе с ⌃, ⌥ или ⇧⌘ либо одна из ряда F1-F12.
- **Открывать углом экрана** - по умолчанию выключено. Выбери угол и веди курсор до упора.
- **Закрывать щелчком по пустому месту** - включено, как в старом Launchpad. Выключи, если Polka закрывается случайно: Esc, сочетание клавиш и значок в Dock закрывают её по-прежнему.
- **Вернуть скрытые** - вернуть программы в сетку. Скрыть программу можно правой кнопкой по её иконке.
- **Обновления**: проверить сейчас, сообщать о новых версиях (включено, Polka спрашивает у GitHub при запуске и раз в день) и обновлять автоматически (выключено). Если выключить и то и другое, сама Polka в сеть не выходит. Каждое обновление подписано, файл без верной подписи не установится. После обновления плашка в сетке расскажет, что изменилось.
- **Вернуть раскладку старого Launchpad** и **Завершить**.

**Удалить в Корзину** - в меню иконки. Встроенные программы macOS удалить нельзя, а настройки удалённых остаются на Mac.

**Если старой раскладки нет** (новый Mac или чистая установка), программы встанут по алфавиту. Удалённые программы пропускаются, новые добавляются в конец. Сетка всегда 7 × 5.

---

Made by / Сделано в [Kosus Lab](https://kosuslab.com)
