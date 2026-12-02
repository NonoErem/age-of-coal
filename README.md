# Iron and Coal (working title) - Godot skeleton

Godot 4.3+. Open this folder in the Godot project manager and press F5 for the debug screen.

## Run the tests (no editor needed)

    godot --headless --path . -s tests/market_test.gd     # market and exploit checks
    godot --headless --path . -s tests/sim_test.gd        # map, mines, factories, upkeep, saving
    godot --headless --path . -s tests/contracts_test.gd  # contract board, delivery, penalties, fairness
    godot --headless --path . -s tests/save_test.gd       # save files: slots, damaged and old saves, continuing a loaded game
    godot --headless --path . -s tests/events_test.gd     # market events: timeline, stacking, exposure, offers, saving
    godot --headless --path . -s tests/settings_test.gd   # display settings file, fitting the window to the screen
    godot --headless --path . -s tests/map_view_test.gd   # map layout, zoom, panning, overview map, mouse
    godot --headless --path . -s tests/orders_test.gd     # standing orders: selling, buying, limits, lost days, saving
    godot --headless --path . -s tests/storage_test.gd    # storage, stopping and demolishing buildings
    godot --headless --path . -s tests/art_test.gd        # every building, resource and deposit has well-formed art
    godot --headless --path . -s tests/economy_test.gd    # every building must pay for itself (reads the data files)
    godot --headless --path . -s tests/companies_test.gd  # rival companies: market effects, bankruptcy, buying, offers, flips, saving
    godot --headless --path . -s tests/survey_test.gd     # surveys: areas, depth levels, hidden deposits, costs, saving
    godot --headless --path . -s tests/rules_test.gd      # automation rules: keep/sell, limits, caps, conflicts, churn guard, saving
    godot --headless --path . -s tests/crisis_test.gd     # the invasion: calendar, crash, shipping limits, creatures, defenses, damage, repairs, saving
    godot --headless --path . -s tests/sound_test.gd      # the sound: the mix from the game state, sound files, volumes, the player
    godot --headless --path . -s tests/terrain_test.gd    # the look of the land: terrain, soot, chimney smoke, frame colours
    godot --headless --path . -s tests/ui_smoke_test.gd   # drives the real screen like a player
    godot --headless --path . -s tests/sam_contract_probe.gd  # informational: buy-to-deliver profit per resource
    godot --headless --path . -s tests/sam_event_probe.gd     # informational: profit from speculating on an announced event
    godot --headless --path . -s tests/sam_offer_probe.gd     # informational: how the contract board behaves over 600 days
    godot --headless --path . -s tests/rival_probe.gd         # informational: 6 seeds x 1500 days, how often rivals weaken or fail on their own
    godot --headless --path . -s tests/rival_tuning.gd        # tuning tool: compares rival settings (natural busts, does one failure spread?)
    godot --headless --path . -s tests/crisis_probe.gd        # informational: a small base through 1200 days, undefended and defended
    godot --headless --path . -s tests/crisis_rival_tuning.gd # tuning tool: which rivals fail when during the invasion, by size

Exit code 0 means every check passed.

## Layout

- `data/`   balance.json, resources.json, buildings.json, map.json, contracts.json, events.json, companies.json, crisis.json. Tune numbers here, no code changes. Money is in integer cents.
- `sim/`    pure game logic (data loader, market, market events, rival companies, production, contracts, game state). It never touches UI or scenes.
- `game/`   main screen (coordinator), the tile map view and the save manager.
- `ui/`     Iris's interface: style, top bar, build bar, inspector, event log, Market / Production / Contracts / Orders / Rivals / News panels, price chart.
- `art/`    the pictures, as SVG: buildings/, deposits/, resources/, aliens/ (see Art below).
- `tools/`  screenshot tool and scenarios, the art contact sheet, a window-size check (these need a display, e.g. xvfb), and make_art.py (the art generator).
- `docs/`   screenshots of the interface.
- `tests/`  headless regression tests, including Sam's exploit checks.

## Rules

- The UI sends commands (`buy`, `sell`, `advance_day`) and reads state. It never edits state.
- One seeded RNG: the same seed plus the same commands gives the same game.
- Everything is referenced by string ID from the data files.
- Sim scripts use `preload` instead of `class_name`, so no editor import step is needed for tests.

## Data to confirm with Kenji

Buildings marked `"placeholder": true` in buildings.json (copper smelter, rolling mill, workshop, machine shop)
had no build cost or upkeep in the economy draft. The values there are guesses.
Depth for resources other than coal, steel and machinery defaults to 250 (`default_depth`).

## Rules of the game as built

- A mine or quarry must stand on a deposit of its resource. Everything else goes on free ground.
- Cost = building cost (+10% per building of that type already owned) + the deposit's land cost.
- Mines produce base output x richness per day, tapering off over the last 20% of the deposit. Fractions carry over.
- Factories run up to `batches_per_day` batches a day, as many as their stock allows. With no input at all they are paused (never removed) and restart by themselves.
- A paused factory or a depleted mine pays only 25% of its upkeep (`idle_upkeep_factor`).
- Buildings run in the order they were built. Upkeep is charged every day, and money may go negative (no bankruptcy yet).
- Stock is one shared pool with limited room (see Storage and buildings below).

## The interface

- **Top bar:** day, cash (red when negative), daily upkeep, play/pause, 1x/2x/4x, next day.
  Keys: Space pause, 1/2/3 speed, N next day, Esc stop placing.
- **Map:** click a tile to inspect it. Pick a building in the build bar to enter build mode: legal tiles light up green,
  the tile under the cursor shows green or red, the inspector says why a tile is refused. Right-click or Esc leaves build mode.
  The small dot on a building is its status (green running, amber paused, grey exhausted). The ring on a deposit is what is left.
- **Market tab:** every price with a 120-day chart and 5-day change. Select a row for a big chart and trading.
  The preview shows the total cost, the average price and how far your trade moves the price before you commit.
- **Production tab:** what needs attention (with a Show button), flows per resource with how long the stock lasts, every building.
  The tab title shows a count when something is paused or exhausted.
