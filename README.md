# Iron and Coal

*Version 1.1*

A 2D resource and factory management game for the PC, in Godot 4.3 (GDScript). You run an industrial company from 1 January 1925:
dig coal and ore, smelt steel, trade on a live market, outwit rival firms, and then, about a year in, hold on while the world ends.
Strange objects fall from the sky, creatures land at the edge of your map, and the markets close one by one.

![A working base](docs/look-day.png)

## Contents

1. [Run it](#run-it)
2. [How to play](#how-to-play)
3. [The game](#the-game): mines and factories, storage, people and food, money or goods, rails and shipping, the market, contracts, rivals, surveys, automation
4. [The invasion](#the-invasion)
5. [The story](#the-story)
6. [The interface and settings](#the-interface-and-settings)
7. [The look and the sound](#the-look-and-the-sound)
8. [For developers](#for-developers)
9. [Release notes](#release-notes)
10. [Not built yet](#not-built-yet)

## Run it

Open this folder in the Godot 4.3+ project manager and press F5. Saves and settings live in Godot's user data folder for the project (`user://saves`, `user://settings.json`).
To export the game, include the art as non-resource files (Project > Export > Resources > "Filters to export non-resource files": `art/*`), because the SVGs are read as plain files.

## How to play

You start with $10,000, some coal, iron ore, steel and tools, and a map of deposits. A tutorial contract is waiting on the Contracts tab.

- Pick a building in the build bar, click the map. A **mine** must stand on a deposit of its resource; everything else goes on free ground.
- Feed factories with the output of your mines (or buy inputs on the market), sell what you make, and watch the Production tab for anything stopped.
- Take **contracts** for a premium over the market, set **standing orders** and **rules** so the routine runs itself, and keep an eye on the **time bar**.
- At day 330 the news arrives. From then on the game is about surviving: defenses, munitions, searchlights, shelters, food and a store that keeps working.

Keys: **Tab** short or full tooltips, **Space** pause, **1 / 2 / 3** speed, **N** next day, **Esc** stop placing or open the menu, **C** show the reach of defenses, **X** show problems, **F** fold the side panels,
**P** stop or restart the selected building, **+ / -** zoom, **0** fit the map, arrow keys move the map. Right-click cancels placing; right or middle drag moves the map.

## The game

### Mines and factories

- Cost of a building = its price (+10% for every one of that type you already own) + the deposit's land price for mines.
- A mine produces its base output x the deposit's richness a day, tapering off over the last 20% of the deposit. Fractions carry over.
- A factory runs up to `batches_per_day` batches, as many as its stock allows. With no input it pauses (never removed) and restarts by itself.
- A paused factory, a depleted mine or a stopped building pays only a quarter of its upkeep (`idle_upkeep_factor`).
- Every mine can be **upgraded** twice, from its panel: Shaft, Deep shaft (x1.6 output, 6 workers), Mechanised pit (x2.2). The deposit is the same size, so a mechanised pit empties it 2.2 times faster.
  Upgrades are paid in money or goods like a new building. Granaries upgrade too (Cold store, Sealed silo: 400, 700, 1,000 food, spoiling 1%, 0.1%, 0% a day).
  Any building can get upgrades by adding an `"upgrades"` list in `buildings.json`.
- **Demolishing** refunds 30% of what you paid. Building and demolishing in a loop only loses money. A mine that ran dry can be pulled down to stop its upkeep; the deposit stays.
- **Stopping** a mine or factory (Stop button or P) makes and uses nothing, and costs a quarter of its upkeep.
- The twenty buildings: coal mine, iron mine, limestone quarry, copper mine, coke oven, blast furnace, steelworks, copper smelter, rolling mill, workshop, machine shop,
  munitions works, machine-gun nest, field battery, searchlight, wall, track, shelter, granary, warehouse.

### Storage

- The open yard holds 250 units (`base_storage`). Each warehouse adds 500 and costs +10% for each you already own. All goods take the same room. Food is the exception: it keeps only in granaries.
- When the store is full, a mine or factory that cannot put its output anywhere stops ("storage full") and restarts by itself. You cannot buy more than the free room.
- A mine stops once its good takes **half the store** (`mine_share`), and the last tenth is kept for factories (`storage_reserve`), so one rich mine cannot choke the yard.
- The top bar turns amber at 90% and red when full.

### People and food

- Every building needs a crew (mines 4, coke oven 5, blast furnace 8, steelworks 10, searchlight 2, and so on; shelters none). **A short crew works in proportion.** With nobody it stops ("no crew").
- **Hired workers** come from the towns and are paid a wage (80% of the listed upkeep for a full crew). **Your people** live in your shelters, eat food, earn nothing and each wear out a tenth of a tool a day.
  Crews fill from your people first (defenses and searchlights first), then hired. Before the landing everyone is hired.
- **Food** is a good (base $4, deep market) that only comes from the market, and keeps only in **granaries** (400 each, spoiling 1% a day).
- A **shelter** ($4,000, upkeep $15) houses 20 of your people, but only while a supplied defense reaches it. After the landing, refugees arrive while there is room and food; they eat 0.1 food a day.
  With too little food a quarter of the unfed leave a day. People in an unprotected shelter leave a tenth a day.

### Paying with money or goods

Every building, repair and upgrade can be paid **with money** (the price rises 10% for each one you own; the invasion's cheaper labour lowers it) or **with goods** (a fixed goods price, about 85% of the money price at base market prices, which never changes).
A mine's land is always bought with money. Choose with the two tabs above the build bar. Short of goods, the build is refused and the log says what is missing.

### Walls, railways and shipping

- **Wall** ($250 or 20 limestone and 1 steel, no upkeep, 300 health, mends itself 10 a day): creatures do not target walls, they walk round; if there is no way round they break into the nearest one. Drag to build a line.
- **Shipping is limited from the first day:** 180 units a day *in total*, whatever the goods, shared by everything you buy and sell by hand, by standing order or by rule.
  After the landing the allowance halves every 180 days (never below 15).
- **Railways** raise it. *Track* ($300 or one rail a tile) joins edge to edge to one of three gates on the map's edge: west (+270 a day), north (+360), east (+600).
  A line is *open* when a warehouse stands next to it; each further warehouse on the line adds 75 (up to 4). Damaged or missing tiles break the line. Open lines also make a sound.

![Railways](docs/rails.png)

### The market

- Thirteen goods (coal to machinery, munitions and food), each with a base price, a spread, a fee and a depth. Your trades move the price in proportion to **your share of that market**: a new company barely dents prices; producing a lot makes you matter.
  Impact runs from 5% strength (no share) to 100% (a 25% share). The Market tab shows your share, and the preview shows the real cost as you type, before you commit. **Max buy** and **Max sell** fill in the most that cash, room, stock and today's shipping allow.
- **Market events** (`events.json`): about one every 12 days, announced 3 to 8 days ahead. Prices drift part of the way during the announcement, so buying ahead only pays if you act at once.
  Events on the same good multiply. Crashing events get likelier the bigger your share. No contract offers are made for goods an event is distorting.
- Prices follow a seeded random stream: the same seed and the same commands give the same game.

### Contracts

- The board holds up to 4 offers; up to 5 contracts can be active. Offers pay 105% to 135% of a reference price you cannot pump, and the better they pay, the sooner someone else takes them.
- Each delivery is paid straight away. After the deadline the undelivered part costs a 40% penalty. Offers are only made for what you could plausibly deliver.

### Rival companies

Eight specialists that are not on the map: Blackwater Colliery (coal), Cornish Ore & Stone, Tees Coke & Gas, Harlow Ironworks, Tyne Steel, Albion Copper Works, Northern Rail & Engineering and Midland Tool & Die.
A healthy rival is part of the normal market (it makes its goods' markets deeper); a weakened or bankrupt one makes its products dearer and the goods it uses cheaper.
You can cause that (keep a product cheap for weeks and its maker fails) and you can **buy** up to three (a bankrupt one is a bargain; you take half its profit, and selling returns 35% of the price, so flipping loses money).
Rivals grow in size when they do well, take contracts for what they make, and fail in turn after the landing, with no cascade (they feel only 30% of each other's shifts).
`"enabled": false` in `companies.json` removes them.

![The Rivals tab](docs/companies.png)

### Surveys

Forty deposits exist: 26 are visible from the start, 14 are hidden (9 at depth 1, 5 at depth 2, every ore; deeper ones are bigger, richer and dearer).
A **Shallow survey** ($1,200) or **Deep survey** ($3,500) reveals a 7 x 7 area around the clicked tile; you pay for what is found, so a poor guess costs money. Surveys are deterministic: there is no luck, only where to look.

### Automation

- **Standing orders** (Orders tab): sell or buy a fixed amount every day for up to 120 days, with an optional price limit (at most 6 at once, 500 units a day each).
- **Rules** (Rules view): *keep at least N* buys what is missing; *sell what is over N* sells the excess. Price limits, daily caps, a cash floor for keep rules, pause and resume. They never take you into debt or overfill the store.
  A keep level above a sell level for the same good would lose the spread every day, so it is refused (the churn guard).
- A rule's level can be changed in place on its card (type the new number, then Set or Enter); what it has done so far is kept, and the churn guard still applies.
- Both trade through the normal market and share the day's shipping allowance with your hand trades. They run at dawn.

### Order of a day

Crews are filled, production, upkeep, rivals, market; then the new day: standing orders and rules, the crisis (searchlights burn, defenses fire, creatures move, attack and land),
your people (food spoils, they eat, newcomers come, the hungry leave), crews for tomorrow, events, contracts. Money may go negative; there is no bankruptcy of the player.

## The invasion

A fixed timeline, the same in every game:

| Phase | From | What happens |
|---|---|---|
| Peace | day 1 (1 Jan 1925) | business as usual |
| Warning | day 330 | objects fall from the sky; markets panic; night starts to fall |
| Invasion | day 390 | the first creature lands; shipping limits and the crash begin |
| Siege | day 570 | the pressure keeps growing |
| Collapse | day 800 | "Paris has fallen"; the world market is nearly gone |

There is no end: everything grows with "crisis years" since the landing until the company cannot hold on.

- **The crash and the closing market.** Prices fall by `5% + 35% a year` times each good's crash weight (civilian goods fall hardest, steel and coal hold, munitions rise). Spreads and fees widen, markets thin out, contract offers dry up, and the shipping allowance halves every 180 days.
- **Creatures** land on the edge of the map and walk to your nearest building: crawlers (fast, weak), striders (from the start, commoner every month) and colossi (after about 10 months). Health grows 40% and damage 25% a year. Nothing can be built on a tile a creature stands on.
  The open country (two tiles of deposit-free ground all round the map) is where they spawn; nothing of yours can be built there.
- **Damage and repair.** A damaged building stops working until repaired (half its build price for full damage; goods work too). At 0 it is destroyed, leaves a scorched ruin that burns for 14 days, and is gone from its tile.
- **Defenses** need munitions, which a **Munitions works** makes: the **machine-gun nest** (reach 2, 30 damage a day, 1 munition) and the **field battery** (reach 4, 80 damage, 3 munitions). The **Cover** button shows their reach. A defense that had nothing to fire still protects.
- **Darkness and searchlights.** As night falls, defenses aim worse (up to half damage). A lit **searchlight tower** (reach 4, burns 1 coal a night) cancels that for every defense it reaches, and it is the only thing that shows the creatures: only those on ground a searchlight covers are seen.
- **Hired labour** thins out after the landing, fastest on open ground, and is cheaper where a supplied defense protects.
- `"enabled": false` in `crisis.json` gives back the game without the invasion.

![The siege at night](docs/night-crisis.png)

## The story

Three turning points come as a front page of "The Continental Courier", which pauses the game: the **warning** (strange objects fall from the sky), the first **landing**, and the **collapse** ("Paris has fallen").
Each has a headline, a drawn picture, two articles, a short item, a small advertisement and a dark box "From your office" saying what it means for your works. The text is in `data/crisis.json` under `press`;
without it the news comes as a telegram.

![The front page of the collapse](docs/story-collapse.png)

## The interface and settings

- **Top bar:** day, cash, daily upkeep, store, workers, play/pause, a 24-hour clock, speed 1x/2x/4x, next day, menu. The time bar below shows the phase, the timeline and the threat.
- **Tabs:** *Market* (prices, 120-day charts, trading with a cost preview), *Production* (what needs attention, the day's stock changes made / used / traded with how long each stock lasts, workers, and the buildings by kind), *Contracts*, *Orders*, *Rivals*, *News*.
- **Log:** docked under the map, drag its title bar to change its height. **Detach** floats it over the screen: drag the title bar to move it, the corner to resize it, **Dock** to put it back. Its place is remembered.
- **Map:** click to inspect; **Cover**, **Problems** and **Fold** buttons; zoom with the wheel; an overview map when the map does not fit; build mode lights the legal tiles and says why a tile is refused.
- **Menu:** three save slots and an autosave every 10 days (each asks before overwriting or discarding progress; damaged or old saves are listed with the reason and never crash the game), plus the settings:
  window size (1280 x 720 up to fullscreen; a window too big for the screen shrinks to fit), text size (100 / 125 / 150%), night darkness (100 / 75 / 50 / 25%), chimney smoke, searchlight sweep, desk lamp, **fps and lag spikes**, and the sound sliders (master, ambience, effects, interface; mute in the background).
  Settings are saved in `settings.json`.
- **Tooltips** are short by default (for a building: its price in money or goods, upkeep and what it does). **Tab** shows the full ones everywhere; Tab again goes back.
- **Show fps and lag spikes** (off by default): a readout top left with frames a second, the longest frame of the last 10 seconds and the number of spikes.

![The Production tab](docs/production_two_totals.png)

![Problems, with the panels folded](docs/problems.png)

## The look and the sound

- **Land:** a drawn landscape of meadows, fields, woods, hills, a river with a timber bridge and country roads, the same on every start. Buildings stand a little taller than their tile with a soft shadow and a stone foundation; soot stains the ground round mines and works and stays when they stop.
  Woods and the river do not block building yet. **Smoke** rises from running works.
- **The interface** is a ledger in an iron frame with brass rims and paper panels. All text colours are tested for contrast against the paper.
- **Night:** from the announcement the game screen darkens along a colour gradient, warm orange dusk, plum, then the blue of full night (22% at the landing, 50% after 1.5 years). Running buildings glow with lit windows; a searchlight lights its ground and a pale beam turns slowly inside it.
  Creatures are seen only in searchlight ground. Ruins burn with flames, sparks and black smoke. All light layers are clipped to the map, so nothing glows over the panels.
- **The desk lamp:** a warm beam slants down over the interface and swings slowly across the panels; the map is left out of it. Menu: "Desk lamp (animated)".
- **Sound:** ambience and effects, no music, all made from scratch by `tools/make_sounds.py` (no recordings, nothing to license). What you hear follows the game: wind, mines, furnaces, mills, rails, the drone of the crisis, searchlight hum, and gunfire and crashes on the day they happen.
  Quiet means something: a stopped or unmanned building makes no sound. To replace a sound, drop an OGG of the same name in `audio/`. A minute of the mix: `docs/sound-preview.mp3`.
- **Art:** all pictures are SVG, 64 x 64 units, in `art/` (buildings, resources, deposits, aliens): warm paper, ink outlines, soot-grey roofs, a little fire orange. Overwrite a file to replace a picture; `tools/make_art.py` regenerates them all.

![The Sound row in the menu](docs/sound-menu.png)

## For developers

### Layout

- `data/` balance, resources, buildings, map, contracts, events, companies and crisis (all numbers, no code changes needed; money is integer cents). `DataLoader` validates them on load.
- `sim/` pure game logic: it never touches UI or scenes. `game/` the main screen, the map view (with `map_layer.gd` for the hover and margins), terrain, audio, settings and the save manager.
- `ui/` the interface: style, top bar, build bar, inspector, panels, newspaper, telegram, and the night layers (`night_overlay`, `night_lights`, `sweep`, `fires`, `chimneys`, `desk_lamp`, `map_clip`, `perf_meter`).
- `art/`, `audio/`, `docs/` (screenshots), `tools/` (screenshots, art sheet, window check, perf probe, art and sound generators), `tests/`.

### Rules of the code

- The UI sends commands (`buy`, `sell`, `build`, `advance_day`) and reads state; it never edits state.
- One seeded random stream per system: the same seed plus the same commands give the same game. Everything is referenced by string id from the data files.
- Scripts use `preload` instead of `class_name`, so no editor import step is needed to run tests.
- Saves are versioned JSON (version 13). Older saves are refused with a reason; new optional keys use `.get(...)` so they need no bump.

### Tests (no editor needed)

    godot --headless --path . -s tests/<name>_test.gd      # exit code 0 means every check passed

There are 23 test files, well over 1,000 checks: `market`, `sim`, `contracts`, `save`, `events`, `settings`, `map_view`, `orders`, `storage`, `art`, `economy` (every building must pay for itself), `companies`, `survey`, `rules`, `crisis`, `people`, `rails`, `walls`, `upgrades`, `shipping`, `sound`, `terrain` (the look, night, light layers, contrast) and `ui_smoke` (drives the real screen like a player).
If a script error leaves a test hanging, wrap it in `timeout`. `tests/*_probe.gd` and `*_tuning.gd` are informational tools (profit from contracts and events, rival failures, a base through 1,200 days of invasion).
`DataLoader.relax(data)` removes the economy's frictions for tests that count exact money.

### Tools (these need a display, e.g. `xvfb-run -a`)

- Screenshots: `godot --path . --rendering-driver opengl3 -s tools/screenshot.gd -- out.png res://tools/shot_scenarios.gd <scenario>` (scenarios such as `play`, `build`, `production`, `contracts`, `night_crisis`, `dusk_mid`, `paper_collapse`, `refuge`, `rails`); options `--keep-window`, `--ui-scale=1.25`.
- `tools/perf_probe.gd` times a late-game base (380 buildings, 30 creatures): staffing, upkeep, panel refreshes, redraws, mouse movement, building. `tools/check_window.gd` tries each window size. `tools/art_sheet.gd` renders a contact sheet of every picture.

### Speed on a large base

Found with the lag-spike readout and the probe: finding a building by tile is indexed; the safety of a tile is one cached map; the Production and Rivals panels are rebuilt only while shown; the Production list has one row per kind of building;
the mouse moving across the map redraws only a thin hover layer, not the map; staffing and upkeep take the safety map once per pass. On the 380-building probe base, selecting a tile costs about 2 ms, placing a building about 40 ms, staffing every crew about 5 ms, and the mouse nothing beyond an idle frame (software rendering, so real machines are faster).

## Release notes

### 1.1

- **Short tooltips:** price, upkeep and what a building does; **Tab** shows the full ones, Tab again goes back.
- **Rules:** change a rule's level in place on its card, without deleting and redoing it.
- **Market:** **Max buy** and **Max sell** fill in the most you can trade now, and the cost preview follows the box as you type.
- **The log** can be resized, or detached to float, move and resize anywhere on screen; its place is remembered.

### 1.0

The last stretch before 1.0 added:

- **The story:** newspaper front pages for the warning, the landing and the collapse.
- **The open country:** a map of 44 x 28 with two deposit-free tiles all round, where creatures spawn and nothing can be built.
- **One shipping allowance** for all goods together (180 a day, gates +270 / +360 / +600, 900 at the landing), instead of one per good.
- **Storage fix:** a mine stops once its good takes half the store, so a rich coal mine cannot starve buying and the factories.
- **The crisis at night:** the dusk colour gradient, burning ruins, creatures shown only in searchlight ground, sweeping searchlight beams, and the desk lamp on the interface.
- **Clearer text:** the tooltips, panel explanations and log messages were rewritten shorter and plainer, and the welcome message now reads the start stock and shipping limit from the data (it still said 60 units of each good).
- **Lag spikes:** the fps and spike readout, and the fixes it led to (hover layer, grouped Production list, staffing and upkeep in one pass).

## Not built yet

- **Trains** running on open railway lines, **spoil heaps** growing beside mines, woods and the river that **block building** or cost to clear, soot that deepens with the years.
- **Upgrades** for factories and defenses; **2 x 2 footprints** for big buildings; **status symbols** above buildings in trouble.
- A fourth front page for the siege (day 570); a "stop digging above N" setting per mine; a share of the shipping allowance reserved from automation.
- Reputation, transport costs between regions, and real recordings to replace the made-up sounds, one by one under the same names.
