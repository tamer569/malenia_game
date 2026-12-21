# ELDEN RING: Корни Святого Древа — Маления (Проект для Godot 4)

Готовый 3D-проект на движке **Godot 4.3+ (Forward+)** с реалистичным рендером (SSR-отражения на воде, 4K мягкие тени, SSAO, SSIL, SDFGI, объёмный туман, ACES Filmic, Bloom), интерактивной водной поверхностью, боевой системой в духе Elden Ring и двухфазным ИИ Малении.

---

## Шаг 1. Как запустить игру (за 2 минуты)

1. Скачайте **Godot 4.3** (или **4.4** — версию **Standard**, не .NET) с официального сайта: `https://godotengine.org/download` (~70 МБ, установка не требуется — просто один `.exe`).
2. Распакуйте этот ZIP-архив в любую папку (желательно без кириллицы в пути, например `C:\Games\MaleniaGodot4`).
3. Запустите Godot -> нажмите **Import (Импорт)** -> выберите файл `project.godot` -> **Import & Edit**.
4. Подождите 3–5 секунд, пока движок импортирует звуки, и нажмите **F5** (кнопка Play в правом верхнем углу).

> **Важно:** Проект запускается **сразу** даже без скачанных моделей (используются встроенные стилизованные прототипы), чтобы вы проверили воду, освещение, камеру и боёвку. А после Шага 2 прототипы автоматически заменятся на высокополигональные 3D-модели!

---

## Шаг 2. Где взять реалистичные 3D-модели (.glb) и куда их положить

### 1) Маления (`malenia.glb`) — Sketchfab
1. Откройте `https://sketchfab.com` и введите в поиске:
   - `Malenia Elden Ring` или `Valkyrie Knight rigged`
2. Включите фильтр **Downloadable** (можно бесплатно скачать модели с лицензией CC).
3. Нажмите **Download 3D Model** -> выберите формат **glTF / GLB (`.glb`)**.
4. Переименуйте скачанный файл в **`malenia.glb`** и скопируйте его в папку:
   ```
   assets/models/malenia.glb
   ```

### 2) Погасший Рыцарь (`player.glb`) — Sketchfab или Mixamo
- **Вариант А (проще всего — сразу с готовым скелетом под анимации Mixamo):**
  1. Зайдите на `https://www.mixamo.com` (бесплатный аккаунт Adobe).
  2. Вкладка **Characters** -> выберите рыцаря (например, `Paladin J Nordstrom` или `Knight D Pelegrini`).
  3. Нажмите **Download** -> формат `FBX Binary (.fbx)`, Pose: `T-Pose`.
  4. Откройте бесплатный **Blender** -> `File -> Import -> FBX` -> `File -> Export -> glTF 2.0 (.glb)` -> сохраните как **`assets/models/player.glb`**.
- **Вариант Б (высокодетализированный рыцарь из Elden Ring со Sketchfab):**
  1. На Sketchfab найдите `Raging Wolf Armor`, `Elden Ring Knight` или `Dark Souls Knight` (фильтр **Downloadable**).
  2. Скачайте `.glb` и положите как **`assets/models/player.glb`**.
  *(Если хотите привязать к нему анимации Mixamo — загрузите модель на mixamo.com через кнопку Upload Character для автоматического риггинга за 60 секунд!)*

### 3) (Опционально) Живой тест без копирования
Прямо во время запущенной игры можно **перетащить любой `.glb` файл мышкой из проводника Windows прямо в окно игры**:
- Если в названии файла есть `malenia`, `boss` или `valkyrie` — он сразу заменит босса.
- Иначе — заменит игрока.
- Нажмите **`F3`**, чтобы мгновенно повернуть модель на 90°/180° или подстроить её масштаб, если автор на Sketchfab экспортировал её спиной вперёд.

---

## Шаг 3. Подключение реалистичных анимаций с Mixamo

Проект умеет **автоматически подгружать и склеивать** отдельные анимации из папок `assets/animations/player/` и `assets/animations/malenia/`!

1. На `mixamo.com` выберите вашего персонажа (того же, которого экспортировали).
2. Во вкладке **Animations** найдите и скачайте (галочка **In Place** для бега/ходьбы, Skin: **Without Skin** или **With Skin**, формат FBX -> конвертировать в `.glb` в Blender):

| Файл в `assets/animations/player/` | Что искать на Mixamo |
|---|---|
| `idle.glb` | `Great Sword Idle` / `Sword And Shield Idle` |
| `run.glb` | `Great Sword Run` (включить **In Place**) |
| `roll.glb` | `Stand To Roll` / `Sprinting Forward Roll` |
| `attack1.glb` | `Great Sword Slash` |
| `attack2.glb` | `Great Sword Slash 2` / `Outward Slash` |
| `attack3.glb` | `Great Sword High Spin Attack` |
| `heavy.glb` | `Great Sword Jump Attack` / `Thrust` |
| `block.glb` | `Great Sword Blocking` |
| `hit.glb` | `Great Sword Impact` |
| `death.glb` | `Sword And Shield Death` |

| Файл в `assets/animations/malenia/` | Что искать на Mixamo |
|---|---|
| `idle.glb` | `Sword And Shield Idle` / `Ninja Idle` |
| `stalk.glb` | `Sword And Shield Walk` (включить **In Place**) |
| `thrust.glb` | `Sword And Shield Attack` / `Lunging Slash` |
| `combo.glb` | `Sword And Shield Slash` |
| `overhead.glb` | `Great Sword Overhead Slash` |
| `kick.glb` | `Mma Kick` |
| `waterfowl.glb` | `360 Sword Spin` / `Spinning Slash` |
| `stagger.glb` | `Kneeling Down` / `Hit Reaction` |
| `death.glb` | `Dying Backwards` |

---

## Управление и горячие клавиши

- **W / A / S / D** — перемещение
- **Shift** — спринт
- **Space** — перекат с кадрами неуязвимости (i-frames)
- **ЛКМ** — серия из 3 быстрых ударов (или **Критический Рипост**, когда стойка Малении пробита)
- **ПКМ** или **E** — тяжёлый удар (наносит высокий урон по стойке)
- **F** — **нажать** в момент удара для Парирования / **удерживать** для Блока
- **Q** или **СКМ** — захват цели (Lock-On)
- **R** — Фляга багровых слёз (5 зарядов)
- **F1** — переключение пресета графики (**Средние** / **Высокие SSR+VolFog** / **Ультра + SDFGI**)
- **F3** — меню статуса и калибровки `.glb` моделей (поворот/масштаб)
- **H** — скрыть/показать подсказку управления
- **Esc** — освободить/захватить курсор мыши