- **Contracts tab:** offers (with how much they pay over market, what you already hold and how long they stay open, soonest-ending first) and active contracts with progress and days left.
- **Orders tab:** start a standing order (sell or buy the same amount every day for a number of days, with an optional price limit) and see the ones running, with progress and a note when a day was lost.
- **Menu (Esc or the Menu button):** three save slots and an autosave (every 10 days), each showing day, cash, buildings and when it was saved.
  Saving over a used slot, loading while you have progress, and starting a new game all ask first. Damaged or old saves are listed with the reason and never crash the game.
  The game is paused while the menu is open. Saves live in `user://saves` (Godot's user data folder for this project).
- **Rivals tab:** the eight rival companies with status, strength bar, what they make and use, cash and last day's result, what their trouble does to prices, and a Buy / Sell button (two clicks, to avoid accidents). Owned companies come first, then those in trouble. The tab title counts rivals in trouble that you do not own. The Market tab adds a line when rival trouble moves the selected price.
- **News tab:** events announced, running and recently over, with their effect on prices, how long they last and what you hold of the goods involved.
  In the Market tab an amber "!" marks resources an event is moving; hover a row or look under the chart for details.
- **Log:** every build, trade, pause, delivery, failure and warnings before a deadline.

To regenerate the screenshots: `xvfb-run -a godot --path . --rendering-driver opengl3 -s tools/screenshot.gd -- out.png res://tools/shot_scenarios.gd play`
(scenarios: build, build_bad, play, production, contracts, bottleneck).

## Display and the map

- **Window size and text size** are in the game menu (Esc), under Display: 1280 x 720, 1600 x 900, 1920 x 1080 or Fullscreen, and text at 100%, 125% or 150%.
  They apply at once and are remembered in `user://settings.json` (Godot's user data folder for this project). A damaged or unknown setting falls back to 1280 x 720 at 100%.
- The game draws in **real pixels**: a bigger window gives a bigger map and more room, not just a bigger picture. Text size is separate, for readability.
  On a big window the panels on the right get a little wider too.
- A window too big for the screen is **shrunk to fit** (leaving room for the title bar and taskbar), keeping its shape and never below 1000 x 640.
  For example 1920 x 1080 on a 1080p monitor opens at about 1834 x 1032. Fullscreen always fits.
- **The map** is 40 x 24 tiles with 26 deposits (it was 24 x 14 with 10; the original deposits did not move). Old saves load on it, and the new deposits start full.
  It is defined in `data/map.json` (`width`, `height`, `start_view`, `deposits`): to make it bigger or add deposits, edit that file.
  Mines can only go on deposits, so more deposits means more places to build.
- **Moving around the map:**
  - Mouse wheel zooms (the tile under the mouse stays put). Or use the + and - buttons in the corner, or the + and - keys. Fit (or the 0 key) goes back to the automatic zoom.
  - Drag with the right or middle mouse button to move. A plain right click still cancels building. The arrow keys move the map too.
  - When the whole map does not fit, a small **overview map** appears in the corner. It shows deposits, buildings and your view; click or drag on it to jump.
  - "Show" buttons in the Production tab scroll the map to the building.
  - Tiles never get smaller than a comfortable size on their own: in a small window you pan, in a big one the whole map fits.
- `tools/check_window.gd` applies each window size to a real window and prints the result (use it with xvfb to test big and small screens).
- The screenshot tool takes `--keep-window` (do not resize the window) and `--ui-scale=1.25`.

## Storage and buildings

- **Room:** (food excepted: it only keeps in granaries, see People and food) the open yard holds 250 units (`base_storage`). Each warehouse adds 500 (`capacity` in buildings.json), costs +10% for every one you already own,
  and goes on free ground. Everything counts the same: one unit of coal takes as much room as one unit of machinery.
- **When it is full:** a mine or factory that cannot put its output anywhere stops with the status "storage full" (nothing is dug, the deposit is not used up,
  nothing piles up in secret) and restarts by itself when there is room. You cannot buy more than the free room. A recipe that makes more units than it uses
  also needs room for the difference. The top bar turns amber at 90% and red when full, and the log warns once.
- **Stopping a building (Stop / Restart button in the inspector, or P):** a stopped mine or factory makes and uses nothing, keeps its stock,
  and pays only a quarter of its upkeep (`idle_upkeep_factor`, same as a paused or blocked one). Warehouses cannot be stopped.
- **Demolishing (button in the inspector, asks first):** pulls the building down and refunds 30% of what you paid, land included (`demolish_refund`).
  Building and demolishing in a loop only loses money. A warehouse cannot be demolished while your stock would no longer fit without it.
  A mine that has run dry can be demolished, so it stops costing upkeep. The deposit stays on the map with what is left in it.
- Contract offers never ask for more than you could store and buy.

## People and food (balance.json "people", sim/people.gd)

- **Crews.** Every building needs workers: mines 4 (quarry 3), coke oven 5, furnace 8, steelworks 10, smelter 6, rolling mill 8, workshop 6, machine shop 10,
  munitions works 8, warehouse and granary 1, machine-gun nest 3, battery 5, searchlight 2, shelter 0 (`crew` in buildings.json).
  **A short crew works in proportion**: 3 of 6 workers dig half as much, run half the batches (fractions carry to the next day), and a defense hits half as hard.
  With nobody at all it stops ("no crew"). A little amber figure on the map marks buildings short of workers; the inspector says "Crew 4/5 (0 yours, 4 hired)".
- **Two kinds of workers.** *Hired workers* come from the towns and are paid a wage. *Your people* live in your shelters, eat food and earn nothing.
  Crews are filled from your people first (defenses and searchlights first, then in the order you built), then hired. Nobody lives with you before the landing:
  until then every crew is fully hired and nothing changes from before.
- **Upkeep** = maintenance (20% of the listed upkeep, never cheaper) + wages of the hired workers actually there (80% of the listed upkeep for a full hired crew,
  lowered on safe ground after the landing, see the invasion). Idle buildings pay a quarter of that. A building fully run by your people pays only maintenance.
- **Food** is a new good: base $4, a very deep market (depth 1,200), so at the start it is the easiest thing to buy. In the crisis it gets dearer (crash weight -0.4).
  Nobody here makes it: it only comes from the market.
- **Granary** (group *People*, $800, upkeep $4, crew 1): keeps 400 food. Food keeps nowhere else and never takes room in the yard or warehouses.
  It spoils 0.5% a day (fractions carry over, so even a small stock rots slowly). A granary that is destroyed loses the food that no longer fits elsewhere.
- **Shelter** (group *People*, $4,000, upkeep $15, no crew): houses 20 of your people, but only while a supplied defense reaches it (refugees will not stay on open ground).
  After the landing, while there is room and food, refugees arrive: 15% of the empty places a day (at least 2). Each person eats 0.1 food a day.
  With too little food a quarter of the unfed leave each day (said once). If a shelter is lost or no longer protected, those without a place leave at once.
- The top bar shows "People 40/40 · Hired 5 · Food 36d" (its tooltip has the detail); the log tells you when the first refugees come, when the shelters are full,
  when people go hungry and when they leave.
- Sam's checks (`tests/people_test.gd`, 65 checks): before the landing everything is hired and costs exactly the listed upkeep; no granary, no food; food spoils;
  a battery without munitions makes nobody safe; a short crew makes the right share over 20 days; no defense, no refugees; no food, no newcomers;
  hunger and homelessness; a destroyed granary; searchlights cancel the dark penalty only in reach; an unmanned nest does not fire and uses no munitions; saves.
  `tests/crisis_probe.gd` now runs a third base, REFUGE (the defended base plus 3 shelters, 2 granaries and 2 searchlights, kept in food and coal):
  60 people come, crews stay full, and the first building falls on day 655 / 708 against 648 / 608 without them. It buys time, not survival.

## Money or goods, tools, walls, railways and shipping (balance.json, buildings.json, map.json, sim/rails.gd)

- **Two ways to pay for every building**, chosen with the two tabs above the build bar:
  - *Build with money*: the money price (`build_cost`). It rises 10% for each building of the kind you own (not walls or track), the invasion's cheaper labour lowers it, and a mine also pays for its land.
  - *Build with goods*: the goods price (`materials`) and nothing else, except a mine's land, which is still bought with money. The goods price **never changes**.
    Kenji set it at about 85% of the money price at base market prices: a coal mine is $1,500 or 9 tools and 6 steel; a steelworks $9,000 or 40 steel, 27 tools, 11 copper ingots, 3 machinery.
  - Short of goods, the build is refused and the log says what is missing; nothing is spent. Demolishing gives back 30% of what was paid, money or goods.
  - Repairs too: *Repair $X* (half the money price for full damage, in proportion) or *Repair: goods* (half the goods price in proportion, at least one of each, no money).
  - Surveys are paid in money only. `balance.build_materials` false (tests: `DataLoader.relax`) removes the goods prices.
- **Tools are for the people you shelter**: each of your people at work wears out **a tenth of a tool a day** (`balance.tools.per_worker_day` 0.1), so one tool keeps ten of them at work for a day.
  The part-worn tool carries to the next day; wear that could not be taken (the tools were sold, built with or lost since the morning) is forgiven, never owed.
  With fewer tools than people, only that many of yours work; the rest stand idle. Hired workers bring their own tools.
- **Wall** (group *Defenses*): $250 or 20 limestone and 1 steel, never dearer, no crew, **no upkeep**, 300 health, cannot be stopped. Click and drag to build a line.
  Creatures do not target walls: they walk round them (never slipping between two walls that touch at a corner).
  When there is no way round, they break into the wall closest to what they are after. A wall mends 10 health a day (`mend_per_day`) on every day nothing hits it, for free; a destroyed wall is gone.
- **Shipping is limited from day one**: 180 units a day in all, whatever the goods (`balance.shipping.base_cap`), shared by everything you buy and sell by hand, by standing order or by rule.
  After the landing the allowance halves every 180 days, never below 15.
  Only railways raise it, and the raise is cut by the same decay.
- **Railways.** *Track* is a building (group *Rail*): $300 or one rail a tile, no growth in price, 40 health, $0.50 a day, cannot be stopped. Click, or hold the button and drag, to lay a line.
  Three fixed gates sit on the edge of the map (`railheads` in map.json): west (2, 12) worth +270 a day, north (20, 2) +360, east (41, 14) +600. A gate cannot be built on.
  A line is intact track joined edge to edge to a gate. It is *open* when a warehouse stands next to it (within one tile, diagonals count): the gate's bonus is added to the shipping limit,
  and each further warehouse on the line adds 75 (up to 4). Damaged or missing tiles break the line; repair or relay them. Cut-off track is drawn grey, joined track black.
- Sam's checks (`tests/rails_test.gd`, 81 checks): both prices, goods never rising, refusals, refunds, both repairs, the 180 a day limit, shared by all goods, and its decay,
  lines opening, extending, breaking and healing, a tenth of a tool a day for your people only, no tool debt, data validation, and saves (version 12).
  `tests/walls_test.gd` (28 checks): wall prices and upkeep, creatures going round, through gaps, breaking in, mending, the stock ledger and the worker counts.

## The Production tab: stock changes and workers

- **Stock changes, last day** come from a ledger (`GameState.note`/`take`): every unit that enters or leaves stock is recorded with its cause.
  *Made* = mines and factories. *Used* = factories, searchlights, guns, your people's tools, food eaten and spoiled, building and repairs with goods, losses in ruins.
  *Traded* = bought and sold at the market (by hand, standing orders and rules) and delivered on contracts. *Change* = made - used + traded, exactly how the stock moved.
  Hover *Used* or *Traded* for the detail. The day runs from the end of the previous day, so trades you make while paused count for the next one.
  The old table only counted mines and factories: coal burnt by searchlights and coal bought by rules were missing, so its net did not match the stock.
- **Workers and your people**: *places* are the workers the buildings at work need (stopped or damaged ones do not count).
  Each place is filled by one of *your people* (sheltered, fed, no wage, 0.1 tool a day), by a *hired worker* (paid a wage, own tools), or stays *empty* (the building runs in proportion).
  Your people who are not at work are *idle*, either for want of tools or because there is no place for them. The top bar reads `Workers filled/places · Yours housed/room, N idle`.
- Day order: the standing orders and automation run at dawn, so the manual and automatic trades share one day's allowance.

![Railways](docs/rails.png)

![Walls and the goods tab](docs/walls.png)

![The Production tab](docs/ledger.png)

## Upgrading mines (buildings.json "upgrades", GameState.upgrade)

- Every mine and the quarry can be raised twice, from its panel once built: **Shaft → Deep shaft → Mechanised pit** (the quarry: Deep cut → Steam quarry).

  | Level | Output | Workers (coal mine) | Upkeep (coal mine) | Money price | Goods price (coal mine) |
  |---|---|---|---|---|---|
  | 1 Shaft | x1 | 4 | $25/day | $1,500 (build) | 9 tools, 6 steel |
  | 2 Deep shaft | x1.6 | 6 | $35/day | $900 (60% of the mine) | 1 machinery, 4 steel |
  | 3 Mechanised pit | x2.2 | 6 | $50/day | $1,500 (100%) | 2 machinery, 4 steel |

  The other mines follow the same pattern from their own prices: +2 workers at level 2, upkeep x1.4 then x2.0, and goods built on machinery (1, then 2) plus steel, at about 85% of the money price.
- Like building, each upgrade can be paid **with money** (cheaper labour during the invasion lowers it) **or with goods** (always the same). Both buttons show in the building's panel.
- The trade-off: the deposit is the same size, so a mechanised pit empties it **2.2 times faster**, and it needs more workers (more of your people, more tools, or more wages).
- Not while damaged (repair first) or worked out. Demolishing gives back 30% of everything paid, upgrades included.
- The panel shows "Level 2 of 3" and what the next level gives; the map marks each level above the first with a thin green bar in the bottom-left corner of the tile.
- Saves keep each building's level and the goods it took (earlier saves of version 12 load as level 1). A save with a level the data does not have is refused.
- Any building type can get upgrades by adding an `"upgrades"` list (name, output_mult, crew, upkeep_per_day, build_cost, materials): factories could follow.
- Sam's checks: `tests/upgrades_test.gd` (28 checks).

![Upgraded mines](docs/upgrades.png)

## Map clarity and the day clock

- No grid lines on the map in play, and no outline round building plots; a faint grid shows only while placing a building or a survey.
- The coal, iron and copper mines carry their ore heap at about 1.7 times the old size, in front of the headframe, so the kind of mine reads at a glance.
- A small 24-hour clock beside Play: the hand goes round once per game day (a day runs from 6:00 to 6:00, when the standing orders and rules act), night hours shaded, the hand red while paused.
- **Fold** (button on the map, or **F**): the side panel and the log fold away and the map takes the whole width; F again brings them back.
- **Problems** (button on the map, or **X**): every building that is stopped, paused (missing inputs, storage full), worked out, damaged,
  short of workers, unprotected or out of ammunition gets a red ring, and the rest are dimmed. Walls never count: they mend by themselves.
- **Highlight by type**: while placing a building, the ones of that kind already on the map are framed and the rest are dimmed.
- **Night darkness** in the menu (Display): 100%, 75%, 50% or 25% of the designed darkness, saved with the other display settings.

![Problems, with the panels folded](docs/problems.png)

![Highlight by type while placing a coke oven](docs/highlight.png)

- Fix: paying with goods only no longer needs money; building with goods was refused while in debt ("it costs $0.00"). A mine's land still needs money.

## Holding out: munitions, storage and leaving shelters (from a player's day-1069 collapse)

A player's save (day 1038, 392 buildings, 740 people) lost every one of its people on day 1069, though it had food and tools. The chain:
the upgraded mines dug more than the 60-a-day shipping limit let the rules sell, the store filled, the munitions works stopped
("storage is full"), the guns used up the last shells, every shelter became unprotected at once, and all 740 people left in one day.
Without them nobody ran the works, and the base never recovered. Four changes:

- **Mines leave the last 10% of the store to the factories** (`balance.storage_reserve`): a store full of ore no longer stops the munitions works or the furnaces.
- **A defense protects unless it had nothing to fire** at a creature in range (and there is still nothing in stock). Before, guns that fired all of the day's shells ended the day "unsupplied".
- **People in unprotected shelters leave a tenth a day** (`balance.people.unsafe_leave_share`), with a telegram; newcomers only settle under protection. A shelter that is destroyed or stopped still empties at once.
- **Munitions warning**: when the stock covers fewer than 5 days of the guns' use (`ammo_warn_days`), the log says how many days are left.

Replaying the save untouched, the defenses now hold; the next trouble is food, about day 1104, after the food order ends.

## Granary levels

| Level | Food kept | Spoils a day | Money | Goods |
|---|---|---|---|---|
| Granary | 400 | 1% | $800 (build) | 3 steel, 5 tools |
| Cold store | 700 | 0.1% | $600 | 3 steel, 2 tools, 4 copper ingots |
| Sealed silo | 1,000 | 0% | $1,000 | 5 steel, 1 machinery, 4 copper ingots |

Food fills the best granaries first, so it spoils only in the worst ones still needed. Upgrades can set any value of the building (here `food_capacity` and `spoil_per_day`).

## The Production tab: before and after trade

Columns: Made, Used, **Before trade** (made - used: what your works alone add or take), Traded, **After trade** (how the stock really moved), Lasts.
Below the table, the day's stock change valued at today's prices, before and after trade. Damaged walls are no longer listed under "Needs attention": they mend by themselves.
Upgrade level bars now sit in the bottom-left corner of the tile, clear of the deposit ring.

![The Production tab with the two totals](docs/production_two_totals.png)

## Speed on a large base

Dev's measurements on a 404-building base with 30 creatures (`tools/perf_probe.gd`, software rendering, so absolute times are high):

| | Before | After |
|---|---|---|
| Select a tile | 468 ms | 1.5 ms |
| Place a building | 629 ms | 63 ms |
| Refresh the whole interface | 473 ms | 36 ms |
| Staff all crews | 114 ms | 9 ms |
| One day | 391 ms | 69 ms |

- Finding a building by tile or id scanned the whole list; the map asks for every tile it draws. Now an index (`GameState._index`).
- The safety of a tile (defense cover) scanned every building, and staffing and upkeep ask it for each building. Now a map of every tile, kept until a building, the day, a stop or the ammunition changes (`Crisis._safety_map`).
- The Production and Rivals panels are rebuilt only while on screen (their tab badges are still counted); selecting a tile redraws only the panel and the map.

## The look: land, frame, smoke (game/terrain.gd, ui/chimneys.gd, ui/style.gd)

The map is a landscape now, and the interface is a ledger set in an iron frame. All of it is picture only: nothing here changes the rules,
and you can still build on any tile (woods and the river do not block yet).

- **Terrain** (`game/terrain.gd`): meadows with grass tufts, ploughed fields (furrows, hedges), woods, hills (contour marks), a river and country roads
  (a main road gate to gate, a branch from the north gate). Made from the map's size and positions with fixed seeds, so the land is the same
  on every start and machine. Deposits, railheads and the start area are kept clear of woods, hills and the river, and the river keeps
  at least about a tile away from them (it picks the clearest of 80 tries). The base picture (240 x 144 px, colours blended between tiles) is
  made once, on the first draw, in about a quarter of a second; trees, furrows and the like are drawn only for the tiles on screen.
- **Bridge**: where the main road meets the river it crosses on a timber bridge (planked deck, rails, stone footings, a shadow on the water).
  The road is chosen among many tries to cross head on, so a bridge is never longer than 3 tiles with its approaches; no stretch of road
  runs over bare water (tested).
- **Buildings** stand a little taller than their tile: drawn 1.4 times its size on the tile's ground line (mines stay at their own size, on their
  deposit), with a soft shadow to the lower right and, for everything but mines, a stone foundation slab with a front edge (no more beige square behind the
  icon; `FOUNDATION_*` in map_view.gd). They are drawn
  back to front, so a building lower on the map overlaps the one behind it, and their marks (status dot, level bars, crew, damage) are drawn after all
  of them, so nothing hides a mark. Footprints are unchanged: still one tile each. (`BODY_SCALE` in map_view.gd)
- **Soot**: a soft dark stain round mines (a little), factories (more) and furnace works (most), up to 2.3 tiles out. It stays when a works is
  stopped: the land remembers. Redrawn only when buildings come or go.
- **Smoke** (`ui/chimneys.gd`): running ovens, furnaces, steelworks, smelters and munitions works smoke from the chimney spot given by
  `"smoke": [x, y]` (fractions of the tile) in buildings.json; the wind blows right and a little up. Only works on screen smoke, at most 36
  (the nearest to the middle of the view), and the layer redraws 20 times a second, so a big base costs about 3 ms a frame. Smoke sits under the night,
  so it darkens too. **Menu > Chimney smoke** switches it off (saved in settings.json).
- **Night glow**: lit buildings get a warm halo of three stacked discs, so its edge stays visible, at about 0.4 in the middle (the first version was
  about 0.8; `HALO` in night_lights.gd), and running furnace works a quieter orange glow that flickers (`FURNACE_GLOW`). A searchlight's lit ground
  is drawn even when the light itself is off screen, so zooming in does not lose it.
- **Field edges** are faint hedges (40% opacity, thin) so the patchwork reads without outlining every field.
- **Contrast**: text colours were checked against the paper. The bright GOOD, WARN and BAD colours are for dots and bars only (orange text was 1.9:1 on
  paper); text uses darker `GOOD_TEXT`, `WARN_TEXT`, `BAD_TEXT` (4.5:1 or better) and `INK_SOFT` was darkened. Build-bar group labels, which sit on the iron frame,
  are brass-light instead of dark grey. `tests/terrain_test.gd` fails if a text colour is too weak or the interface uses a bright colour for text;
  `tests/ui_smoke_test.gd` fails if text on the iron frame is hard to read.
- **Frame** (`ui/style.gd`): iron background, the map in a brass frame, paper panels with brass rims, tabs as iron plates with brass labels,
  and a serif face for titles (Georgia, Palatino, Times, DejaVu Serif, whichever the computer has).
- Perf probe on the 404-building base (software rendering, so only the comparison counts): the map redraw cost about 10% more with terrain
  and smoke than before them; larger buildings and shadows add no measurable cost (one stretched soft-edged texture per shadow).

Before and after, same game:

![Before](docs/look-before.png)

![After](docs/look-after.png)

![A working base by day, 1600 x 900](docs/look-day.png)

![The siege night](docs/look-night.png)

## Sound (sim/soundscape.gd, game/audio.gd, audio/, tools/make_sounds.py)

Ambience and effects, no music. Every sound is made from scratch by `tools/make_sounds.py` (numpy, scipy, ffmpeg;
fixed seeds, so it gives the same files every time): no recordings, nothing to license. About 0.7 MB of OGG in `audio/`.

- **What you hear is the state of the game.** `Soundscape.mix(state, view)` gives a volume for each loop, and the player only fades toward it
  (about 3 seconds for a full fade), so the mix is tested headless. Buildings on screen count fully, the rest of the map at 30%: zooming onto
  the mines sounds like the mines. Three running works already make a busy sound; works never pass 80%, to keep room for the rest.
- **Loops:** wind (always; louder over empty land, rougher in the siege), mines (running mines and quarries), furnace (coke ovens, blast furnaces,
  steelworks, smelters), mill (rolling mill, workshop, machine shop, munitions works), rail (open railway lines), drone (the crisis: 20% in the
  warning months up to 70% in the collapse, tighter with creatures about), hum (lit searchlights, only in the invasion's darkness), creatures.
  Which loop a factory feeds is `"sound"` in buildings.json (default "mill"); a defense's gun is `"sound"` too (default "mg_burst", the battery "battery").
- **Quiet means something:** a stopped, idle, damaged or unmanned building makes no sound.
- **Not tied to the day clock:** days can be sped up or skipped, so nothing follows the time of day.
- **The day's events:** guns that fired, buildings destroyed and landings are played over the next seconds (at most 8), capped
  (6 bursts, 4 booms, 3 crashes, 2 screeches a day). A new day replaces what was still waiting, so pressing Next day fast never piles sounds up.
- **Interface:** hammering for a building or a repair, rubble for demolishing, a ratchet and ring for an upgrade, a till for a trade,
  a telegraph sounder for telegrams, a dull knock when something is refused, a click for a survey.
- **Menu (Sound row):** Master, Ambience, Effects and Interface sliders, and "Mute when the game is in the background" (on by default);
  saved in settings.json. Defaults 80 / 70 / 80 / 60%. A menu or telegram halves the ambience.
- **Replacing a sound:** drop an OGG with the same name into `audio/` (loops loop by themselves). `tests/sound_test.gd` fails if one is missing.
- To hear the mix without the game: `docs/sound-preview.mp3`, a minute from empty land to a works under siege.

![The Sound row in the menu](docs/sound-menu.png)

## Art

All pictures are SVG, 64 x 64 units, in `art/`:

- `art/buildings/<building id>.svg`: one per building in buildings.json (shown on the map, in the build bar, in the inspector and in the Production tab).
- `art/resources/<resource id>.svg`: one icon per resource (Market, Production flows and Contracts).
- `art/deposits/<resource id>.svg`: the ore patch for each resource that has a deposit on the map. Richer deposits are drawn bigger.

Style (Mara's direction): warm paper, ink outlines about 2 units thick, soot-grey roofs and brown walls, a little fire orange. Elevation views, ground line at y = 58.

- **Replacing a picture:** overwrite the file with the same name. No code changes. Keep it 64 x 64 and avoid text, filters and gradients (the loader renders plain shapes).
- **Adding a building or resource:** add its SVG under the same id. `tests/art_test.gd` fails if a picture is missing, malformed, empty, or left over from something removed.
- **If a picture is missing** the game still runs: the map falls back to a plain square and panels to a coloured chip.
- `tools/make_art.py` regenerates all the SVGs with a consistent palette. Once generated, the SVG files are the source of truth, edit them directly if you prefer.
- `tools/art_sheet.gd` renders a contact sheet of everything at game sizes: `xvfb-run -a godot --path . --rendering-driver opengl3 -s tools/art_sheet.gd -- sheet.png`
- **Exporting the game:** include the art as non-resource files (Project > Export > Resources > "Filters to export non-resource files": `art/*`), because the SVGs are read as plain files.
- The map is drawn like a survey sheet: pencil hatching on empty ground (the same every time), a ruled grid, and coordinates along the top and left edges that match the (x, y) shown in the inspector.
  A ring around a mine shows how much of its deposit is left.

## How much you move the market

Your trades move a price in proportion to how important you are in that market:

- Each resource has a `market_volume` (units per day everybody trades) in resources.json.
- Your **presence** is what you produce beyond your own factories' needs plus what you trade, averaged over about 10 days.
- `share = (presence + units traded today) / market_volume`. Impact strength runs from 5% (`min_factor`) at no share to 100% at a 25% share (`full_share`).
  Each unit moves the price by `strength / depth`. A single huge order counts toward its own share as it goes.
- So a new company barely dents prices, producing a lot makes you matter even if you never trade, and a company holding a quarter of a market moves it at full strength.
- The Market tab shows "You are x% of this market, so your trades move the price at y% strength", and the trade preview already includes it.
- Tune it in balance.json (`market_impact`) and per resource (`market_volume`, `depth`).

## Standing orders

A macro you can start at any time, in the Orders tab (not a contract: nobody offers it, you ask for it):

- Pick sell or buy, a resource, an amount per day, and a number of days (up to 120; at most 6 orders at once; up to 500 units a day).
- Optionally set a price limit: a sell only happens if the average price is at least the limit, a buy only if it is at most the limit.
- Every day, after production, it trades at the market price with the usual spread, fee and price impact. It counts towards your presence in the market like any other trade.
- A sell trades what you have, up to the amount. A buy trades what fits in storage and what you can pay for, and never puts you into debt.
- A day when nothing can be traded is lost, and the order still ends on schedule. The log tells you once when that starts, once when it recovers, and when the order finishes with the totals.
- Orders are saved with the game and can be cancelled at any time. Settings: `standing` in contracts.json.

## Market events

Defined in `data/events.json` (settings at the top, one entry per kind of event):

- Roughly one new event every 12 days (`chance_per_day` 0.08), at most 3 announced or running at once.
- Each is **announced 3-8 days ahead**. During the announcement prices already drift part of the way (`anticipation` 0.5), so
  buying ahead pays only if you act right away (Sam's probe: about +16% if you buy at the news, about +3% two days later, a loss if you buy a huge amount).
- Then the full effect applies for the event's duration. Events on the same resource **multiply**.
- Events that crash prices (`targets_exposed`: coal glut, steel dumping, recession) get up to 4x likelier (`exposure_boost`) the bigger your share of the affected market.
- Each kind has `min_day` (late-game events come late) and a `cooldown` before it can come back.
- **Contracts and events:** no offers are made for goods an event is distorting, and existing offers for them are withdrawn at the announcement.
  Without this, a fixed-price offer made during a boom could be filled with goods bought cheaply after it ended (Sam found about +50% risk-free).
- Events use their own random stream, and are saved with the game.

## Contracts (no reputation yet)

- An offer stays on the board for a time that depends on how well it pays: the better the premium, the sooner someone else takes it.
  About 2 days at +35%, 3 days at +30%, 7 days at +22%, about 2 weeks at +5% (`offer_lifetime` in contracts.json: min_days, max_days, curve).
  The log says how long a new offer will last, and the offer card shows how many days are left. The tutorial offer stays open 60 days.
- The board holds up to 4 offers; up to 5 contracts can be active. A tutorial offer (40 coal, 30 days) is there on day 1.
- Offers pay 105-135% of the market reference price (so a producer beats selling on the market by at least 15%, but buying goods just to deliver them only pays on the best offers). That price ignores the player's own buying and selling, so it cannot be pumped.
- Offers are only made for what the player could plausibly deliver (stock + production + what money could buy).
- Each delivery is paid straight away. After the deadline, the undelivered part costs a penalty of 40% of its value.
- Contracts use their own random stream, so they never change market prices.

## Rival companies (companies.json, sim/companies.gd, the Rivals tab)

Eight specialists that are not on the map: Blackwater Colliery (coal), Cornish Ore & Stone (iron ore, limestone, copper ore),
Tees Coke & Gas (coke), Harlow Ironworks (pig iron), Tyne Steel (steel), Albion Copper Works (copper ingots),
Northern Rail & Engineering (rails, machinery) and Midland Tool & Die (tools). Each has outputs, inputs, an overhead, cash and a strength from 0 to 1.

- **Healthy is normal.** A healthy rival is already part of the market. What changes prices is *deviation*:
  - a weakened or bankrupt rival supplies less, so its products get dearer, and buys fewer inputs, so the basic goods it uses get cheaper
    (`price_sensitivity`, capped by `mult_min`/`mult_max`; the shift moves smoothly and also moves the price contracts are based on);
  - every healthy specialist makes its products' market deeper (`depth_bonus`: +30% for coal up to +50% for machinery), which thins out again when it fails.
    That is why a big order moves a market less while the rivals are well.
- **Their day.** At today's prices (spread and fee softened by `friction`) a rival earns outputs minus inputs, scaled by its strength, minus overhead.
  It idles when that margin is negative or an input costs more than `max_input_mult` times its base price, and then pays only `idle_overhead` of its overhead.
  Cash below zero shrinks its strength each day; with cash above the comfort level and a profit it grows back; past the debt limit it goes bankrupt.
  A bankrupt rival makes nothing for `revival_days`, then investors restart it weakened (`revival_strength`).
- **You can cause it.** Rivals trade at the real prices, including your own market pressure: keep a product cheap or its inputs dear for weeks and its maker fails.
  Dumping costs you money too, and with a small company the effect is slight (see "How much you move the market").
- **Why chains do not collapse.** Rivals feel only `rival_feel` (30%) of the price shift caused by other rivals' trouble. At 100% one failure toppled its customers and
  suppliers in turn and the sector stayed in depression for hundreds of days (Sam's finding, see `tests/rival_tuning.gd`).
- **Contracts.** A rival takes offers only for goods it makes. The better an offer pays the likelier (0.5%/day at +5% up to 15%/day at +35%, times its strength),
  never on the offer's first day, never when it is bankrupt, never when you own it. Switch off with `take_contracts: false`.
  Rivals use their own random stream, so the market and the contract board are not disturbed.
- **Buying one** (up to `max_owned` = 3): price = base value x (15% + 85% x strength), so a bankrupt one is a bargain and buying it restarts it. You get half of its daily profit
  as dividends and it stops taking your offers; it still trades as before, so buying it does not change the market. If it goes bankrupt while you own it, the stake is lost.
  Selling is possible after 30 days and returns 35% of the purchase price at that moment, so a quick flip is impossible and holding a healthy company is a slow loss
  unless the dividends pay for it. Sam's check: nursing a bankrupt Tyne Steel for about 40 days nets roughly a third of its full value, bought at 15%.
- `"enabled": false` in companies.json removes the rivals completely (prices and depth go back to the base values).
- **Growth.** Each company has a size (`scale`, 1.0 at the start, shown as "size x1.4" on its card). A healthy company that makes a profit and has comfortable cash
  reinvests `growth_reinvest` (30%) of what it keeps after dividends: `scale += spend / base_value x (1 - scale / growth_max_scale)`, so growth slows as it nears the
  cap (3.0). Size multiplies its margin, overhead, cash buffers, its pull on market depth and supply, its chance to take offers, and its **price**:
  a very successful company becomes steadily dearer instead of being worth its maximum from day one. In debt it shrinks 1% a day, and a bankruptcy restarts it at
  size 1.0 or less. A company you own grows too, but slower, because you take half its profit. Typical result after 300 days: average size x1.6 to x2.1 and about
  three busts per 1000 days across all eight, with no cascade. Sam's check: a healthy Blackwater held 300 days returns about 88% of its price (payback around 240 days),
  so buying a leader is a slow bet, not a free ride. Tunables: `growth_reinvest`, `growth_max_scale`, `min_scale`, `scale_decay`, `restart_scale`, `take_scale_cap`.
- Saves: version 9 at the time (now 10, see The invasion). Tests that count exact money turn rivals' offer-taking off.

## Surveys (map.json "survey", sim/survey.gd, Survey buttons in the build bar)

The 26 deposits of earlier versions are still visible from day one. Another 14 are hidden under the ground (9 at depth 1, 5 at depth 2, every ore). Deeper ones are bigger,
richer and dearer to buy. Pick **Shallow survey** ($1,200) or **Deep survey** ($3,500) in the build bar and click the map: it surveys a 7 x 7 area around the tile.

- A level 1 survey reveals depth-1 deposits in the area; a level 2 survey reveals depth 1 and depth 2. You pay whatever is found, so a poor guess costs money.
- Surveyed ground is tinted (lighter for shallow, darker for deep). A survey that would add nothing new at that level (every tile already surveyed that deep) is refused and free.
- Surveys are deterministic: the hidden deposits are fixed in map.json, there is no luck, only the question of where to look. Deep deposits wear a small D1 / D2 tag.
- A revealed deposit is used like any other (land price, mine, richness). Until then the tile looks like empty ground, so a factory may stand on it; the deposit shows once surveyed,
  and a mine there means demolishing the factory first. Loading a game keeps what was revealed, and a deposit under one of your mines is always shown.
- Tunables in map.json: `survey.radius`, `survey.levels.N.cost` and `name`; each hidden deposit carries `"depth": 1|2`.

## Automation rules (sim/rules.gd, the Rules view of the Orders tab)

Standing orders are a fixed amount for a number of days. Rules react to what you hold and run until deleted:

- **Keep at least N**: each day, buy what is missing to reach N.
- **Sell what is over N**: each day, sell the stock above N (N = 0 sells everything as it arrives).
- Options: a price limit (a keep rule pays at most, a sell rule accepts at least), a per-day cap (default and maximum 500), and for keep rules a cash floor.
  Pause and resume without losing the rule's history.
- Rules trade through the normal market (spread, fee, price impact), so they save clicks, not money. They never take you into debt and never overfill storage.
- When one cannot do its job (price outside the limit, no cash, no room) the log says so once, and again when it works normally again.
- **Churn guard (Sam):** a keep level above the sell level for the same good would buy and sell the same units every day and lose the spread each time, so it is refused
  (paused rules do not count; resuming one is checked). One rule of each kind per good, at most 12 rules.
- Order of the day: production, upkeep, standing orders, rules, rivals, market. Tunables in balance.json "rules": `max_rules`, `max_level`, `max_per_day`.

## The invasion (crisis.json, sim/crisis.gd, the time bar)

A fixed timeline, the same in every game. Nobody knows it is coming until the announcement.

| Phase | From | What happens |
|---|---|---|
| Peace | day 1 (1 Jan 1925) | business as usual |
| Warning | day 330 | telegram: objects fall from the sky. Markets panic: prices swing twice as much, spread +1%, prices start to sag |
| Invasion | day 390 | telegram: the first creature lands at the edge of your map. Shipping limits start, the crash begins |
| Siege | day 570 | (a name on the timeline: the pressure simply keeps growing) |
| Collapse | day 800 | |

There is no end. Everything grows with "crisis years" since the landing, until the company cannot hold on.

- **Time bar** (under the top bar): date, phase, the timeline with a marker for today, and the threat
  (days to the landing, then creatures on the map and the shipping limit). Before the announcement the future is a blank "?".
  The announcement and the first landing come as telegrams that pause the game.
- **Night falls.** From the announcement the whole game screen slowly darkens to a dusky blue, as if night were falling on the world:
  a little by the landing (22%), full night (50%) after 1.5 crisis years, then it stays there. The menu and the telegrams stay bright.
  It is one multiply layer (ui/night_overlay.gd) that never takes the mouse; tune or switch it off in crisis.json "night"
  (`max` is capped at 0.8 by the data check, beyond that text is unreadable; remove the section for no night).
- **The crash.** Each price is multiplied by `1 - (5% + 35% a year) x crash_weight` (limits 0.4 to 2.5). Civilian goods fall hardest
  (rails 1.4, machinery 1.3), war goods hold (steel 0.4, coal 0.5) and munitions (weight -1.2) get dearer.
- **The world market closes.** From the landing:
  - you may trade at most 900 units a day in all, whatever the goods, halving every 180 days, never below 15. Buying and selling count together. Rules and standing orders are clipped to it and say so;
  - the spread widens (+10% a year, at most +30%) and the fee rises (+3% a year, at most +9%);
  - markets thin out (depth -40% a year, down to 25%);
  - contract offers arrive less often (-60% a year, never below 10%).
  The Market tab shows all of it for the selected good.
- **Rivals.** Nobody expands after the landing. Each pays a crisis burden of `overhead x 3.0 x years x size^0.3`, which is lighter, size for size,
  on big companies. A company that fails after the landing is not restarted by investors; you can still buy it.
  Measured (`tests/crisis_rival_tuning.gd`): small ones fail within about a year, mid-sized ones within 1.5 years, the biggest last 2 to 3 years or more.
- **Creatures** (their own random stream, saved: reloading a game never changes what comes). They land on the edge of the map,
  0.1 a day at first plus 0.0015 a day per day since the landing (at most 3 a day, 50 alive). Each walks to your nearest building and attacks it:

  | Kind | Health | Damage a day | Speed | When |
  |---|---|---|---|---|
  | Crawler | 40 | 6 | 2 tiles | from the start, rarer later |
  | Strider | 120 | 14 | 1 tile | more common every month |
  | Colossus | 400 | 35 | 1 tile | after about 10 months |

  Health grows 40% and damage 25% per crisis year. With nothing of yours on the map they wander off after 12 days.
  Nothing can be built on a tile a creature stands on.
- **Damage.** Buildings have health (mines 100, factories 120, warehouses 90, defenses their own). A building that has lost any health stops working
  and pays idle upkeep until repaired. Its damage bar appears on the map only once it has been hit. Repair from the inspector: 50% of the
  build price for full damage, in proportion for less. At 0 it is destroyed: the tile is freed (a mine's deposit stays), and a destroyed
  warehouse loses the goods that no longer fit.
- **Defenses** (new group in the build bar, need munitions):

  | | Cost | Upkeep | Reach | Damage a day | Ammunition per day of firing | Health |
  |---|---|---|---|---|---|---|
  | Machine-gun nest | $2,000 | $12 | 2 tiles | 30 | 1 munitions | 160 |
  | Field battery | $7,500 | $30 | 4 tiles | 80 | 3 munitions | 240 |

  Each fires at the nearest creature in reach, first thing each day. No munitions, no fire (said once in the log). A stopped defense does not fire.
  A damaged defense keeps firing: it is built to take hits. Placed on the edge of a works, they draw the attacks.
  The **Cover** button on the map (key C) shows the reach of every defense; the inspector says how many defenses cover a building.
- **Munitions**: a new good (base $25), made by the **Munitions works** (1 steel + 2 coal -> 6 munitions, 3 batches a day) or bought while shipping allows.
  The Army depot asks for it in contracts.
- **Darkness and searchlights** (crisis.json "darkness"). Defenses aim worse as night falls: damage x `1 - 0.5 x darkness`, where darkness goes from 0 at the announcement
  to 1 in full night (1.5 years after the landing). A lit **Searchlight tower** (Defenses group, $3,000, upkeep $10, crew 2, reach 4 tiles, burns 1 coal a night)
  cancels the penalty for every defense it reaches, in proportion to its own crew. Out of coal it goes dark and says so once. The **Cover** button also shows its reach (amber).
- **Lights in the night** (ui/night_lights.gd): running buildings glow warm with lit windows above the night layer, so your works stay visible; idle, damaged
  or unmanned ones stay dark. A lit searchlight lights the ground it covers.
- **Hired labour after the landing** (crisis.json "labour"): of the empty places in a crew, hired workers fill 70% on open ground at the landing (-40 points a year,
  never below 5%) and 100% on ground a supplied defense protects (-30 points a year, never below 20%). Those who come to safe ground work for less:
  the wage drop of the year (15% at the landing, +30 points a year, at most 75%) x `(15% + 85% x safety)`; repairs get it on 80% of their price,
  new buildings on 50% (land never). Safety comes only from defenses that are not stopped and have munitions (nest 0.5, battery 1.0, at most 1).
- **Sam's checks** (`tests/crisis_test.gd`): in the first 120 days of the invasion no building loses more than 45 health in a day and none goes from full to nothing in one day;
  reloading a save gives the same creatures and the same damage; repairs cost half the build price for full damage, so repairing beats nothing but defending.
  `tests/crisis_probe.gd`: an undefended small base is gone about 3 months after the landing; the same base with 6 nests and a battery, kept in munitions and repaired,
  holds until the collapse phase (about day 750 to 900).
- **Easier on the eyes.** The interface palette (ui/style.gd) was darkened and warmed: paper from #efe6d2 to #cdc3aa, the map sheet from near white (#faf5e8) to #ddd4bc, the desk from #b8ab8e to #8f8469, ink slightly darker for contrast. Every screen takes its colours from that file.
- `"enabled": false` in crisis.json gives back the game without the invasion.
- Order of a day: crews are filled, production, upkeep, rivals, market, then the new day: standing orders and rules (at dawn, against the new day's shipping allowance, which they share with your hand trades), crisis (searchlights burn, defenses fire, creatures move and attack, new ones land), your people (food spoils, they eat, the hungry and homeless leave, newcomers arrive), crews for tomorrow, events, contracts.
- Saves: version 11 (older saves are refused, as before).

## Light layers and the desk lamp
- The searchlight beams are their own layer (`ui/sweep.gd`) and redraw every frame, so they turn smoothly; the other night lights redraw 15 times a second, the fires 30.
- Every light layer is clipped to the map (`ui/map_clip.gd`), so nothing glows over the panels. A creature caught in the searchlights' ground is drawn brighter and glows, with no ring; outside them it has no glow.
- The interface has its own light, a desk lamp (`ui/desk_lamp.gd`): a wide warm beam slants down from above the screen and swings slowly (28 s there and back, about 35 degrees each way) across every panel; the interface out of the beam is dimmed 20%. The map is a hole in it and is untouched. Menu: "Desk lamp (animated)".
- "Show fps and lag spikes" (menu, off by default; `ui/perf_meter.gd`): a small readout top left with frames a second, the worst frame of the last 10 s, and the number of spikes (a frame of 40 ms or more and 2.5x the usual) with the last one.

## Lag spikes on a large base (found with "Show fps and lag spikes")
- Moving the mouse redrew the whole map each time it crossed into another tile (about 20 ms of script on a 380-building base). The hover now has its own thin layer (`game/map_layer.gd`), with the coordinate margins and minimap on a layer above it, so the mouse redraws only an outline.
- The Production tab listed every building as its own row (walls and track included: thousands of controls, rebuilt on every click while the tab was open). It now has one row per kind of building, with a count, how they stand (worst first) and a "Show next" button that goes through them; "Needs attention" shows 30 rows at most.
- Staffing and upkeep looked up each building's safety one by one; they now take the safety map and the labour rates once per pass (a build costs about half what it did). The top bar works out the upkeep once instead of twice.
- `tools/perf_probe.gd` times these on a late-game base (needs xvfb).

## Not built yet

- Sound: real recordings could replace the made-up sounds one by one, same names.
- Look: woods and the river could block building (or cost to clear), spoil heaps could grow beside mines, trains could run on open railway lines, soot could deepen with the years.

Reputation, transport costs between regions, factory upgrades. `GameState.advance_day()`
has the planned order of steps marked in a comment.

## The story

Three turning points come as a newspaper front page, "The Continental Courier", which pauses the game (Esc or the button puts it away):
the warning (strange objects fall from the sky), the first landing, and the collapse ("Paris has fallen"). Each has a headline, a
drawn picture (`ui/newspaper_picture.gd`), two articles, a short item, a small advertisement, and a dark box "From your office" with what it
means for your works. The text is in `data/crisis.json` under `press`; without it the same news comes as a telegram.
`tools/shot_scenarios.gd` has `paper_warning`, `paper_landing` and `paper_collapse` to see them.

## Storage

Mines fill the store first each day, before standing orders and rules trade at dawn, so a rich coal mine used to leave no room to buy anything else.
A mine now stops once its good takes half of the store (`mine_share` in balance.json), and still leaves the last tenth for factories (`storage_reserve`).

## The open country

The map is 44 x 28: the old 40 x 24 ground with 2 tiles of open country all round (`margin` in map.json). The open country has no
deposits and nothing can be built on it ("border" in `check_placement`). Creatures come in at the very edge of the map and cross it. It is drawn
with a dusty tint and a dashed fence along the edge of the ground you can build on. The gates stand on that fence, and their rails and the roads carry on out to the map's edge.
Walls can no longer close against the map edge: creatures walk round through the open country.

## One shipping allowance

The daily shipping limit used to apply to each good on its own (60 units of coal and 60 of iron ore and so on), so ten goods could ship ten times as much.
It is now a single total: every unit bought or sold, of any good, uses the same allowance (`Market.trade_used`, `trade_room`). The numbers were multiplied
by 3 to keep a typical trader about where they were: base 180, gates +270 / +360 / +600, extra warehouse +75, 900 at the landing, minimum 15.
Price impact is still worked out good by good (`volume_today`). Dear goods now ship better than cheap ones for the same allowance.

## The crisis at night

- **Dusk colour.** The night's tint no longer stays one blue: it follows how far the night has got (`night.gradient` in crisis.json). A warm orange dusk
  over the warning and the landing (22% dark at the landing, was 12%), then plum, then the blue of full night. Remove `gradient` for the one `color`.
- **Ruins and fires.** A destroyed building (not walls or track) leaves a scorched patch that stays until something is built on the spot (the newest 150 are kept,
  saved with the game; older saves load without them). For `ruins.burn_days` (14) days it also burns: flames, sparks, a glow and black smoke, all dying down (`ui/fires.gd`, `ui/chimneys.gd`).
- **Creatures.** Only one standing on ground a searchlight covers shows: it gets a faint cold green glow and is drawn brighter. In the dark nothing gives it away, which is what the searchlights are for.
- **Searchlight sweep.** A pale beam turns slowly (about 14 seconds a round, each tower out of step) inside the square each lit searchlight covers; the lit ground itself is unchanged.
  Menu: "Searchlights sweep (animated)", on by default.
- `tools/shot_scenarios.gd`: `night_crisis`, `dusk_early`, `dusk_mid`.
