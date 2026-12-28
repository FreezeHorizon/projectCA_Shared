# ProjectCA Community Translator Guide

Thank you for helping localize **ProjectCA**!

All player-facing text lives in three standard UTF-8 CSV files under `Shared/Localization/`:

| File | Priority | Contents |
|---|---|---|
| `cards.csv` | High | Card names (`_NAME`), character titles (`_CHAR`), and card effect descriptions (`_DESC`). |
| `ui_core.csv` | High | Menus, Lobby, Room Browser, Deck Editor, In-Match HUD, Error messages, and Keyword Glossary. |
| `ui_guides.csv` | Medium | Tutorial slides, Deck Editor help guide, and Bot preset deck names/summaries. |

---

## Working in Google Sheets

1. Import each `.csv` file into Google Sheets (`File -> Import -> Upload`).
2. **Never edit the `keys` column** or the header row (`keys,en,ko`, or new language codes like `ja`, `es`, `pt_BR`, `zh_CN`).
3. Leave any cell **blank** if you haven't translated it yet — ProjectCA automatically falls back to English (`en`) so unfinished translations never show blank UI.
4. When finished, export via `File -> Download -> Comma Separated Values (.csv)` (UTF-8, standard RFC 4180 quoting).

---

## Critical Rules (Please Do Not Break!)

### 1. Keep Inline Icon `{tokens}` Exact and Untranslated
Card descriptions use inline icon tokens inside curly braces. **Do NOT translate or rename these tokens:**
- `{face_up}`
- `{set}`
- `{taunt}`
- `{sacred_shield}`
- `{invisibility}`
- `{charge}`

Example (`en` -> `ko`):
- `en`: `Battlecry: Give an allied unit {taunt} Taunt.`
- `ko`: `전투의 함성: 아군 유닛 하나에게 {taunt} 도발을 부여합니다.`

### 2. Keep Format Placeholders Exact
Some UI strings contain named placeholders like `{count}`, `{turn}`, `{cost}`, `{name}`, `{player}`, `{current}`, `{max}`, `{reason}`.
- **Keep the placeholder name inside `{...}` verbatim**, even if you reorder it to fit natural grammar in your language.
- Example: `"Not enough AP! (Need {cost} AP)"` -> `"AP가 부족합니다! ({cost} AP 필요)"`

### 3. Keyword Glossary & Highlight Aliases (`KW_*_ALIASES`)
In `ui_core.csv`, rows ending in `_ALIASES` tell the game which words in card descriptions should receive inline icons, cyan highlights, and hover glossary popups:
- Separate multiple surface forms with a pipe `|` (e.g. `Paralysis|Paralyzed` or `전투의 함성|출격`).
- **Space-separated languages** (`en`, `es`, `pt_BR`, `fil`, etc.) match aliases with word boundaries (`\b`).
- **CJK / non-space-separated scripts** (`ko`, `ja`, `zh_CN`, `zh_TW`) match aliases as substrings so particles and suffixes (like Korean `도발을`, `실명에`) still highlight cleanly! Keep aliases concise and unambiguous.

### 4. Adding a New Language
1. Add a new column to `cards.csv`, `ui_core.csv`, and `ui_guides.csv` using its Godot locale code (e.g., `ja`, `es`, `pt_BR`, `zh_CN`).
2. A developer registers the locale in `SUPPORTED_LOCALES` inside `Shared/Localization/LocalizationManager.gd` (setting `word_boundary_matching` and an optional compact subset font for non-Latin scripts).
