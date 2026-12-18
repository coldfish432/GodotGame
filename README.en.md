# 罗德岛的日常 / Rhodes Daily

[中文](README.md) | **English**

![Title screen](docs/screenshots/title.jpg)

A single-player PC game: a top-down, real-time loot-and-extract ARPG with Rhodes Island base management on top. An Arknights fan game made in Godot 4.7, playable in Chinese and English.

You play the Doctor. At the base you take contracts and gear up, then lead an operator into the field and fight your way down floor by floor, pulling out once you've gathered enough. Extract and everything in your pack comes home; die down there and everything that wasn't insured is lost. What you bring back gets sold, processed and traded to expand Rhodes Island.

---

## Field Operations

### Regions

![The four regions: Chernobog mines, Lungmen, the Sami snowfields, Siracusa](docs/screenshots/regions.jpg)

| Region | Setting | Signature mechanic |
|---|---|---|
| Chernobog Mines | Mine caves, tunnels, Originium veins | Originium Contamination builds up the longer you stay; the deeper, the more dangerous |
| Lungmen | Upper and Lower City streets, day or night at random | Barricaded streets, neon alleys, the Rat King's turf |
| Sami Snowfields | Woodland, rock terraces, frozen stone bridges | Chill keeps building; warm up at campfires; at its worst a blizzard rolls in |
| Siracusa Old Town | The old quarter at dusk and on rainy nights | Blood Debt: the more you kill, the more and deadlier the assassins the Families send |

Each region has its own enemy roster, weather, lighting and regional gear. Enemies come from the matching factions of the original game, with many kinds of attacks.

![Siracusa on a rainy night](docs/screenshots/siracusa-rain.jpg)

### What's on the map

- **Vaults**: hidden behind walls, with clues at the foot of the wall; open one to find guards and a chest.
- **Traps**: stepping on one hurts, may crowd-control you, and raises Threat.
- **Traces**: marks left by Missing operators; follow them to bring the operator back to Rhodes Island.
- **Points of interest**: supply piles, equipment and bodies to search.
- **Boon devices**: pick one of several relics.
- **Bounty targets**: elite enemies a contract asks you to hunt.
- **Minimap**: shows explored areas, exits and combat loot.

### Route map

![Route map](docs/screenshots/route-map.jpg)

A run follows a roguelike route map. Each stretch is a branching route where only the next step is clear and everything past it is blurred. At every floor's exit you choose which path to take next.

### Guardians and bosses

![Patriot](docs/screenshots/boss-patriot.jpg)

Guardians hold fixed depths. Each region also has a boss who returns again and again further down, stronger every time:

- Chernobog: **Patriot**, guardian Crownslayer
- Lungmen: **The Rat King**, guardian Skullshatterer
- Sami: **Eikthyrnir, the Scar of the Shattered**, guardian Hollow Snowpriest
- Siracusa: **Zaro, the Lord of Wolves**, guardian Father Agnir

### Combat

![Hellagur's skill](docs/screenshots/combat-hellagur.jpg)

- **Real-time**: click the ground to move, click an enemy to attack; skills sit on the hotbar.
- **Reading attacks**: every enemy winds up before it strikes, and elite and boss area attacks paint a warning zone on the ground. Watch for it and get out.
- **Aggro**: an enemy you hit chases you until it loses you, then goes home, so you can pull and kite.
- **Damage types**: physical, arts, and four elements (Burn, Chill, Erosion, Nervous). Both sides have matching resistances, and elemental damage builds up on the target.
- **Buffs and debuffs**: haste, slow, stun, silence and more, visible on operators and enemies alike.
- **Threat**: the longer you stay on a floor, the higher it climbs. It draws patrols, makes enemies stronger and carries over to the next floor. Dawdling costs you.
- **Regional meters**: Contamination, Chill and Blood Debt each wear on the operator; keep them down with potions, campfires, or by leaving fast.

### In-run progression

![Loot on the ground](docs/screenshots/field-loot.jpg)

- **Relics**: from Integrated Strategies, collected fresh every run, and able to change how you play.
- **Potions**: healing and all kinds of buffs, with an auto-drink setting.
- **Traders**: Cannot shows up at random selling relics, gear and potions and buying your goods; Closure runs the camps; travelling merchants sell regional potions.
- **Events**: random encounters on the road where different choices lead to different outcomes.
- **In-run saves**: save and quit at any time and pick up on the same floor next time.

![Cannot's shop](docs/screenshots/trader-cannot.jpg)

### Extraction and settlement

![Extraction settlement](docs/screenshots/settlement.jpg)

Not every floor has an extraction point, and camps only appear at fixed depths. After you extract, the settlement screen lists everything you brought back item by item, with one-click storage; finished contracts are handed in here.

---

## Operators

![Operator window](docs/screenshots/operator.jpg)

The Doctor travels with the squad and gives orders; you control the deployed operator, and PRTS calls the action throughout.

### Nine operators

Amiya, Lappland, Hellagur, Rosa, Hoshiguma, Lin, Typhon, Santalla, Texas.

### Getting and growing them

- **Recruitment**: recruit new operators in Personnel.
- **Missing operators**: some operators go missing in the field and have to be tracked down by their traces; bringing one back opens the matching base department.
- **Levels and points**: earn experience in the field and spend attribute and skill points freely; each operator has their own skill tree.
- **Elite promotion**: spend materials to promote an operator, unlocking higher-tier weapons and skills.
- **Own gear**: each operator wears their own set, and the whole set swaps when you change who deploys.
- **Injury and treatment**: a downed operator is badly injured and has to be treated in Medical before deploying again; send someone else in the meantime.
- **Full stats**: the operator window lists every final stat.

---

## Loot

![Gear tooltip](docs/screenshots/gear-tooltip.jpg)

### Drops

- Enemies, elites, bosses, vault chests and points of interest all drop loot, and it gets better the deeper you go.
- Drops include gear, PRTS materials, potions, collectibles, cases, regional goods and contraband.
- Items on the ground have name plates coloured by quality, and you can set a pickup filter.

### Gear

- Weapons, armour, accessories and more across several slots; each operator wears a full set.
- Each of the four regions has its own weapon and armour designs (melee, ranged, staff) with different looks and innate stats.
- Regional affixes that only appear on gear dropped in that region.
- Six rarity tiers, from common to legendary.
- Random prefixes grouped into effect families, with possible double prefixes and rolled values.
- Physical, arts and the four elemental damage types, with matching resistances.
- Every boss has its own gear and set bonuses.
- Standard-issue gear: free from the Loadout Bench and bound to a contract, so you never head out empty-handed.

![Inventory](docs/screenshots/inventory.jpg)

### Pack and depot

- The pack and the depot are both grids; items take up cells by their shape and can be rotated.
- A main pack plus several pages of pouches, and a Secure Pouch you keep even if you die.
- Cases gather items of one kind together and can be upgraded.

### Crafting

![Loadout Bench reforge](docs/screenshots/workbench-reforge.jpg)

- Loadout Bench: reforge, calibrate and fine-tune prefixes.
- Targeted reforging: opens once your standing with the Lungmen Chamber of Commerce is high enough.
- Workshop: turns materials into higher-grade materials and finished goods.
- Research Dept.: unlocks higher-tier prefixes and crafting options.

### Risk and insurance

- Die in the field and you lose what's in your pack.
- Insure gear before you set out; insured gear you didn't bring back is later returned by a Rhodes Island squad.
- Runs have random extraction points and camps, and when to leave is up to you.

---

## Rhodes Island

![Bridge hall](docs/screenshots/base-hall.jpg)

A base you walk around in, with stations for dispatch, the Loadout Bench, the depot, Medical, the Pharmacy, shops, the Workshop, Personnel, the Research Dept., Construction, the Sand Table, the Exchange and more.

---

## Economy and the Exchange

![Exchange](docs/screenshots/exchange.jpg)

Outside Rhodes Island a Terran economy keeps running: nine regions, each with its own treasury, currency and central bank; factions and firms that produce, hire, pay tax, trade and borrow; residents who earn wages, spend and save. What you bring back from the field is turned into money through this market, and Rhodes Island's daily running costs are paid from it too. You can be nothing more than a seller of goods, or trade stocks, play FX, use leverage, or even play the finance game alone.

### Time

- Rhodes Island time runs 8× real time: three real hours are one Rhodes trading day, and a Rhodes year is about 45 real days.
- Prices, the daily ledger, interest, dividends, research and processing run on Rhodes time. Insurance returns, crop growth, special-stock restocks, Sand Table voyages and Penguin Logistics deliveries still run on real time.
- The market moves while the game is closed. Loading a save catches up at most one real day (eight Rhodes days) of trading; past that, the whole world pauses together.
- "Daily" income, costs and rates are scaled by the multiplier, so in real time you earn and spend at the same pace whatever the multiplier is.

### Currency

- **Pure Gold**: the in-run currency, essentially gold. It is the Exchange's unit of settlement, and every national currency is quoted against it.
- **LMD**: the out-of-run currency, essentially the dollar, spent on construction, research, recruitment and running costs. Every amount you see is shown in LMD.
- **Ten currencies**: LMD, the Columbian Gold Note, the Victorian Pound, the Sargon Dinar (pegged), the Leithanien Ducat, the Ursus Ruble, the Kjerag Franc (a safe haven), the Kazimierz Zloty, the Siracusan Lira and the Sami Krona, each with its own FX pair, plus crosses.
- **Rates follow money flows**: trade surpluses and deficits between regions, capital flowing in and out, safe-haven demand, rate differentials and events all move exchange rates, and extremes slowly revert.
- **Local-currency pricing**: each region's prices, wages, firm accounts and faction quotes are in its own currency. When a currency weakens, that region's goods get cheaper, exports rise and imports cost more.

![FX](docs/screenshots/exchange-fx.jpg)

### Nine regions

| Region | Currency | Local factions | Resident listed firms | Notes |
|---|---|---|---|---|
| Lungmen | LMD | Lungmen Chamber of Commerce, the Rat King's Lower City, Penguin Logistics | Swire Group, Penguin Logistics | Its regional index is the "Yan Index" |
| Columbia | Gold Note | Rhine Lab | Blacksteel Worldwide, Raythean Industries, Volvotech-Kinski | The most firms |
| Kazimierz | Zloty | Kazimierz General Chamber of Commerce | Mieszko Industries, Sunherb Pharmaceutical Group | |
| Siracusa | Lira | — | Venezia Vehicle Company | High rates; a currency that keeps weakening |
| Rim Billiton | Pure Gold | — | Longitudinal Laterite Company, Sun Valley Industries | Uses Pure Gold directly |
| Ursus | Ruble | Ursus Northwest Mines, Reunion Remnants | — | Heavy military spending, chronic deficits, unstable |
| Kjerag | Franc | Karlan Trade | — | A frugal treasury and a safe-haven currency |
| Sami | Krona | Sami Woodland Tribes | — | No state profit tax, only a tribal levy on wages |
| Victoria | Pound | — | — | Small firms only; lives on local production |

Every region has:

- **A treasury**: collects profit tax, turnover tax, income tax on wages and tariffs, and pays for public purchases and civil-service wages. When it runs short it issues government bonds; too much debt brings downgrades, and in the extreme the government defaults.
- **Stability**: moved by events, unemployment and austerity, and in turn affecting local output and the currency.
- **A central bank**: resets the policy rate every 7 days from inflation, growth and stability, while keeping an eye on the money supply (see "Monetary anchor" below).
- **A regional index**: built from the market value of local listed firms, the net assets of unlisted firms and the value of local factions, and tradable as a CFD.

### Factions

Lungmen Chamber of Commerce, the Rat King's Lower City, Rhine Lab, Karlan Trade, Ursus Northwest Mines, Reunion Remnants, Sami Woodland Tribes, Kazimierz General Chamber of Commerce, Penguin Logistics.

- **Industry**: each faction produces some goods and consumes others. It sells its output to the market and uses the income to pay local workers and taxes to its region. It produces more when cash is tight and less when it's flush.
- **Market making**: each faction buys and sells at its own post, quoting the pack price × (1 + its own basis). Factions differ in hours, fees and temperament; some only open at night, some only appear on the black market or in the field.
- **A mind of their own**: factions hoard, dump, arbitrage, borrow, buy stocks and invest in capacity; they have relationships and feuds with each other and react to events. After several days of seeing the same buyer, they learn to front-run it.
- **Composite indices**: each faction has its own index line, built from its industry value and books, tradable as a CFD.
- **Standing with Rhodes Island**: six tiers: Indifferent, Neutral, Friendly, Honored, Revered, Exalted. Each rank-up brings a gift and unlocks special stock, insignia and outposts; the better the standing, the better the prices.

![Faction relations](docs/screenshots/factions.jpg)

### Firms

- **48 firms**, all from the original game: 10 resident listed firms plus a pool of small firms, with at most 10 small firms listed at any time.
- **Operations**: each firm has inputs, products or services, revenue, costs, R&D, depreciation and dividends. Inputs are bought on the goods market, products are sold at the posts or retailed to residents, and service firms take a share of local residents' spending on services.
- **Listing and delisting**: new issues follow an IPO calendar you can subscribe to. Every quarter firms are checked; one that falls short gets an *ST tag, and if it still falls short the next quarter it is delisted and wound up. A share worth less than 1 LMD must be consolidated; one that gets too high is split or issues new shares.
- **Corporate actions**: dividends (some in cash, some in Pure Gold or materials), buybacks, new issues and restructurings. Firms launch tender offers on each other, which can fill completely, fill partly or fail.
- **Credit ratings**: eight grades from AAA to C, which set the spread on corporate bonds. A firm short of money issues bonds first, then borrows, and if it can't hold on it defaults.

![Listed firms](docs/screenshots/exchange-firms.jpg)

### Residents

- Each region's residents come in three bands (workers, clerks and the well-off), each with its own cash and wages.
- Wages rise and fall with unemployment and are recalibrated to prices daily. Residents spend on retail goods and services and save the rest, and interest on their deposits goes into their pockets.
- Unemployment depends on how much firms and factions hire and on the local treasury.
- **The Infected**: catastrophes, mine disasters, Reunion and similar events push up the share of Infected, who find work harder to get. The share halves in about 45 days.

### Where the money comes from and where it goes

- **Every coin has a source and a destination**: what a buyer pays goes to the seller, wages go to residents, taxes go to the regional treasury, interest flows from borrowers to savers. The books are audited every day, and money appearing from or vanishing into nowhere stays under a millionth of a day's GDP.
- **Rhodes Island is in the books too**: every coin Rhodes Island pays or receives has a counterparty: fees go to the local faction, contract rewards come from the issuing department's faction, upkeep goes to the region you're docked in, and operators' wages go to their home countries.
- **The outside world**: the rest of Terra is the counterparty of last resort. Goods nobody takes are sold to the outside world, which stores them and slowly sells them back onto the market.
- **Credit**: idle money from every party goes into a credit pool and is lent to those who need it, at rates that move with how tight credit is. Factions and firms borrow, and regions issue government bonds.
- **Monetary anchor**: central banks keep money-supply growth at about 6% a year, steering it with a rate corridor and central-bank bills. Money won't inflate without limit, but it isn't frozen either.
- **Pure Gold**: Pure Gold has its own ledger: a stock held by known holders, about 2% a year from mining, and a price driven by real rates, safe-haven demand, central-bank reserves and the jewellery trade. Rim Billiton is on a gold standard.
- **Business cycle**: goods, factions, market mood and credit conditions combine into a business-cycle index. In good times demand is strong, rates are low and firms expand; in bad times everything shrinks.

### News and events

- News comes as breaking news, rumours, announcements and black swans, and events link to each other: a rumour may later be confirmed or denied.
- Events really feed into the simulation, changing capacity, trade volumes, tariffs, regional stability, prices and credit conditions. The other way round, major shifts the simulation produces (austerity, unrest, government defaults, rate moves, a surge in Infected) are reported as news.
- Seasonal events follow the real calendar.

### What you can do

**Selling and buying goods**

- Goods from the field are packed by category into trade packs (one key, P, packs everything) and sold on the Exchange to whichever faction bids best; packs you buy can be unpacked and used.
- Twelve kinds of trade pack: building materials, electronics, medical, crops, fuel, cold-weather supplies, Originium, upgrade materials, contraband, weapons, armour, accessories. Each pack has one candlestick line, and each faction adds or subtracts its own basis on top.
- Loose items and gear are sold on consignment through Closure; Penguin Logistics ships goods between regions; the Processing Dept. processes and packs loose goods.
- Selling in bulk pushes the price down and buying in bulk pushes it up.
- **Cornering**: market depth depends on stock, cash and risk, so hoarding a scarce pack can squeeze the price up for real profit. Hoard too blatantly, though, and the factions turn on you: purchase limits, refusals, double fees, and your position made public.

**The Exchange**

- Spot trading, plus four kinds of resting order: limit sell, stop sell, limit buy and conditional sell.
- Forwards: 1 hour to 3 days, delivered at expiry, with a faction on the other side.
- CFDs: go long or short on goods, FX, stocks, regional indices and faction composite indices, with 1–888× leverage, take-profit and stop-loss, and margin calls or forced liquidation when margin runs short. The issuer hedges and sets its own leverage limits.
- FX: ten currency pairs, for conversion or CFDs.
- Stocks: subscribe to IPOs, trade, collect dividends; shares you hold can be sold at the offer price when a tender offer comes in.
- Bonds: government and corporate bonds, with rates that follow the policy rate and the rating; corporate bonds can default. Government bonds are issued on their own schedule: announced three days ahead, with one day to subscribe.
- Funds: existing funds and regional index funds that hold real positions.
- Deposits and loans: demand deposits, time deposits and Pure Gold certificates; Closure acts as Rhodes Island's finance arm, lending to it and setting credit lines.
- **Rhodes Island's credit rating**: shown on the credit page; it sets how much you can borrow and at what rate.
- **Vault**: you can keep LMD "under the bed". It earns no interest and stays out of the money supply.
- Automated strategies: several quant strategy templates that trade with their own funds, with adjustable parameters, backtests and stop lines.
- **Your own fund**: bundle strategies into a Rhodes Island fund. Its sub-strategies place real orders; it has an investor register, management fees and a high-water-mark performance fee; it can suffer a run on the fund; and wash trading or front-running brings scandal.
- Assets page: net worth, positions, liabilities and the business-cycle index at a glance.

![Automated strategies](docs/screenshots/exchange-strategies.jpg)

**Contracts and voyages**

- On the Contract Board, departments post Delve, Hunt, Recover, Deliver and Transport contracts; you can hold up to 3 at once.
- Sand Table voyages: sail Rhodes Island to other regions to take bulk orders and transport contracts, and run medical stays there.

![Sand Table voyage](docs/screenshots/sand-table.jpg)

![Workshop](docs/screenshots/workshop.jpg)

### Running Rhodes Island

- Every day has running costs: facilities consume materials, operators draw wages, the Canteen needs rations. Once fully built, daily costs come to about a fifth of income.
- Fuel reserve: voyages and operations burn fuel, which you can buy by the barrel on the Exchange.
- Spare money can go into bonds, time deposits, automated strategies or your own fund.

### New save

A new save asks two things:

- **How to play**
  - **Full game**: start with field runs and base building, and unlock the Exchange step by step.
  - **Finance**: the market only. You start with 1,000,000 LMD and a fully upgraded Exchange, and daily costs still apply; physical goods can only be delivered through Penguin Logistics, and trade packs can only be bought.
- **Market size**: Vast, Moderate or Small. The smaller the world, the further Rhodes Island's money moves it.

### Outside the game

- Exchange terminal (work in progress): watch the market and place orders without launching the game. While the game is open, the game wins.
- Ticker window (work in progress): prices only, with Windows notifications.

---

## Main Story

![Amiya](docs/screenshots/story-amiya.jpg)

The base has a main storyline.

---

## Running

**Engine:** Godot 4.7.2 (official), **Forward+** renderer, **D3D12** driver on Windows (Vulkan picks the integrated GPU on the development laptop). Starting point: an empty Godot project, September 2026; no template or demo code. Credits and every tool: [SOURCES.md](SOURCES.md).

**From source (Windows):**

1. Install Godot 4.7.2 (standard build) and clone this repository.
2. Import once (first import takes several minutes):
   `Godot_v4.7.2-stable_win64_console.exe --headless --path . --import`
3. Run the game: `Godot_v4.7.2-stable_win64.exe --path .` — or open `project.godot` in the editor and press F5 (main scene `game/main.tscn`).

**Exported build:** `Godot_v4.7.2-stable_win64_console.exe --headless --path . --export-release "Windows Desktop" ../build/RhodesDaily.exe` writes one executable with the pack embedded (needs the 4.7.2 export templates). The A10 build's size and SHA-256 are in [evidence/a10/EXPORT.txt](evidence/a10/EXPORT.txt); the executable itself is not in GitHub (over 25 MB).

### Controls

| | |
|---|---|
| Move | left-click the ground (no keyboard movement) |
| Attack | left-click an enemy |
| Hotbar | right mouse, Space, Q, 1–5 (dash, skill, potions as bound) |
| Interact | E |
| Panels | B pack, C operator, R relics, M map, J contract |
| Camera | wheel zoom, Z / X turn, middle-drag, PgUp / PgDn tilt, Home reset |
| Base stations | D dispatch, W workbench, I logistics, S stash, O contract board, H medical; Enter PRTS terminal; Tab station overview |
| Menus | arrow keys + Enter / Space; Esc back and pause |
| AI overlay | F3 (enemy states, sense rings, aggro) |

Every key except Esc can be rebound in Settings → Key bindings.

## Assignment 10: brief to export

[CHANGE-BRIEF.md](CHANGE-BRIEF.md) (the brief, predictions and dated revisions), [GDD.md](GDD.md) (the A4 design document with status labels), [TEST-REPORT.md](TEST-REPORT.md), [PERFORMANCE.md](PERFORMANCE.md), [FRICTIONAL.md](FRICTIONAL.md), [HANDOFF.md](HANDOFF.md).

**State claimed: export-ready (Windows Desktop, Forward+).** `--export-pack` and `--export-release` both exit 0, the pack listing has no tests, tools or design files and carries the music, and the exported executable runs headless with a clean log ([evidence/a10/EXPORT.txt](evidence/a10/EXPORT.txt), [pack listing](evidence/a10/export_pack_listing.txt)).

**Game-AI element:** the Assignment 9 enemy state machine (IDLE → CHASING → RETURNING, aggro meter, leash, guard squads) in every field floor of all four regions, with the F3 overlay. A10 audit: a chase now survives save-and-quit ([audit](tests/audit_a10_save_chase.gd), before/after logs in `evidence/a10/`).

**Persisted data:** the save slots (since 2026-10-23) and, new in A10, `records.json` — the deepest floor per region, shown on the title screen, kept across slots. Rules: version read first; the whole file validated before anything live changes; corrupt files copied to `.corrupt`; newer versions read-only, never overwritten; unwritable folders warn and play goes on; writes go to a temporary file, then rename. A main save from a newer version now turns saving off instead of being overwritten.

### Tests

All through `bash scripts/run-test.sh <test>.gd <mode> [timeout]` (Git Bash). It points `APPDATA` at `../scratch-home`, so no test touches your saves, and fails on a non-zero exit or any SCRIPT/SHADER ERROR line.

| Command | Time mode |
|---|---|
| `bash scripts/run-test.sh test_records.gd 60` | fixed 60 fps |
| `bash scripts/run-test.sh test_save_rules.gd 60 300` | fixed 60 fps |
| `bash scripts/run-test.sh test_menu_keyboard.gd 60 600` | fixed 60 fps |
| `bash scripts/run-test.sh audit_a10_save_chase.gd 60 900` | fixed 60 fps |
| `bash scripts/run-test.sh test_a9_r1_sense.gd 60` … `test_a9_r8_squad_release.gd 60`, `test_a9_overlay.gd 60`, `test_a7_pins.gd 60` | fixed 60 fps |
| `bash scripts/check-teach.sh` (A9 `teach/`: solution passes, starter fails on assertions) | fixed 60 fps |
| `bash scripts/run-test.sh <test>.gd realtime 1500` for each suite in `tests/run_all.ps1` | real time |
| `bash scripts/a10-sweep.sh 12` — all of the above, 12 at a time, and a check that the real save folder did not change | both |

Results: [TEST-REPORT.md](TEST-REPORT.md).

### Pitch ledger (Assignment 8 "will exist")

| Item | Result | Evidence |
|---|---|---|
| Music for regions and combat, credited | **Delivered** | `audio/music/` (four field loops, four boss themes, stings); [SOURCES.md](SOURCES.md) |
| Balanced cross-system economy with a balance log | **Changed**: added economy-system gameplay (fiscal, firms, credit, FX, funds); balance unproven by players | [FRICTIONAL.md](FRICTIONAL.md), [GDD.md](GDD.md) R8 |
| Bug-test pass with a rerunnable report from a fresh clone | **Delivered**: fresh clone, 152 suites, 149 passed; one real fresh-clone defect found and fixed (a test fixture kept out of Git, `f4a09f0c`); two real-time intermittents listed, not weakened | [TEST-REPORT.md](TEST-REPORT.md) "Clean clone" |
| Measured first sixty seconds and a committed profiling log | **Delivered**: base controllable 23 s after launch, field map at 30 s (scripted route, real time); A9 and A6 cost logs re-run | [evidence/a10/first60.txt](evidence/a10/first60.txt), [PERFORMANCE.md](PERFORMANCE.md) |

### Films

Both films show game-source revision `d0f3625d`; every take is scripted input, labelled as such. The MP4s are not in GitHub; their reel documents are under `youtube/`.

| Film | File | SHA-256 | Link |
|---|---|---|---|
| Walkthrough (279.1 s, 4K) | `claude-liam-rhodes-daily-walkthrough.mp4` | `d9f428de539935b5f3dce97b5b8c01eb9ada607f7a2afcad1084e20e8fa0ed6e` | https://youtu.be/Sl7tyJlK4jM |
| GDD defence (345.1 s, 4K) | `claude-liam-rhodes-daily-gdd.mp4` | `140eba5531c172e2556ec40e45046e8838667de09319c73208b2f7da191f207d` | https://youtu.be/QgXgpED9Yys |

### License

My own contributions are MIT-licensed ([LICENSE](LICENSE)). Arknights names and designs belong to Hypergryph and are not covered.

---

## Copyright

A non-commercial fan work. Arknights, Rhodes Island, PRTS and their characters, factions and regions belong to Hypergryph.
