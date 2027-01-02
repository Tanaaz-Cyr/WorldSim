# WorldSim

**A native macOS planetary weather simulator built with Metal and Swift.**

WorldSim renders a living 3D planet in real time and runs a coupled atmosphere model on top of it.
Oceans evaporate, winds carry heat and moisture, clouds condense into rain and snow, and tropical
cyclones spin up, roam and decay. The composition of the atmosphere is part of the model: move the
CO₂, CH₄ or H₂O sliders and the climate, pressure, wind field, cloud cover, rainfall and storm
frequency all respond.

On top of the weather runs a civilisation layer that begins in **3000 BC**: you create nations with
their own colour, government and people, settle them on the globe, and watch them farm the land,
expand their borders, found cities, trade and research through a 561-technology tree, and go to war
over territory, resources and ambition.

![WorldSim](docs/screenshot.png)

## Highlights

- **Metal-rendered globe** — procedural albedo and height textures, normal-mapped terrain, ocean
  specular glints, a translucent cloud shell, atmospheric limb scattering, night-side city lights,
  a star field with a soft Milky Way band, and a slowly moving sun.
- **Cloud-driven weather model** — a 256 × 128 lat/lon grid integrates temperature, humidity,
  pressure, **two great cloud bands** — tropical/subtropical trade easterlies moving ocean cloud
  east-to-west and mid-latitude westerlies moving Atlantic/Pacific cloud west-to-east (plus polar
  easterlies) — and their Hadley/Ferrel meridional branches, a **land–sea/monsoon onshore
  circulation** that draws ocean cloud onto eastern continental margins, convergence, **mountains
  changing the wind direction** (blocked flow turns along steep slopes, with drag), orographic
  lift, **mountain rainfall enhancement** (high terrain adds lifted cooling, lowers the
  condensation threshold and raises rain efficiency, so mountains generally receive more rain
  than surrounding lowlands — even in dry regions such as Arabian or Indian highlands — and are
  far less likely to be desert), a **finite cloud-water reservoir**, precipitation, soil moisture and convective
  instability. Clouds form over the ocean from warm, windy, moist sea air, move with the wind, and
  **how much cloud arrives decides how much it rains**: thick cloud and windward/mountain lift
  rain heavily, rain removes water from the finite cloud budget so depleted cloud leaves downwind
  interiors and rain shadows dry, and dry descending air evaporates thin cloud. Subtropical
  subsidence is weaker over sun-heated continents, the mid-latitude storm/cloud band is wide and
  rain efficiency lets cloud travel deep across continents with vegetation recycling moisture, so
  **mid-latitude land (including Europe-style west coasts and eastern China/eastern USA-style
  margins) gets regular cloud rain and stays green**; deserts form only in genuinely warm dry
  interiors/rain shadows where little cloud survives, though an unusually thick cloud system can
  still bring a shower. Cyclones are tracked
  as moving systems that intensify over warm ocean, decay over land and are rendered as animated
  vortices with an eye, spiral bands and lightning.
- **Beards and moustaches** — men wear them as their age did: nearly all in the Stone, Bronze and Iron
  Ages, few in the century of wigs, whiskers and moustaches under steam. They are modelled in hair, follow
  the face as it moves, take the colour of the man's hair and go grey with him; soldiers wear them too.
- **Passing weather** — lows and fronts form, travel with the prevailing wind and fade, so rain comes
  in spells with dry days between. Every place gets about as many rainy and cloudy days, and as much
  rain, as its twelve-month table says (`WorldSim --rain-check` measures it).
- **True land colours** — the globe is coloured from the live biome map: rainforest and forest dark
  green, boreal forest blue-green, grassland light green, savanna yellow-green with groves, desert
  sand, tundra olive-brown. Borders wander and interlock, damp grass is greener than dry, and the
  colours move when the climate changes a biome. Rock, beaches and rivers are painted on top.
- **Snow that builds up and melts into the rivers** — snow falls where it is cold and piles up over the
  winter, at four heights in every cell, so that peaks stay white above green valleys. When it gets warmer
  (spring, or a warmer atmosphere) the snow line climbs, the meltwater soaks into the streams and travels
  down the river network, and rivers swell and spread over their banks until the flood has reached the sea,
  weeks later. Ice lasts all year only where summers are too cold to thaw it. The same snow lies at every
  speed of time, and it is saved with the world (`WorldSim --snow-check sums` and `speeds` check it).
  In the Weather view a nation's colour only just tints its land; the Political view shows it fully.
- **Living biome patches that change in real time** — a slow ecology layer tracks plant-available
  wetness, monthly rain, drought memory and greenness on every land cell. Rain events green the
  land quickly (lush patches spread), while places that go without effective rain accumulate
  drought and, after **10+ years**, dry out: warm dry regions turn toward **desert**, while cool
  mid-latitude belts degrade only to grassland/steppe/tundra instead of impossible high-latitude
  deserts. If rain returns they gradually green again. Biome state feeds back into cloud/rain
  physics (dry land evaporates clouds), gameplay, and the globe shader, which blends evolving
  green and sand patches with noise-broken organic edges in real time at every simulation speed
  (including Year/s) and through calendar jumps. The state persists in saves.
- **Real-time clock with local time of day** — the simulation clock starts at day 1, 15:48 UTC.
  Speed options are **1×** (one simulated second per real second), **8×**, **16×**, **Day/s** (one
  whole simulated day per real second) and **1 yr/s** (one simulated year — 365.2425 days — per
  real second, so the calendar, seasons, research, expansion, cities and wars race forward by a
  year every second), and three buttons jump the entire simulation forward instantly — **+1h**
  (one hour), **+1 mo** (one calendar month, 30.436875 days) and **+1 yr** (one calendar year,
  365.2425 days). The dock shows a live clock with seconds for the currently selected location
  (longitude-based local mean solar time), and the selected-region panel repeats it with a
  sun/moon indicator.
- **Moving day and night** — the subsolar longitude, terminator, sunlight, local solar elevation and
  diurnal heating are all derived from the same clock. As the planet turns into night at a
  location, it darkens, city lights appear, land cools, and its weather label switches to moon
  icons while clouds, rain and temperature adjust. At Day/s a complete day/night cycle sweeps
  past every second; above two days a second the days run together into steady daylight of the
  day's mean strength, while the axial tilt swings through the seasons at the speed chosen.
- **One clock for everything** — `SimClock.swift` holds the world's time, and the globe, the cities and
  the battles all read it. At any speed clouds, rain, waves, leaves, smoke, traffic, people, building
  work and crops move by exactly the time that has passed, and when the world is paused they stand
  still. Above 120× the city is shown like a long exposure: whoever walks becomes a blur and clouds
  streak along the wind, while a person who is followed stays in view. A battle is fought at the
  speed of the game up to 16×. `WorldSim --time-check` measures every speed against the time asked for.
- **Atmosphere editor** — CO₂, CH₄ and water vapour have log-scaled sliders. Nitrogen is solved as
  the balance to 100 %, with O₂ and Ar held at Earth-like levels. The panel shows the full
  composition bar, radiative forcing (W/m²), equilibrium temperature and pressure.
- **Fixed, random and named-seed worlds** — the home world is a fixed seeded planet. `Random Map`
  generates a new seamless spherical world (continents, fewer mountain belts/ridges, more
  mountain-fed rivers, deserts, forests, ice caps) in a few seconds on a background thread. You
  can also type any **seed name** and press `Generate`; the same name always produces the same
  world, and the name becomes the world's title.
- **Pinned places** — click anywhere on the globe, type a name in the **Pinned Places** list box
  under the World panel, and click `Pin` (or press Return). Add as many named places as you like;
  click a place in the list to swing the camera to it and select it, or use its × button to remove it.
- **Map resources — distributed from the world seed (38 deposit types)** — when a map is created,
  its **general-pool resources** are spread across the land deterministically from the same seed,
  with an **Earth-like mix** of types: metals (iron, copper, tin, gold, silver, platinum, aluminium,
  lead, nickel, zinc, cobalt, tungsten, titanium, chromium, manganese, rare earths), energy and
  fuels (coal, oil, natural gas, uranium, peat, oil shale, tar sands, thorium), industrial
  minerals (quarry stone, salt, sulfur, gems, limestone, gypsum, clay, phosphate, potash, marble,
  granite, slate, graphite) and timber (wood/forest). Iron ore, coal, building stone, wood and
  aluminium dominate, base metals are moderate, and gold, silver, platinum, gems, uranium and
  thorium are rare. They lie as on Earth, in a **few great provinces each** and not
  sprinkled evenly: copper, silver and sulfur along coastal mountain belts, tin, tungsten, lead and
  zinc in inland ranges, iron, platinum, chromium, manganese and gems in ancient shields, oil, gas
  and coal in the basins beside the ranges, bauxite in the wet tropics, potash, salt and gypsum in
  dry basins, while stone, limestone, clay and timber are common wherever their ground is. **Farmed crops and fibres
  (wheat, rice, cotton, wool, rubber, spices, silk, coffee, sugar) and fish are no longer in the
  general pool** — they are not seeded or placed as deposits; they are daily outputs of farming
  research and fishing activity (see below). The Resources list shows the count of each
  general-pool type on the world. You can still add your own deposits: select a resource, then
  click and hold on the globe to place it; the longer you hold, the higher the concentration and
  the larger and brighter the deposit icon becomes. Metals are drawn as polished metallic nuggets,
  oil as a glossy droplet, natural gas as a blue flame, uranium as glowing green crystals, gems as
  a faceted diamond, wood as a cluster of pine trees, minerals as coloured ore chunks, thorium and
  graphite as crystal clusters, crops and fibres as a leafy sprig and fish as a fish (the crop and
  fish icons remain in the atlas for the nation sheets). Deposits are rendered as camera-facing
  billboards anchored to their exact latitude and longitude, glow through clouds, and are stored
  per world seed.
- **Farms from farming research, and inexhaustible farming & fishing outputs** — every new
  Agriculture technology researched beyond the starting one develops a new **farming idea**. In
  the nation sheet's food section, **Build Farm** spends one idea and gold (`40 + 25 × farms
  already built`) to create a farm; each built farm raises food yield and city population capacity
  by **6 %**, so cities support and grow more people. Wheat, rice, cotton, wool, rubber, spices,
  silk, coffee and sugar are **farming outputs** produced fresh every day — never mined from
  deposits and never running out — and their output rises with Agriculture research count, era,
  farm technologies and farms built (and each output appears once the nation's era can use it).
  **Fish** is an **inexhaustible** resource caught by the nation's fishing activity (coastal and
  river fisheries), never depleting any deposit. All these outputs join the resource economy and
  sea/land trade like mined goods, but are not in the deposit pool.
- **Territory resources benefit their owner, and are traded when needed** — only deposits inside a
  nation's own borders are mined, and only the resources its era can use (iron waits for the Iron
  Age, coal for the High Medieval, oil and steel alloys for the Industrial Age, uranium for the
  Atomic Age; a nation never mines what its people cannot use). Every deposit registers a finite
  amount when placed — 8,000,000 units at 100 % concentration, scaled by the percentage (1 % =
  80,000 units) — and mining removes units from it until it is exhausted. Mining yield also scales
  with era, research and the people's hard-working nature. Each nation's people use what is mined
  up to their daily need for every usable resource; the resources actually used add a **GDP bonus**
  (up to +45 %) to every city the nation owns, which also raises its tax income. Any surplus is
  sold to trade partners at peace who are short of that resource (up to 85 % of the surplus and of
  the partner's deficit, split between partners by link strength), and shortages are bought from
  partners that have a surplus. Only the amount actually used or sold is taken out of a deposit.
  Clicking a nation (or its row in the Nations list) shows its **Resources & Mining** panel: how
  many deposits it works inside its borders, how much it mines, uses, exports and imports of every
  resource (with each resource's gold value), its resource GDP bonus, and in **Trade Partners** the
  exact resource flows to and from each partner, in units and gold per day. The selected nation row
  in the list also summarises what it mines, uses and trades.
- **Nations and civilisation (from 3000 BC)** — the **Nations** tab lists every nation and creates
  new ones with `Random Nation`: each comes with a generated name, colour, government and a rolled
  personality. A **Compare** button at the top of the Nations tab opens an all-nations comparison
  table. Choose one metric from the **Show metric** menu (population, growth, GDP, GDP per person,
  treasury, happiness, stability, food security and production, literacy, schools,
  colleges/universities, research RP/day, technologies, era, farming advances, military strength,
  territory, cities, trade links, farms, manufactured items/level/exports, resource GDP bonus,
  immigration, emigration, net migration, army troops and active wars): **only that metric column
  is displayed**, with no other metric columns or tab strip. Click any column title to sort —
  **NATION** sorts alphabetically, the metric title sorts by value, and clicking again reverses the
  direction; **#** restores best → worst by the selected metric. Clicking any nation row opens
  that nation's detail view (the comparison closes and the Nation Details sheet takes over). Select a nation, click the globe to pick its homeland, then adjust the **colour**
  (32-colour palette; colours already claimed by another nation are shown locked and disabled), **government** (Tribal Council,
  Chiefdom, Monarchy, Theocracy, Merchant Republic, Oligarchy, Feudal Realm, Bureaucracy, Republic,
  Technocracy — each with its own tax, military, research and happiness character) and eight
  **people & culture** attributes: **Hard-workingness, Intelligence, Strength (body size),
  Creativity, Discipline, Cooperation, Aggression and Fertility**. Founding places a capital city
  and a small homeland there, starts the nation in the Stone Age with its first ten technologies,
  and switches the globe to the Political layer.
- **Food from the land where people live** — every region feeds its people according to its
  **location, climate and altitude**. Coastal peoples **fish** (less where the sea freezes), and
  rivers give a little inland fishing too. **Farming** needs rain — or a river: a desert can only
  be farmed along a river, while frost lands can still grow hardy crops (rye, turnips, oats,
  potatoes). **Animal husbandry** is the mainstay of deserts and steppe, modest in forests and much
  limited by frost and high ground. High altitude thins out both crops and herds. Temperature and
  water pick the harvest (wet tropical lowlands: rice and bananas; temperate plains: wheat, barley
  and peas; river valleys in the desert: barley, wheat, dates and figs; cold uplands: rye, turnips
  and oats), and droughts, frost, storms and heat reduce yields. Nation and city sheets show the
  basket, the share of farming / herding / fishing and food security.
- **Sound** — cities and battles are heard in 3D from where you look, or through the ears of the person
  you follow: footsteps on the ground they walk on, tools in time with the work, animals, birds,
  rivers and the sea, weather, traffic, and every blow and shot of a battle, delayed by distance. People talk, hawk
  and teach in an invented language of their own city. Volume and mute are at the bottom right of the view
- **Construction** — new homes, temples, halls and towers go up over the months: pegs, trenches,
  walls behind scaffolding, rafters, roof and glazing, with a crew at work on each and the tools of the age
- **Population-bound expansion and Civ V-style city spawning** — nations push their borders
  outward as fast as their people can hold and settle the land: the frontier advances whenever a
  region (≈150 km across) has about 42 residents living nearby and only land with food potential
  is settled, with no slow multi-year waiting pace. **Territory grows around cities**: a cell can
  only be claimed within the population-based reach of one of the nation's cities (a small town
  ~1 cell, a large city ~2.5–3 cells, ≈150–450 km; the reach grows as the city's population
  grows), frontier cells are compact and bend toward unclaimed resource deposits nearby (richer,
  usable resources pull harder) rather than following coastlines or rivers as ribbons, and land
  beyond every city's reach is released back to the wild every 30 days. Terrain difficulty sets
  the settler cost, and the budget can bank up to 12 to afford pushes across desert, tundra or
  mountains. City capacity follows population (`2 + population/500 + government bonus`), and new
  cities spawn using Civ V-style rules with border-touching placement: a new city is founded on
  the nation's **border** (an unowned frontier cell touching territory it already holds, so the
  new city's border immediately touches the old one; never in the middle of nowhere), at least
  **2 grid cells** from existing own cities and **3 cells** from foreign cities. Cities spread
  around the whole border in a rounded bubble — compact/concave border sites and less crowded
  sectors are preferred, so the realm does not stretch out in a single line — and within that
  border the site is chosen by scoring workable-ring food and production, resources, fresh water,
  coast and hills. A new town claims its own cell, and the land around it fills in as its people
  grow. **Seafaring colonies:** a nation with any shipping level (River Barges and above) can
  also sail from its coastal cities or port to found a new **coastal** city up to its colony
  range away — 12° at River Barges, 24° at Maritime Trade, 48° at Compass Routing, 80° at Dry
  Docks, 115° at Sextants and 180° at Steam Engines. Such a colony can be on another continent,
  far from the nearest settlement and completely away from the nation's main borders (no
  border-touching requirement); it claims its coastal cell and grows its own territory bubble.
- **Trade before war, and war on the map** — nations at peace build **trade links** that enrich
  and comfort both peoples (higher GDP and happiness) and make war between them very unlikely;
  most border pairs never fight. Nations on the same landmass trade **overland even without a
  shared border** (people travel to trade); if water lies between them, trade only happens once
  they have **shipping** and the sea crossing is within their sea-route range. Wars still happen — on fresh borders before trade
  takes root, or between aggressive, confident rulers — and the front moves slowly: a city on the
  front must be besieged over several pressure steps before its garrison breaks (`UNDER SIEGE` on
  its sheet). Every war shows **crossed swords** on the globe at the front line; clicking them
  opens the war sheet: who is winning and by how much, how many people are still fighting on each
  side, each side's military technology (military advances, era and bonus), military strength and
  conquests. Each side's home terrain is its **capital city area's terrain** (forest, plains,
  desert, tundra, alpine): fighting on the same kind of ground as the battlefield gives that side a
  +22 % advantage, while fighting on other ground (e.g. a forest capital fighting on plains) gives
  none. Battle deaths are subtracted from the population of the realm that lost them.
- **Navy and Air Force** — a coastal nation founds a **Navy** once it knows *Maritime Trade*, and any
  nation founds an **Air Force** once it has both engines (*Automobiles*) and light strong metal
  (*Alloy Steels*). Both are built up ship by ship and aircraft by aircraft over years, move from war
  galleys to ships of the line, ironclads, battleships and a fusion fleet, and from biplanes to
  jets, drones and spaceplanes, strengthen the defence of cities, and win or lose command of the
  sea and sky in war.
- **Watch the battle in real time** — `Watch the battle` in the war sheet (or the binoculars beside a
  war) opens the front as a live battlefield in the manner of the classic real-time strategy games:
  hundreds of individually simulated soldiers, archers, riders, chariots, siege engines, cannon,
  tanks, ships and aircraft of both nations, each in the arms of its own era, fighting on the
  front's real land, under its real sun, season and weather.
  Captured cities keep their original population as a `founderShare` that slowly decays toward
  the conquerors through assimilation (*Aurelia 83 % / Original Lagash Dominion 17 %*), and can be
  retaken. Every nation tracks GDP, treasury, tax rate, happiness, stability, food security,
  military strength, territory, era, trade partners and active wars.
- **Shipping and sea routes** — a coastal nation that researches shipping technologies can trade
  across the sea with other coastal nations that have shipping, as far as the lower of their two
  **shipping levels** can reach. Six levels open in turn: **River Barges** (Bronze Age, coastal
  routes up to 24°), **Maritime Trade** (Classical Age, regional routes up to 48°), **Compass
  Routing** (High Medieval, open-sea routes up to 80°), **Dry Docks** (Renaissance, oceanic routes
  up to 115°), **Sextants** (Age of Sail, long ocean routes up to 150°) and **Steam Engines**
  (Enlightenment, global routes up to 180°). A sea route is a trade link just like a land-border
  link — it grows with cooperation, lifts GDP and happiness, and carries resource trade both ways
  — and is marked `SEA ROUTE` in the nation sheet. It breaks at war and reforms in peace, and ends
  if either nation loses its port or the route is no longer within range. Each nation's port is the
  coastal cell it owns nearest its capital; a landlocked nation has no shipping trade. The nation
  sheet's **Trade & Shipping** section shows the shipping level, sea-route kind and range, port
  position and number of sea routes.
- **AI nations (Ollama) with a model per nation** — when AI is on, each nation is led by its
  Ollama model as a ruler that decides **everything**: which technology to research, whether to
  declare war on a neighbour or make peace, whether to found towns, whether to build a farm, and
  what tax rate to charge, and which other nation to open trade talks with. Automatic background
  wars and automatic farm building are suppressed for AI-led nations so the model alone makes those
  choices. Because nations sharing a model are batched, every nation in a batch records the shared
  request and raw reply in the **Requests & Replies** log, together with its own resulting actions
  and the ruler's stated reason. The lower-left panel is now
  tabbed: **Pinned Places**, **Dialogs**, **Wars** and **War Like**. **Wars** lists every
  ongoing war and the history of all finished wars — who fought, who won (or stalemate), the
  cause, dates and duration, and what each party gained or lost (regions and cities taken/lost,
  battle deaths, collapse and the peace or collapse reason). Its checkbox **Pause the game when a war
  starts** stops the clock whenever any war breaks out, and is remembered between launches. **War Like** lists near-war crises:
  an aggressive ruler threatens a land neighbour with war, and the target nation's ruler
  answers with an **argument**, a **deal** (a trade agreement or tribute gold) or **defiance**
  (resolved by deterministic local rules — no extra AI call, shown as model `Automatic`).
  Each card shows aggressor and target, year, the cause, the aggressor's threat, the target
  ruler's reply and model, and the outcome — **DEFUSED** (argument accepted, deal struck, or
  aggressor backed down) or **WAR** (defiance or a rejected argument led to war). **Dialogs** shows the nations' internal AI decisions
  (what they chose and why) and the short AI-to-AI conversations: when an AI ruler names another
  nation in `trade`, a two-line talk is recorded and resolved locally (AGREE or DECLINE by local
  rules, shown as model `Automatic` — no extra AI call); an agreement creates or strengthens a
  trade link (overland on the same landmass, or a sea route when both have shipping range).
  A conversation never exceeds four lines. Selecting a
  nation filters Dialogs to that nation's conversations and decisions. Clicking any conversation
  opens it in a large popup box with a larger, easy-to-read font, showing both rulers, their models,
  every line and the outcome. Clicking an internal-decision card likewise opens a large popup with
  what the AI decided, its reason, the full request sent and the raw AI reply. In **Wars**, clicking
  any ongoing or finished war card opens a large **WAR REPORT** dialog (combatants, cause, winner
  or stalemate, dates and duration, gains/losses and deaths for each side, collapse and end
  reason). In **War Like**, clicking any crisis card opens a large **NEAR-WAR CRISIS** dialog with
  the cause, the aggressor's threat, the target ruler's reply and model, and the outcome. The **AI** tab in the lower-right panel
  integrates an AI engine via Ollama. A model picker at the top lists the chat-capable models
  available on the Ollama server (Ollama Cloud at `https://ollama.com` with your own API key — stored only in the macOS Keychain or supplied via `WORLDSIM_OLLAMA_API_KEY`, never in the repository —
  or a local `http://localhost:11434`), with a refresh button, an **Off / AI · Ollama** selector,
  the server and key fields and the decision cadence. Each living nation can be given **its own
  model** (a picker per nation in the **Nation models** list, in the nation sheet, or **Spread
  models** to give every nation a different one). Every nation's ruler receives the rules of the
  world and its objectives, then decides which technology to research next (from the available
  list), whether to declare war on a land neighbour or end its wars in a white peace, and whether
  to found new towns or hold off. Automatic border war rolls are suspended for AI-controlled
  nations — their wars come only from AI decisions. Every decision is applied to the simulation
  and listed in the panel's **Recent decisions** log with the model that made it and its reason.
- **Cloud/rain climate before land, then rivers** — every generated world runs a multi-week
  climate/cloud simulation **before** biomes, terrain colours or rivers are produced, on the same
  256 × 128 grid as the live weather model. On the height field it computes the planetary wind
  bands and meridional cells plus the onshore land–sea/monsoon circulation (which carries ocean
  cloud up eastern continental margins), lets mountains turn the wind along their slopes,
  evaporates sea water into cloud, advects vapour and the finite cloud-water budget with that
  wind, makes rain proportional to the cloud amount and lifting (with rain depleting the cloud
  water downwind), and dries leeward interiors/rain shadows while keeping mid-latitude land wet. Long-term rain amount then drives
  biome placement: **deserts** are warm dry regions where little cloud rain arrives, **forests and
  rainforests** the wet, high-rain regions, with savanna/grassland transitions between them. The
  same rainfall map feeds the live weather model's initial ecology and the river network: A priority-flood depression fill gives every land cell a
  descending path to the ocean, steepest-descent D8 routing picks the receiving cell, and flow
  accumulation sums the upstream rainfall plus highland runoff (mountain slopes contribute extra
  rain/snowmelt, so more rivers begin in the mountains and flow down to the lowlands and sea). The
  river threshold is lower (strongest ~7 % of drainage cells plus a small minimum catchment),
  giving more waterways; they are painted as anti-aliased channels that start as thin creeks,
  merge into wider, lighter trunk rivers and reach the coast; polar ice sheets carry none. Rivers
  also feed the civilisation layer: river valleys count as fertile land even in deserts and
  mountains, add farm yield, cost less settler effort, and are preferred sites for cities.
- **Markdown save files** — `Save` in the World panel writes the entire game to a single `.md`
  file: a readable record of the world, atmosphere, clocks, weather, camera, pinned places,
  resources, every nation, city, war and known technology, followed by a compressed
  `worldsim-state` block. `Load` reads that file back and restores every detail exactly, even if
  the world, time or nation being played is different.
- **Migration (immigration / emigration)** — when neighbouring land-border nations have
  different food conditions (`foodProduction / need`, need = population × 0.022), people move from
  the worse-fed nation to the better-fed one. Each pair's flow is up to
  `min(5 %, 3 % × food-condition difference)` of the source population per year (skipped while
  the two are at war), split across the source's cities (never below 25 per city) and added to the
  destination's cities by population share. A migration step never moves in or out more than
  **30 % of a nation's original (pre-migration) population**. Each nation records its current
  immigration / emigration rate in people per day and cumulative totals, shown in the nation sheet's
  **MIGRATION** block as Immigration (+/day, total moved in) and/or Emigration (−/day, total moved out).

  **City taxes and city-to-city migration.** Each city has its own tax rate (`city.taxRate`; if unset
  the national rate applies), and AI rulers set a balancing rate for every city from a city's
  crowding (`population / capacity`) and happiness — higher taxes in crowded/content cities, lower
  taxes in roomy/discontent ones — or use explicit rates from the model's `city_taxes` reply.
  City tax has a strong effect on population:
  - births are multiplied by `clamp(1 − 1.4 × (cityTax − 0.12), 0.45, 1.25)` — low-tax cities have
    more births, high-tax cities fewer;
  - city happiness target falls by `(cityTax − 0.12) × 55` — high taxes make people unhappy;
  - people migrate between cities of the same nation: attractiveness =
    `0.85 × (happiness − 55) − 240 × (tax − 0.12) + 34 × (0.85 − crowding) + 9 × (GDP/person/day − 1.5) − 80 × crime`.
    Cities above the population-weighted national average attract people at up to
    `min(0.4 %, diff × 0.004 %)` of their population per day; cities below it lose people at the
    same rate (never below 25 residents), scaled so total population is conserved. A 30 % tax
    difference is worth about 53 points — larger than the happiness and housing terms combined — so
    taxation strongly balances population between cities:
    **people emigrate out of high-tax cities and immigrate into low-tax cities** until crowding,
    happiness and population settle. City sheets and the City Map window show the city's tax rate
    and its net migration per day.
- **Population, births and deaths** — people are born and people die. Each city's births and
  deaths are modelled as separate crude annual rates, run **5× slower** for balance (a 0.20 pace
  factor):
  `birth = 0.0112 × fertility × food × happiness × crowding × max(0.35, 1 − 0.65 × literacy)` and
  `death = 0.0056 × medicalF × famine × crowding × war`, where
  `medicalF = max(0.12, 1 / (1 + 0.12 × health research bonus))`. **Literacy determines the birth
  rate**: rising literacy brings a demographic transition and births fall by up to **65 %** at full
  literacy (floor 35 %). **Medical research lowers the death rate strongly**: each point of health
  knowledge reduces mortality, down to a 12 % floor. Under ordinary conditions a people now grows
  by about **0.2–0.6 % a year** (5× slower than before), slowing further as cities approach
  capacity or famine sets in; better food, medical research and farms widen the surplus. A new city
  is founded by settlers who **move out of a mother city**, never created out of nothing.
- **561-technology research tree** — 14 eras (Stone Age to Orbital Age) × 10 categories × 4 tiers,
  and Taxation at the head of Trade & Economy.
  Research is done by people: output is based on **population size and growth** (with diminishing
  returns), scaled by talent, government and Research technologies, and gated by **communication** —
  writing, trade, roads, libraries, printing, schools, electronic media and the internet each
  multiply how far knowledge travels. Science therefore creeps in the Stone Age and only picks up
  once communication improves. The player can direct scholars to any available technology; finished
  projects unlock the next tier or the next era and auto-pick the next available project. The
  Research Tree dialog lists every technology by era, with search, era filters, prerequisites,
  costs, progress, the current RP/day output and effect tooltips, and explains what is locked.
- **Cities you can open from the map** — city markers (capital, city, town) are tinted in their
  owner's colour, drawn as billboards that glow through clouds, and can be clicked on the globe (or
  in a nation's city list) to open a **movable 3D city window**: a live, rendered city with its
  population, level, GDP, wealth, happiness, crime rate, food supply, defence, origin shares,
  crop basket, buildings and conquest history beside it. Clicking a city also moves the selection
  pin and the **Selected Region** selector to that city, so its weather condition, biome,
  temperature, wind, humidity, precipitation and **altitude** are shown there.
- **Every city has a leader** (`CityLeader.swift`) — a man or woman with a name, an age, a portrait and
  eight traits (hard-working, intelligence, discipline, creativity, strength, cooperation, courage,
  honesty) scored 0–100. The best of the city's candidates leads for life; on their death the best
  candidate of that day takes over. **Choose another leader** in the city window lists ten
  candidates with portraits and traits; whoever is chosen leads until they die, and the former
  leader joins the list. Women are put forward as rarely as history had them lead: fewer than one candidate in a hundred
  up to the Industrial Age, 2% in the Electric, 6% in the Atomic, 25% in the Information and 40% in the Orbital Age
  (`CityLeadership.womenShare`). Portraits also show in the nation sheet's city list. The 1,960 portraits
  in `Resources/Portraits` (14 ages × 5 regions × 14 women and 14 men) are rendered from the same scans as
  the citizens by `PortraitStudio.swift` (`WorldSim --portraits people=<folder> out=<folder>`);
  `full=1` renders the same people from head to foot for `Resources/Portraits/Full`.
  `Resources/Portraits/Photos` holds photographic pictures of the same people, in the surroundings of their age, generated
  with Z-Image Turbo; where there is one it is shown instead. The set is still being completed.
  Leaders are saved with the world; the traits do not affect how a city performs.
- **Every nation has a leader** (`NationLeader.swift`) — a person of their own beside the city leaders, with a title that
  fits the government and the age (Elder, Chief, King or Queen, High Priest, Doge, Consul, President, …), shown at the top of
  the nation window with portrait and traits. They are found as city leaders are: the best of those put forward leads for
  life, and **Choose another leader** lists ten candidates. In war the leader's intelligence decides how the army is drawn up on
  the battlefield; it does not change the strength with which the war itself is reckoned.
- **Speak to a nation's leader, as God** (`NationTalk.swift`, `NationOrders.swift`) — click a nation's land on the globe and its leader
  appears beside it: portrait, title, age, husband or wife, children, God's standing orders and a conversation. Say anything; the
  leader answers through the nation's AI model and always obeys, and what was done stands under the answer. Orders that change the world:
  leave a nation alone, attack, make peace, make friends, trade (also named goods) or stop trading, give gold, marry someone by name
  (another ruler, someone of the cities, or a grown-up who is then found), have more children, name the next child, taxes, spending, research towards a goal, farms,
  new towns, new land, bigger or smaller families, form of government, character, religion, names of nation and cities, and stepping down. Anything
  else is remembered as a deed and shapes later talks, but changes nothing in the simulation. What cannot be done (gold without a treasury, an unknown nation) is said plainly.
  Standing orders bind the nation under every later leader, and the AI rulers and automatic wars as well, until the × beside them or a newer word lifts
  them. Friendship binds both nations. A war that God ordered goes on until God ends it or one side falls; between nations without a common border
  it may wind down after a year. Time stands still while you type and until the answer has come. Each message is one AI request; AI must be switched on
  in the AI tab. `WorldSim --king-check copy.plist [pictures]` tests it without a model.
- **Clothes people own** (`CityCloset.swift`) — everyone has a wardrobe, listed on their card: what they have on and what
  else they own. Outfits come apart into pieces (something on the body, a coat or waistcoat, a cloak or shawl, an apron,
  something on the head) that go together in any mix. Tell people to change, to put on or to take off a piece, and they do it before
  your eyes, if they own it; what they do not own they cannot wear. Nobody undresses further than a shirt, a shift
  or hide wraps. People own little in the Stone Age and more later, by their means; some have a best
  outfit. What they wear is saved with the world. `--city-shot soul=dress do="something else/off hat"` shows it.
- **Talk to anyone, as God** (`CitySoul.swift`) — click a person in the 3D city and write to them on their card. They
  stop, look up and answer out of their own life, age, family, work and religion, through the model of the AI tab.
  What you ask of them happens: they run away or leave for another people (on the road for as long as the distance
  takes, then found in the new city), spread a known or a new religion and preach in the square every day, tell a
  secret, give the next child the name you chose, marry, kneel, dance. People who have talked with you are saved with
  the world. Time keeps to its natural pace while you talk. `WorldSim --soul-check copy.plist` tests it without a model.
- **Everyone in the city** (`CityResidents.swift`, `CityFaces.swift`) — the column beside the 3D city has two sides: the place
  itself, and **People**, a list of everyone who lives in its streets with a small picture, name and age, work, husband or wife,
  parents and children. Names, work and family can be searched. Click someone and the camera goes to them and the conversation opens;
  whoever is at home or at work indoors comes out. The pictures show their own face, hair, beard and the clothes they have on.
  A large city shows fewer people than it counts; the list says how many. A child and the parent it is out with tell of the same family.
- **Arrow keys** move the camera in the 3D city: round the person you follow (left and right round them, up and down higher and
  lower) without letting go of them, and over the city when nobody is followed. While you are typing they belong to the text.
  `--city-shot soul=list` tests the list, the way to a conversation and the keys.
- **Others take part** (`CityCalls.swift`, "Called together" in `CityCrowd.swift`) — what you tell one person to do draws in
  the rest of the town. "Go to the city center, invite people and talk to them about God": the person goes at once, calls
  to everyone on the way and speaks in the square; word goes round, some fall in behind, others come from their work or
  their homes. Each person has an **intelligence** and an **ego** (on the card under *Mind*) which decide whether they
  come: the proud do not let themselves be called, the clever come to a good speaker, the simple go where the others
  go. Those who listened may be won over and then count as followers. Whoever dances, prays or preaches in the street
  draws onlookers in the same way. **Marriage**: "Marry Nesa" (a name, a trade, or nobody in particular) is obeyed without a
  question by both, even by those who are married already; only grown-ups can be married. The one goes to the other, they
  walk to the place of worship or the square, inviting people, and are married before their guests with music and dancing. A panel in
  the city view tells who was asked and what they said; **Watch the wedding** / **Go to the gathering** takes the camera
  there, and every name can be followed. Time goes at its natural pace while you follow one of them.
- **Talk to a leader** (`LeaderTalk.swift`) — click a leader's portrait to see them from head to foot, in the
  clothes of their age and with what they carry (a feathered staff, a clay tablet, a charter, a cane, a
  briefcase…), and to talk with them. The nation's AI model speaks for them. It is told what people of that
  age know, believe and get wrong, which arts the nation has and has not discovered, the leader's
  traits and age, and the state of the city: weather, food, crops, taxes, wars and neighbours. A leader does not
  recognise anything later than their own time. To a leader the player is the king who controls everything: they gladly
  do whatever they are told, in matters of the city and of their own life (marry, have more children), and remember it in
  later talks. Orders live in the conversation; they do not change the simulation. AI must be switched on in the AI tab; each message is one request.
  Time stands still during the visit, and the last 120 lines are saved with the world.
- **Religion** (`CityFaith.swift`, `CityFaithUI.swift`) — every people believes something, in one of four forms: pagan without
  idols (spirits of nature), pagan with idols, many gods, or one God. Religions have invented names and teachings, are
  carried along to new cities, spread to neighbours, fade, and give rise to new ones; older forms suit early ages, later ones
  the rest. **Introduce a new religion** in the city window founds one: choose the form, for one God the kind of house (church,
  mosque or temple), a name, any of 14 teachings, and ideas in your own words. Then choose its saint. The
  pencil beside a religion changes what its followers everywhere are taught. Some teachings show in the streets: a day of
  rest, daily prayer, dancing as worship, more feast days, big weddings. Leaders know the religions of their city when you
  talk to them. Religions are saved with the world; they do not affect how a city performs.
- **Saints and followers** (`CitySaint.swift`, `CityFaithRecord.swift`) — a new religion is carried by one person, chosen from eight
  people of the city; honesty, cooperation, courage, intelligence and creativity decide how well people listen. It starts with a
  handful of followers. The saint preaches in the square twice a day, goes on to other cities after some years (farther in later
  ages), grows old and dies; believers then carry the faith to neighbouring cities. Between 40% and 88% of a city could ever be won,
  so some always refuse. Every city keeps a yearly count of its people and the share of each religion from its founding on
  (worlds saved before this start counting when loaded); **Followers since …** shows it as charts and as a table.
- **Idols** (`CityClay.swift`, `CityIdols.swift`) — where people follow idols or many gods, figures in the manner of Hindu gods stand in
  temples, at wayside shrines, under trees, by doors and as great statues: painted, stone or bronze by age, with people praying at
  them. Eight sculptures are baked into `Resources/City/idols.bin` by `WorldSim --idols`.
- **On the ground** (`CityFloat.swift`) — huts, woodpiles, baskets and other things outside follow the slope they stand on;
  `--city-shot … float=N` lists pieces with nothing under them.
- **Places of worship** (`CityTemples.swift`) — every religion with at least a twentieth of a city builds a house for it, with a building
  site and crew first. Each form is built as its age would: stone circles and groves, totem rings and idol shrines, step
  pyramids, columned temples and pagodas, basilicas, Gothic and modern churches, mud-brick, domed and contemporary mosques.
- **Worship, weddings, feasts and play** (`CityFeasts.swift`, `CityRites.swift`, `CityPlay.swift`) — a calendar drawn from the city's
  religions, size and season fills the days, and the city window lists what is on today. People walk from home to the
  service, pray, kneel, bow or raise their hands, and walk back. Weddings have a priest, bride, groom, guests and a ring dance; feasts
  have a bonfire, a maypole or a concert stage, by age. Children play on swings and with balls in playgrounds and on greens.
  Bells, calls to prayer, chants, hymns and dance tunes are composed on the spot for each feast, in the instruments of the age (`CityMusic.swift`).
- **Real cities, not grids or circles** — each city's street web is generated from its own seed,
  founding size and founding era and saved with the city. Its footprint is an organic, lopsided,
  elongated or lobed outline (random low-frequency harmonics with odd terms, no mirror symmetry),
  never a fixed circle or the same shape twice; winding radial lanes, crooked ring roads, side
  alleys and a waterfront road (on rivers/coasts) fill that footprint. In old ages most roads are
  uneven packed-mud tracks with wobbling edges and ruts; each lane is cobbled later and paved with
  asphalt (and lane markings) in the industrial age, one at a time. Parcels sit at free angles and
  irregular asymmetric lots along the lanes: round wattle-and-daub huts with stone plinths and
  thick thatch, hide tents, parapeted adobe houses with protruding roof beams in the Stone/Bronze/
  Iron/Classical ages; thatched cottages with timber framing and jettied townhouses in the medieval
  ages; taller masonry townhouses with cornices, framed windows, doors, dormers and mixed roofs in
  the Renaissance/enlightenment; staggered rows of individual brick terrace houses with varied
  heights, doors, windows and chimneys in the industrial age; detached suburban houses with
  garages, porches and chimneys or staggered apartment blocks with balconies in the electric /
  atomic age; and flat-roofed modern villas with terraces/pools or asymmetrically placed glass
  towers with setbacks and crowns in the information / orbital ages. The **number of houses grows
  with the city's population** (capped by the street network's room): a village under 500 people
  has only **very few small houses** (about 2–4 house parcels holding a handful of cottages),
  towns have progressively more, and cities many more. The street layout and footprint stay
  seeded while house parcels are appended or trimmed deterministically as people arrive or
  leave. **Realism:** the building palette is muted and weathered (earth, clay, timber, stone,
  aged plaster) rather than saturated; every house sits on a stone plinth with a damp base band,
  overhanging eaves and fascia with ridge-cap tiles, and framed doors and windows (lintels,
  sills, jambs, timber mullions, stone thresholds, shutters) instead of flat boxes. The city
  shader adds world-space surface grain/mottling, ground grime on vertical walls, filmic tone
  response with mild desaturation, and the city view uses 4× MSAA for smooth edges.
- **Living streets — scanned people in the dress of their age.** People are photographed, rigged
  human scans (Microsoft Rocketbox, MIT) with motion-captured walking, talking, sitting, running and
  cheering. Skin and hair follow latitude. `CityClothes.swift` measures each scan's body and cuts
  period clothes to it — tunics, gowns, coats, cloaks, aprons, hoods and fifteen kinds of headwear —
  on the same skeleton, so they move with the wearer. Under the clothes is a real human body:
  the CC0 MakeHuman figure, fitted to the scans' two skeletons by `scripts/assets/build_bodies.py`, in four
  levels of detail (75,000 triangles close by), with its own skin map, hands and bare feet. Its neck is joined
  to each scan where that scan's neck is thinnest. `scripts/assets/clear_hands.py`, run after
  `build_workers.py`, keeps hands and elbows out of the body in the working motions.
  `CityFashion.swift` decides who wears what:
  - **Stone** fur and hide · **Bronze** short wool tunics, tiered dresses · **Iron** checked wool and
    cloaks · **Classical** white tunics, togas and pallas · **Early Medieval** long tunics, veils,
    hoods · **High Medieval** kirtles, wimples, hose, straw hats · **Renaissance** doublets, berets,
    full gowns · **Age of Sail / Enlightenment** open coats, waistcoats, breeches and stockings,
    tricornes, petticoats, bonnets · **Industrial** frock coats, top hats, flat caps, dark full
    dresses · **Electric** suits with bowlers and fedoras, calf-length dresses, cloches · **Atomic**
    suits, swing dresses, headscarves · **Information** today's clothes · **Orbital** technical
    fabric with lit seams. Every age has clothes of its own in every region; only the Information age
    wears the clothes the people were scanned in.
  - Climate changes it: cold adds cloaks and coats, heat removes them; in the **Stone Age both men
    and women in warm/tropical lands go topless** in a short hide/plant wrap around the hips and
    upper thighs, with a sculpted bare torso (clearly defined breasts and areolae/nipples on women,
    bare chest on men); deserts wear long loose robes, turbans and veils, and East Asia
    wide-sleeved belted robes and conical hats.
- **Stone Age homes follow the land.** `CityHuts.swift` builds round and long houses of woven saplings,
  mud and shaggy thatch, grass beehives, hide tents on poles, bone-and-skin houses in the cold, and
  mud domes on field stones in the desert, with hearths, drying hides, baskets, firewood and
  grinding stones outside. No windows, planks or barrels before the Bronze Age.
- **Rain clears the streets.** About 60 % of people stay out in light rain, a third in rain and a
  sixth in a downpour; benches and children's games empty first, and people come and go gradually.
  `CityUmbrella.swift` gives umbrellas to those who can afford one: cloth on steel ribs from the
  Enlightenment, oiled paper on bamboo from the Classical age in East Asia. Ownership grows with the
  era and the city's wealth per person; earlier peoples and the poor go without.
- **Children.** Boys and girls, dressed for the same age as the adults, walk beside a parent (and
  take after them), stand by grown-ups who are talking, or chase each other along the street. They
  are about a quarter of the people outdoors in early ages and about a sixth in modern ones.
- **Homes for everyone.** `CityWorld.housing()` estimates how many people live in each building (ten to a hut;
  by floor area and storeys for houses, flats and towers) and builds from the centre outwards until there is a
  bed for each inhabitant: 350 people get 35 huts. Towns add suburbs as they grow, and when the land runs out
  the buildings gain storeys. The window shows the count; the largest modern cities cannot fit everyone in
  the area drawn, and it then says how many have room.
- **Everyone has a profession.** `CityJobs.swift` divides the working people of a settlement between
  about forty trades by age, land, water, fields, markets and size, and the city window lists them with
  their numbers. Zoom in on a person and a label names their trade and what they are doing.
- **Following a person** — click anyone in the city (a drag still pans) and the camera goes to them and stays with them,
  at work, on the way home and through the rebuilding of the city. A card shows what they are doing now and where, their
  name, sex, age, trade, working hours, walk to work, earnings, schooling, home, height, health, character, pastimes and
  belongings, their family, and their life so far year by year: birth, lessons or apprenticeship, marriage, children,
  losses, and the wars, conquests and leaders of the city itself. The life is worked out from the person's own seed
  (`CityLife.swift`), so the same person has the same life as long as the app is open; a child out with a parent belongs to that
  parent's family. As the years pass people age (`CityAges.swift`): children grow up and take up work, hair turns grey and
  faces line, and everyone dies in the end at an age usual for their era, with someone new in their place; then the
  camera lets go and the card stays. Close the card, click elsewhere or drag the city to stop following.
  Click the **leader’s name** in the side panel to follow them on their rounds. Click their portrait to talk to them.
- **People from close by** — the fourteen people nearest the camera, and whoever is followed, are drawn with sixteen times the
  triangles: 73,000 to 144,000 for body and head, curved between the points of the scan (PN triangles), and period clothes cut anew
  at centimetre detail, with gathers, creases, turned hems and each layer lying clear of the one
  beneath (`CityCloseUp.swift`, `CityClothes.swift`). They are made in the background the first time they are needed.
- **One body under the clothes** — the scans were taken in shirts and trousers, so `CityFlesh.swift` makes the body itself: trunk,
  limbs, muscles, collarbones, shoulder blades and knees are formed round the scan's own joints, melted into each other and covered
  with one unbroken skin from the neck to the wrists and the ankles, in pieces of 7.5 mm close by. Bare arms and legs of every age are
  this body, and clothes are cut to it, so that sleeve and trunk meet on the same shoulder. In warm Stone Age lands men wear a hide
  round the hips, and women one round the hips and one wound round the chest.
  - **Fields** (`CityFieldCrew`) follow the crop calendar: ploughing with an ox, sowing by hand,
    transplanting rice, hoeing and weeding, reaping with flint or metal sickles, mowing with scythes
    from the High Medieval age, carrying sheaves, raking and gleaning, picking and pruning orchards and
    vines, and tractors from the Electric Age. In winter most field hands fetch wood instead.
  - **Animals**: sheep, goats, cattle, pigs, hens, camels and reindeer by biome, in pens and on pastures
    with a herder and a dog; deer until the High Medieval age. Hunters watch
    a deer from the grass, creep up on it, freeze when it lifts its head, and throw a spear or loose an arrow; a
    deer that is hit bolts, circles and falls, and is carried back on the shoulder, and one that is missed gets
    away (`CityHunt.swift`).
  - **Workshops** along the streets suit the age: hide yards with frames, scraping beams and tan pits,
    flint knappers, basket makers, potters with wheel and kiln, looms and dye vats, bakeries, smithies,
    carpenters, masons, cobblers, printers; later building sites, garages, kiosks and server yards.
  - **Water**: anglers, net haulers, washers and water carriers work along the natural shore.
  - **On foot**, people walk rounds of the street network (`CityRounds.swift`): from their own door to
    work, market or customer and home again, carrying what their trade needs.
  - **Each trade keeps its own hours** (`CityHours.swift`, sources in its header), reckoned from the sunrise and
    sunset of that latitude and date. Farmers go out at sunrise, come home at midday and stop by 18:00; potters
    start at sunrise; smiths forge from mid-morning to 14:00, sleep, and work again 16:00–18:00; school runs
    9:00–14:00; bakers and fishers start before dawn; hunters and gatherers are back by early afternoon;
    watchmen take the night; modern shifts follow the US time-use survey. People leave their own door,
    walk to work, walk home when the work is done, and stay indoors until the next day.
  - How people move at work comes from recordings in the CMU Graphics Lab Motion Capture Database: splitting
    wood, felling, hoeing, raking, digging, sweeping, mowing, gathering, hauling, sewing and casting a rod.
    `scripts/assets/mocap.py` reads them; `build_workers.py` puts them on each person's own proportions and
    solves the hands on to the tool, so the axe lands on the block and the hoe in the soil. Strokes differ
    within a round, blows gather speed and rebound, and changing from one movement to another is eased.
    The party dance (`dance.bin`, `build_dance.py`) is a recording too, for adults and children alike. In
    battle a stroke starts in the hips, and the fallen sink to their knees or are thrown on their backs.
  - Working motions are in `Resources/City/People/*.wsw`, built by `scripts/assets/build_workers.py`; tools,
    loads and animals are modelled in `CityTools.swift`. The day's plan follows from the date and identity,
    so the same person stays the same and people are persistent across
  frames and city visits. **Per-person data is stored on disk** as one JSON record per resident
  in `~/Library/Application Support/WorldSim/Characters/<seed>.people.jsonl` with free parameters:
  heightScale, buildScale, female/male override, skinTint/hairTint/clothesTint, clothingPreference
  (`bare`, `light`, `cloak`, `full`), speed, phase, sway and purpose. The runtime keeps only a
  compact byte-offset index plus a small LRU cache; off-screen residents are culled before their
  records are decoded, so only the visible people on the streets are loaded in memory to display
  (most data stays on disk). **Cars are 3D meshes too:** `car_sedan`, `car_van`, `car_bus` are
  Blender-exported GLB/FBX 3D vehicle models (rounded bodies, glass, wheels, trim, lights) loaded
  through the same textured instanced pass. In the modern city each car has a persistent identity
  and disk record (`<seed>.cars.jsonl`: body type, paint colour, scale, speed multiplier); cars
  drive on paved roads in lanes, are tracked along their street route, cast shadows, and only
  visible cars are loaded/decoded for display. Clicking any city opens its window and the
  simulation keeps running; the window can be dragged anywhere by its header, resized, orbited
  (drag), zoomed (scroll or pinch), and the view resets with a double-click.
- **Slow, staggered era changes** — every parcel and every street has its own `variant` threshold
  around the era boundaries, so a new era never swaps the whole city at once: early adopters
  restyle in the last quarter of the previous era, the rest follow over the first three quarters of
  the new one, and each restyled building rises over a few seconds. The live counts of older /
  current / already-restyled parcels are shown in the window.
- **Natural shores and harbours** — no city stands on a straight shoreline. `CityShore.swift` reads the
  coast or river around the city's cell off the world's own 4096 × 2048 terrain map, so the bays,
  headlands and river bends beside the town are those of that place; coves, points and narrows too
  small for the map are added on top. A river's course is turned so that it passes the side of the
  town it lies on, and where the map shows no clear channel near the city its bends come from the
  city's seed. Ground, water, streets, houses, boats and coastal battlefields all use this one line.
  Banks slope down through grass, mud, shingle or sand to a bed that shows through the shallows,
  with boulders, driftwood and reeds along them; in ice-cap country the water is frozen and has no boats.
  The harbour (`CityHarbour.swift`, vessels in `CityShips.swift`) is built into that shore, takes the
  sheltered coves first, and depends on the age and on whether the place is a village, town or city:
  - **Stone Age:** a very small landing: boats drawn up on the bare shore, a few poles and planks.
  - **Bronze and Iron Age:** one to three short plank jetties on piles, small boats, nets and fish racks.
  - **Classical Age:** towns and cities build a stone mole with merchantmen; cities add a treadwheel
    crane and a lighthouse. Villages keep a plank jetty.
  - **Early Medieval:** narrow jetties on piles from a natural bank, longships, boat sheds, drying racks.
  - **High Medieval:** timber platforms at several heights joined by stairs, jib cranes, barrels and cogs.
  - **Renaissance to Enlightenment:** short stone quays between natural banks, with warehouses and
    carracks, later barques, and on the sea a stone lighthouse. Villages keep a timber wharf.
  - **Industrial and Electric Age:** quays with brick sheds, steam cranes and iron lamps; cities add
    finger piers and steamers, and river ports work barges.
  - **Atomic Age onwards:** only now does a **city** get a flat concrete terminal, with ship-to-shore
    gantry cranes, container stacks and container ships, a cruise pier and marinas. Towns and
    villages keep a small modern harbour between natural banks.
- **Markets, railway and airport**
  - **Markets** open only once the nation knows **Market Squares** (Bronze Age, Trade & Economy). Until
    then the site is open grass, nobody walks there to trade and the city lists no Market.
    After that they are determined by trade level and era: a poor ancient/medieval town gets
    only a handful of open jittered stalls (woven cloth awnings, trestle tables, striped valances)
    around a well; busier towns add a permanent hall — a colonnaded classical stone market, a
    timber-framed medieval hall with bell turret, a stone/brick arcade with columns and cupola,
    an industrial brick covered market with iron-and-glass ridge roof and clock tower, a modern
    concrete/glass hall with cantilevered canopy and illuminated sign, or a glass-and-steel arcade
    with luminous roof edge and solar strips. Stall count, hall scale and details grow with trade
    activity (activity above ~0.27 builds a hall; above ~0.62 adds high-trade features). A reserved edge
  parcel becomes a railway station with platform, canopy, clock tower, rails and sleepers (with a
  steam or electric train running through) in the industrial age, and a larger town reserves an
  outlying airfield that opens in the electric age, true to size: a runway of over half a
  kilometre with taxiway, five stands with jet bridges, a glass terminal (a cream hall of the
  1930s in the first years), control tower, hangars, tanks, lights and a full car park. It lies on
  dry land on the town's side of the water and clear of the railway. Aircraft keep a timetable:
  push back, taxi, take off, climb away, approach, land, and taxi in to the gate.
- **Cars and aircraft** (`CityFleet.swift`, `CityFlights.swift`, `Resources/City/vehicles.bin`) — 49 road vehicles
  and 23 aircraft, modelled in metres with cut-in windows, lamps, shut lines, turning wheels,
  propellers and landing gear, each in three grades of detail. Streets show the cars of their
  time, from the first motor cars by way of fins and microcars to today's hatchbacks, SUVs and
  supercars and driverless pods, with vans, taxis, police, ambulances, fire engines, buses,
  coaches and lorries among them. Airports go from biplanes and trimotors by way of propliners
  and the first jets to wide-bodies, double-deckers, supersonics and blended wings, in the
  colours of a dozen airlines. Rebuild the models with
  `python scripts/assets/vehicles/build.py Resources/City/vehicles.bin` (needs numpy).
- **Countryside follows the terrain** — the land around each city reflects the biome of its cell:
  **grassland** shows open green meadows with soft colour patches, grass tufts, a few lone trees
  and bushes; **temperate forest** is ringed with broadleaf woods mixed with conifers (with
  seasonal leaf colours, bare winter branches, spring blossoms and snow-laden conifer boughs);
  **boreal forest** with dense dark evergreens; **rainforest** with lush tropical broadleaf trees
  and palms; **savanna** with flat-topped acacias and dry grass; **desert** with sand, dunes
  patches, rocks, dead snags and a few palms; **tundra** with stony grey ground, low conifers and
  boulders; **alpine** highlands with a ring of snow-capped rocky peaks, shoulder ridges, conifers
  and scree; **ice cap / sea ice** with white-blue pack ice ground, jagged ice ridges and frozen
  water. Trees are modelled organically: conifers have flared trunks and irregular drooping bough
  tiers; broadleaves have leaning trunks, visible limbs and clustered overlapping crowns; palms
  have curved segmented trunks, drooping fronds and coconuts; acacias fork into layered umbrella
  canopies; bushes and dead snags are multi-lobed/branched. They cast the same real shadow-map
  shadows as buildings. Rivers carry the same countryside along their far bank.
- **Mountains beside the city** — `WeatherSimulation.nearbyMountains(forCellIndex:)` scans the
  terrain grid within two cells of the city's own cell for alpine or high-elevation ground. Each
  such high/alpine area is stored on the city layout as a `CityMountain` (direction, elevation,
  radius, permanent snow) and rendered as real rocky peaks just outside the built-up footprint on
  that side, so a city lying beside a mountain shows it rising behind the town instead of hiding
  it. Peak height and snow cap scale with elevation, season and latitude; permanent alpine peaks
  keep a snow cap all year.
- **Seasons per city (latitude, hemisphere and weather)** — `CityMapSnapshot` derives the city's
  current season from the day of the year and latitude (winter/spring/summer/autumn, reversed in the
  southern hemisphere; the world begins on day 150, and the clock bar uses the same rule) and a seasonal strength from its latitude (weak near the equator, strong at
  high latitudes). Spring gives fresh light-green growth, blossom clusters and greener ground;
  summer deepens foliage and grass; autumn turns deciduous crowns orange/red/gold and the ground
  warm/rust; winter drops leaves from temperate broadleaf/acacia trees, turns remaining foliage
  olive/brown, cools the sunlight/sky/ambient toward blue and lays snow caps on conifers and
  mountains. Seasonal snow cover also settles on roofs/ground when it is cold enough, while the
  live weather condition (snow/blizzard, rain, cloud, temperature) still overrides or adds its own
  snow, wetness, haze and light exactly as the biome requires. Changing season rebuilds the static
  city mesh while keeping the same camera.
- **Seamless landscape, no floating tile** — the countryside ground is drawn out to the horizon
  as one continuous surface (same biome colour), with distant canopy clumps, dunes, ice floes,
  rocky hills and a further ring of big snow peaks for alpine towns filling the outer land.
  Buildings are kept clear of the reserved airfield; distance haze fades the far landscape into
  exactly the sky colour at the horizon, and the sky gradient is computed from the true view-ray
  elevation against the camera pitch — so when you look steeply down at the city the whole frame
  is land, sea or ice fading into mist (no blue void around a rectangular tile), and when you
  tilt down to the horizon the ground melts into the horizon sky instead of ending at an edge.
- **Sea and river water** — water is shaded as a real surface, not a flat sheet: layered animated
  wave normals, Fresnel-weighted reflection of the sky gradient (stronger at grazing angles and
  duller under cloud), deep-to-shallow colour change along the shore, sun sheen and restrained
  glitter on wave facets, thin wobbly foam lines lapping at the shore and both river banks, and
  distance haze. A river is a flowing strip (ripples travel downstream, muddy after rain) between
  the town bank and a vegetated far bank; the sea opens to the horizon. In ice biomes the water
  freezes into pale pack ice with long pressure cracks, wind-blown snow drifts and a snowy shore
  rim (no boats or jetties).
- **Lighting from the sun, the weather and the hour** — the city is shaded by one direct light, the
  sun: its direction and elevation follow the city's latitude, local solar time and season, and a
  shadow map casts real shadows from buildings, trees, people and vehicles. Its colour warms at
  sunrise and sunset. Weather matters: cloud dims and greys the sunlight and sky, rain darkens
  roofs and ground and lays deeper haze, snow settles white on up-facing roofs and ground, storms
  darken and thicken the air. At night (or when the sun is weak in a storm) the sunlight fades to
  a dim blue sky ambient and electric lights take over — warm windows in apartment slabs, villas
  and glass towers, street lamps along principal paved roads, neon crowns, beacons, vehicle
  headlights and the lighthouse — while before electricity only open camp fires light the dark.
- **Altitude in the Selected Region panel** — clicking anywhere on the globe shows the cell's ground
  altitude in metres (or `1.27 km · 1269 m` on high ground; `Sea level` on water) alongside
  temperature, wind, humidity and precipitation.
- **Full Year Info for the Selected Region** — a **FULL YEAR INFO** button in the Selected Region
  panel opens a complete twelve-month climatology for that cell: annual max, annual min and
  **annual average temperature**, annual rain, and for every month the max and min temperature,
  rain in millimetres, rainy days, cloudy days and clear days (temperatures from the same
  seasonal/diurnal model as the live weather, rain and sky cover from the cell's simulated
  climate). Temperature values in the dialog and Selected Region panel — like the globe's
  temperature overlay — use the same continuous cold-to-hot ramp (blue at -15 °C and below,
  cyan, green, yellow, orange to red at +35 °C and above), with a visible gradient legend in the
  full-year dialog.
- **Political layer** — the fifth display layer draws nation territory as a coloured wash over the
  living terrain with readable borders and gentle night-side illumination, so expansion stays
  visible as the planet turns.
- **Resume where you left off** — closing and reopening WorldSim restores the world, camera orbit
  and zoom, selected place, gas mixture, time and speed mode (including Day/s), layer, right-panel
  tab, pinned places, the full live weather state, and the complete civilisation state (nations,
  cities, wars, territory, research progress and the 3000 BC calendar).
- **Inspection** — click anywhere on the globe to drop a pin and read local conditions and biome.
- **Data layers** — switch between the natural Weather view, a thermal heat map, a precipitation
  layer, animated wind streamlines and the Political map.
- **Navigation with deep zoom** — orbit with mouse, trackpad or keyboard; zoom with the scroll
  wheel, pinch, or the `=` (the `+` key; also the keypad `+`) and `-` keys from the whole globe
  right down to town scale (about 20° of the surface across the window, ≈ 75 px per degree), where
  the 4096 × 2048 surface, close-up relief and detail shading show coastlines, rivers and
  countryside around each settlement. A tap of `=` or `-` zooms one clear step and holding the key
  zooms smoothly; focus returns to the globe automatically after generating a world from the seed
  field, so the zoom keys work without an extra click. Pause and time-warp between 1× and 16× or a
  full day per second.
- **Designed for macOS** — frosted-glass HUD, custom sliders and controls, full-screen support,
  native window chrome, app icon and a self-contained `.app` bundle.

## Running

Requirements: macOS 14 or later, a Metal-capable Mac, and the Swift toolchain (Xcode or the
Command Line Tools). No Xcode project is needed.

```bash
# Run directly from the package
swift run -c release

# Build the app bundle in dist/
./scripts/build_app.sh
open dist/WorldSim.app
```

The app bundles no external dependencies. Metal shaders are compiled at launch from an embedded
source string, so the same code works from `swift run` and inside the `.app`.

## Controls

| Action | Mouse / Trackpad | Keyboard |
| --- | --- | --- |
| Orbit the globe | Drag (left or right button); drag speed scales with zoom, so it is slower when zoomed in. The cursor is a hand only over the exposed globe background and a normal arrow over every panel, box and dialog | `W A S D` or arrow keys |
| Zoom in / out (down to town scale) | Scroll or pinch | `=` (the `+` key, with or without Shift) zooms in, `-` zooms out; hold to zoom continuously. `E` / `Q` also work |
| Inspect a region / select a nation | Click on the globe — inside a nation's territory it selects that nation in the **Nations** tab; clicking unowned land or ocean leaves the previously selected nation unchanged. The clicked region is shown and the view smoothly centres on it | — |
| Reset camera | **Reset View** button | `R` |
| New random world | **Random Map** button | `N` or `⌘R` |
| Pause / resume | Pause button in dock | `Space` |
| Time speed 1× / 8× / 16× | Buttons in dock | — |
| Day/s (one simulated day per second) | **Day/s** button in dock | — |
| 1 week/s (one simulated week per second, 7 days/s) | **1 week/s** button in dock | — |
| 1 month/s (one simulated month per second, 30.44 days/s) | **1 month/s** button in dock | — |
| 1 yr/s (one simulated year per second) | **1 yr/s** button in dock | — |
| Jump forward one hour | **+1h** button in dock | — |
| Jump forward one calendar month | **+1 mo** button in dock | — |
| Jump forward one calendar year | **+1 yr** button in dock | — |
| Generate world from a seed name | Type in **Seed name…**, click `Generate` | Return |
| Save the whole game to a Markdown file | **World** panel → `Save` | — |
| Load a saved game from a Markdown file | **World** panel → `Load` | — |
| Add the selected place to Pinned Places | Type in **Name this place…**, click `Pin` | Return |
| Go to a pinned place | Click its row in **Pinned Places** | — |
| Remove a pinned place | Click × on its row | — |
| Show / hide resources on the map | Eye toggle beside the count in the **Resources** tab header | — |
| Select a resource for placement | Click it in the **Resources** list | — |
| Place a resource | Click and hold on the globe; hold longer for higher concentration | — |
| Stop placing resources | Click the selected resource again | `Esc` |
| Create a random nation | **Nations** tab → `Random Nation` | — |
| Found the selected draft nation | Select it, click a land point on the globe, fill in the dialog, `Found Nation` | — |
| Select / deselect a nation | Click its row in the **Nations** list | — |
| Open a nation sheet | Select a founded nation → `Details` | — |
| Open the research tree | Select a founded nation → `Research` | — |
| Open a city from the map | Click its marker on the globe | — |
| Look around a city (3D map) | Drag with the left button inside the city view to pan, with the right button to rotate; scroll or pinch to zoom in to street level; click a person to follow them; double-click to reset the view | — |
| Move the city window | Drag its header strip (the top of the window) | — |
| Close the city window | Close button (red) — the app and the globe stay open | — |
| Open a war from the map | Click the crossed-swords marker at the front line | — |
| Watch a battle | **Watch the battle** in the war sheet, or the binoculars beside an active war in the nation sheet | — |
| Look around a battlefield | Same as the city view; click a soldier to follow them, **Side markers** switches the coloured rings on or off | — |
| Open the AI panel | **AI** tab in the lower-right panel | — |
| Pick the AI model | Model menu at the top of the AI panel (refresh ⟳ reloads the list from the server) | — |
| Turn AI decision-making on / off | **Off** / **AI · Ollama** buttons in the AI panel | — |
| Ask the AI for decisions now | **Ask AI now** in the AI panel | — |
| Give a nation a free technology | Nation sheet → `Grant Technology…` → click a technology | — |
| Give a technology and all its prerequisites | Double-click it in the Research Tree | — |
| Pick a technology | Click any glowing blue card in the Research Tree | — |
| Change layer | **Display Layer** chips | `1` `2` `3` `4` `5` |
| Close a dialog | × button, or `Cancel` in the founding dialog | `Esc` |
| Reset atmosphere | Circular-arrow button | — |
| Full screen | Green window button | `⌃⌘F` |

While a seed, place-name, nation-name or search field is being edited, keystrokes go to the field;
pressing Return commits it and returns keyboard control to the globe. `Esc` still closes an open
dialog even while one of its fields is focused.

At 1× the local clock is literal real time: one displayed second per real second. 8× and 16×
multiply simulated seconds. **Day/s** toggles 86400× time (one simulated day per real second) and
**1 yr/s** toggles one simulated year per real second (365.2425 days/s); the three modes and the
1×/8×/16× pills are mutually exclusive, and clicking any speed pill returns to that speed.
**+1h** advances the whole model — clock, sun, clouds, storms, temperature, humidity, surface
fields and nations — by 3600 simulated seconds in one click, whether playing or paused. Day/s and
the +1h jump integrate the same equations in substeps of at most five simulated minutes, so the
result is equivalent to stepping the model second by second. At **1 week/s**, **1 month/s** and
**1 yr/s** the calendar, the weather and the civilisation all advance at that rate (see *Fast
speeds* below). **+1 mo** and
**+1 yr** jump the calendar, the sun, the seasonal tilt, the civilisation layer (population,
research, expansion, city founding, wars) and the weather fields forward by one month or one
year in a click, whether playing or paused: the weather fields take a couple of ordinary
daily-mean steps (the same coarse step used by Year/s — two for a month, sixteen for a year) so
they stay finite and evolve gently without integrating weeks of five-minute substeps, and then
relax normally from the new date. The dock clock follows whichever region is selected on the
globe, and the civil calendar (3000 BC onward) is derived from the same simulated time.

## Places, named seeds and session persistence

**Pinned places.** Click the globe to select a location (the Selected Region panel shows it), type
a name in the list box under the World panel, and press Return or click `Pin`. Rows can be added
without limit and scroll when the list grows. Clicking a row smoothly orbits the camera so that
place is centred and selects it; the × button removes it. Pinned places are saved with the session.

**Named seeds.** The World panel has a seed-name field and `Generate` button. The name is trimmed
and lower-cased, hashed with 64-bit FNV-1a followed by a SplitMix64 finaliser, and the resulting
64-bit value seeds the same deterministic terrain generator used by random maps. The typed name
(trimmed of surrounding whitespace) is used as the world's display title; `Random Map` clears the
field and uses a fresh random seed. `Atlantis` and `  atlantis  ` produce the same world.

**Map resources.** When a map is created its **general-pool** resources are distributed
automatically from the world seed (`ResourceGenerator` in `Resources.swift`), so the same seed (or
seed name) always puts the same deposits in the same places, on every machine and after every
reload. About one deposit is placed per 8 land cells (≈ 2,000 on a typical world, clamped to
400…3,200), always on ice-free land. The **38 depositable types** carry Earth-like relative
shares: iron 8 %, coal 8 %, wood 7 %, aluminium (bauxite) 6.5 %, quarry stone 5 %, copper 4.2 %,
oil 3.8 %, natural gas 3.6 %, zinc 3 %, limestone 3 %, lead/nickel/salt/gypsum/clay ~2–2.6 %, and
rarer ores, fuels and minerals down to 0.5–1 % for platinum and thorium. Counts are allocated from
those relative shares by the largest-remainder method (using their computed sum as the total),
and every type gets at least one deposit so all 38 exist on every world. **Farmed outputs
(wheat, rice, cotton, wool, rubber, spices, silk, coffee, sugar) and fish are excluded** from the
pool entirely — they are never seeded, listed or placed as deposits; they are produced daily by
farming and fishing (see *Resources, farming and mining* below). `ResourceGeology.swift`
reads the land of the world as a geologist would — mountain belts (volcanic near a coast, folded
inland), ancient shields, sedimentary basins with the forelands of the ranges and the continental
margins, plus aridity, tropical rain, bogs and rivers — and each group of resources picks its
provinces in the ground where it forms, well apart from each other. The first province holds the
most, a few per cent is scattered thinly, and deposits are richest at the heart of a province:
about half of the oil and three quarters of the platinum lie within 1,500 km of one spot, so
some nations are rich in what others must trade or fight for. The total amount in the ground is the same
as with the earlier even spread. No deposits are placed on ocean, sea ice or the polar ice sheets. The seeded
deposits are marked `auto` and drawn smaller (×0.40) and a little gentler than hand-placed ones so
the world's resource map stays readable. The eye button in the **Resources** tab header (beside
the world total) shows or hides all resource deposits on the globe — deposits are hidden while the
placement preview still appears when you place a new one; the choice is saved with the session.

The Resources panel lists all 38 general-pool resource types grouped by category with the number
of active deposits of each type on the current world and the total units left in them (the tab
chip shows the number of deposits on the world). Each deposit registers **8,000,000 units ×
concentration** when it is placed (randomly from the seed or by hand): 100 % = 8,000,000 units,
1 % = 80,000 units. As nations mine, the remaining units fall; an exhausted deposit shows `0`,
stops producing and its marker disappears from the globe (it stays in the world list so the
resource count is stable).

**Clicking a resource node** on the globe (when not in placement mode) opens the **Resource
Deposit** sheet for that node, showing its type and category, coordinates, controlling nation (or
unclaimed wilderness), the era needed to use it, value per unit, registered amount, remaining
units, units mined so far and status. Its **Resource Level** can be changed with the slider
(1 %…100 %, step 1 %) or the `−5 %`, `+5 %` and `100 %` buttons; changing the level re-registers
the deposit at `8,000,000 × level` units (1 % = 80,000; 100 % = 8,000,000), full. Hovering the
level readout shows the exact amount. **Right-clicking a resource node** opens a context menu with
**Details…** and, when a nation controls the deposit, a **Gift** submenu: gift a technology to
that nation (every not-yet-known/granted technology, grouped by era) or open the full gift picker.
A gifted technology activates at once if its prerequisites are known, otherwise it waits as a
grant and activates when they are complete. A save from before farms and fishing were moved out of the pool has
its old crop/fish deposits removed and its general-pool deposits regenerated, keeping only
hand-placed general-pool deposits. Clicking a row selects it
for placement (the cursor becomes a crosshair and the status line shows the selected type and a
hold meter); clicking the selected row again, pressing `Esc`, or selecting another resource ends
placement mode. While a resource is selected, a left press-and-hold on the globe starts a deposit
at that exact point: concentration starts at 25 % and rises linearly to 100 % over two seconds
held, and the preview icon, glow and hold bar grow live with it. Releasing commits the deposit.
Releasing on the same resource within about 1.2° raises the existing deposit to the higher
concentration instead of creating a duplicate. Right-drag, scroll/pinch zoom and keyboard camera
controls remain available in placement mode.

Each deposit is stored as `{ type, lat, lon, concentration, auto, remaining }` (remaining is the
units still in the ground; untouched or pre-depletion saves read as the full registered amount) and
rendered by a dedicated Metal
pass that instances camera-facing billboard quads from a procedurally drawn 6 × 8 icon atlas
(48 cells of 160 px; city and war markers keep their separate 6 × 3 atlas, and the vertex shader
picks the row count from the instance's atlas flag). The vertex shader selects the resource's
atlas cell from its instance data and
anchors the quad just above the cloud shell; the fragment shader adds a concentration-scaled halo
and, while placing, an animated targeting ring. Depth testing against the globe hides deposits on
the far side while allowing them to remain legible over clouds. Resources are kept per world seed
in the session, so switching to another seed/world and returning restores that world's deposits;
a save from before seeded resources, or with an earlier edition of the distribution
(`ResourceDeposit.survey`), is laid out anew when it is loaded: hand-placed deposits stay, and each
type keeps the share that had not been mined yet.

## Nations and civilisation

The civilisation layer starts at **3000 BC** (civil day 0) and shares the weather grid: every
0.5° × 0.5° cell has a terrain, biome, farm rating and weather-driven soil moisture, and every
civilisation update reads the live rain, temperature, cloud and season at each cell.

![A nation sheet in the Classical Age](docs/screenshot-nation.png)

![The 561-technology research tree](docs/screenshot-research.png)

**Creating and founding a nation.** Open the **Nations** tab in the lower-right panel and click
`Random Nation`. A draft appears in the list with a generated name (for example *Aurelia*,
*Nippur*, *Lagash Dominion*), a colour, a government and rolled attributes; the status line says
*click anywhere on the globe to open the nation setup dialog*. With the draft selected, click a
point on the globe: the game snaps to the nearest unowned habitable land cell (avoiding existing
territory and showing the exact latitude/longitude, land summary such as *Grassland · Good
farmland* and the farm rating) and opens the **Found a Nation** dialog. There you can edit the
name, pick one of 16 nation colours, choose one of ten governments (each with a one-line
description), and set eight attributes on 0–100 sliders:

| Attribute | Drives |
| --- | --- |
| Hard-workingness | farm output, research, construction |
| Intelligence | research rate, administration, city growth |
| Strength (body size) | military power, expansion, settler hardiness |
| Creativity | research and culture, happiness |
| Discipline | military power, stability, war exhaustion resistance |
| Cooperation | happiness, stability, expansion, peace likelihood |
| Aggression | war declarations, near-war crises, military power, expansion |
| Fertility | population growth, happiness |

Confirming with `Found Nation` creates the capital city, claims the compact 3 × 3 starting
homeland around it, places the population, grants the nine Stone Age starting technologies (tier 0 of each category except Trade & Economy, which begins with Taxation), switches the
globe to the **Political** layer and selects the new nation. Drafts can be abandoned with `Cancel`
or `Esc`.

**The nation sheet.** `Details` opens a sheet with an **Information List** box on the left: check the
sections you want to see and use the ↑/↓ arrows to sort their order. Only the selected sections are
shown in the scrollable area — Summary & key stats, Treasury & government budget, Research, Food
from land & weather, Migration, Resources/farming & mining, People & ruler attributes, Active wars,
Trade & shipping, and Cities — so the sheet stays focused instead of listing everything at once.
It also includes **Military forces & weapons**: standing personnel, armed personnel and unarmed/support
counts, troops on horseback, in tanks (with tank count), in aircraft (with aircraft count), at sea
(with ship count), artillery pieces, the full list of era-appropriate units (name, role, personnel,
armed count, movement type, weapons and equipment counts) and every weapon/equipment type in service
(spears, bows, muskets, rifles, tanks, fighters, warships, orbital weapons and so on, unlocked by era
and research). It shows population, city count, annual GDP (gold per year: total production, mining, farming and manufacturing), treasury and tax rate, happiness, food security and food per day, stability, territory
in regions, military strength, technology count and current research, the crop basket, **Resources
& Mining**, the eight attributes, active wars with cities and regions taken, **Trade Partners** and
the list of cities (captured cities get an `occupied` tag). `Research` opens the research tree.
Clicking a city row opens its city sheet. The **Treasury (gold)** control lets the player set a
nation's treasury to any amount (`Set`, `+1,000`, `−1,000`, or Return in the input); taxes, trade
settlements, farm building (40 + 25 per farm), city founding and other spending move the balance
automatically. **Gold is money:** every unit of gold mined from the nation's gold deposits is
credited directly to the treasury at its gold value (exported gold earns through the trade balance
instead), so mined gold is as good as treasury gold.

**Resources, farming, fishing & mining.** Under the food section the sheet shows the nation's
resource report. A header line gives the number of deposits worked inside its borders, total mined
and used units per day with their gold value, and its resource GDP bonus; totals for farmed &
fished output (inexhaustible), exports, imports and units remaining in deposits follow. Every
resource the nation mines, farms, fishes, uses, exports or imports is listed in a two-column grid
(coloured by resource, with its gold value per unit): `Mined` (or `Farmed` / `Fished`) and `Used`
units per day, `↑ exported` and `↓ imported` when trade moves any, `Left X of Y units` for mined
deposits (or an `Exhausted` line when nothing remains), and for farmed/fished rows a note that the
output is produced daily and never runs out. The list is built from
`CivilizationSimulation.resourceReport`, which works out from current borders, deposits and
outputs:

- **Farming outputs** — wheat, rice, cotton, wool, rubber, spices, silk, coffee and sugar are
  produced each day, never mined from deposits and never depleting. Each has a base daily output
  (wheat 3.0, rice 2.6, cotton 1.3, wool 1.2, sugar 1.1, rubber 0.8, coffee 0.8, spices 0.6,
  silk 0.6 units/day) scaled by
  `(1 + 0.12·min(agriTech, 60) + 0.04·era + 0.25·min(farmBonus, 4)) × (1 + 0.12·farmsBuilt)`, and
  only produced once the nation's era can use that crop (cotton, spices, silk and sugar from the
  Bronze Age, coffee from the High Medieval, rubber from the Industrial Age). So each Agriculture
  technology researched raises the output of every farming resource.
- **Fishing** — the fish output per day is the nation's fishing-activity yield (coastal waters and
  river fishing), boosted 5 % per built farm; it is **inexhaustible** — fishing never depletes any
  deposit and never runs out, and a landlocked nation with no fisheries has none.
- **Farms are managed automatically by the AI rulers** — each new Agriculture technology
  researched beyond the starting one unlocks one **farming idea**, and every 3 regions of territory
  held supports an extra farm plot (`farmIdeas = max(0, agriTech − 1) + max(0, territoryCount / 3)`).
  The nation's rulers decide for themselves whether another farm is needed: when food security is
  below 110 %, cities are over 80 % full, or the population is growing with food below 125 %, and
  the treasury can comfortably pay `40 + 25 × farms already built` gold, a farm is built
  automatically (at most one every 90 days). Each farm raises total food yield and city population
  capacity by **8 %**; farming output gains 12 % per farm and fishing gains 5 %. The nation sheet
  shows only the current farm count ("managed automatically by the nation's rulers") and the daily
  farming & fishing outputs — there is no player Build Farm button.
- **Mining and trade** — farmed and fishing output is used first to meet the nation's needs (so it
  never depletes deposits); only the remaining need is supplied by mining deposits. Surpluses of
  any resource — mined, farmed or fished — are sold along trade links (land and sea), and shortages
  are imported (section continues below).

- **Usable resources by era** — every resource has a `minimumEra`: Stone Age 0 (quarry stone,
  clay, salt, peat, wood, wheat, rice, wool, fish), Bronze Age 1 (copper, tin, gold, silver, lead,
  sulfur, gems, limestone, gypsum, cotton, spices, silk, sugar), Iron Age 2 (iron, slate), Classical
  Age 3 (zinc, marble, granite), High Medieval 5 (coal, coffee), Industrial Age 9 (platinum,
  aluminium, nickel, cobalt, chromium, manganese, oil, natural gas, oil shale, tar sands, phosphate,
  potash, graphite, rubber), Electric Age 10 (tungsten, titanium, rare earths) and Atomic Age 11
  (uranium, thorium). A deposit of a resource whose `minimumEra` is above the nation's era is never
  mined, has no demand, and is not traded; farming outputs likewise appear only from the era that
  can use them.
- **Finite deposits** — every deposit registers `8,000,000 × concentration` units when placed
  (100 % = 8,000,000; 1 % = 80,000). `ResourceDeposit.remaining` stores what is left; untouched and
  old saves default to the full registered amount. During each simulation step the units actually
  mined (`used at home + exported`) are subtracted from the deposits that supplied them,
  proportional to their output. When a deposit reaches 0 it stops producing and is no longer
  drawn on the globe.
- **Mining** — only deposits on cells inside the nation's own borders are worked. Each can supply
  `concentration × 12 × (0.55 + 0.20·era + 0.012·min(researched, 500)) × (0.65 + 0.55·hardWork)`
  units per day (a 0.6-concentration deposit in an early realm produces about 4 units/day), capped
  by what is left in the ground over the step — so a Bronze Age realm does not mine iron, deposits
  outside its borders belong to no one, and a nearly empty deposit only yields its last units.
- **Use and demand** — each resource has a gold value and (for usable resources) a daily requirement
  `(baseDemand + population × demandPerCapita) × (1 + 0.10·era + 0.015·min(researched, 400))`.
  Farmed and fished output is used first (it is inexhaustible), then mined output; what remains
  is surplus and unmet need is deficit. Only the amount of mined output used at home plus sold
  abroad is extracted, so deposits are never spent on resources nobody takes.
- **Trade** — along existing trade links (peaceful neighbours only), a nation's surplus of a
  resource is shared among its partners in proportion to link strength, and each partner short of
  that resource buys up to 85 % of its share of the deficit, limited by 85 % of the seller's share
  of the surplus. Exporters and importers are recorded per partner and per resource, so the Trade
  Partners section shows, for each partner, `Exports →` and `Imports ←` lists with units per day
  and the gold value of each direction; partners that exchange no resources say so.
- **GDP bonus** — the gold value of all resources the nation actually uses (mined, farmed, fished
  plus imported, capped by demand) per person gives `clamp(value / population × 4.5, 0, 0.45)`; every city's GDP is
  multiplied by `1 + resourceBonus`, which also increases treasury income through the tax rate.
  The bonus is recomputed every simulation step (and on restore / when a deposit is placed) before
  city GDP is set, so resources inside a nation's territory benefit it directly and trade fills
  the gaps with partners that hold a surplus.

**Manufacturing (2,500 items).** Every technology in the tree unlocks 4–5 manufacturable items, for a
catalogue of **2,500 items** ranging from Stone Age clothing (*Wool Tunic*, *Linen Cloak*) through
tools, weapons, vehicles, machinery and medicine to orbital-era AI (*Large Language Model*,
*Neural Network Chip*, *Autonomous Agent*). Each item records its technology/era and category, a
**small research time** (0.35–1.5 simulated days to learn once its technology is known), its
**experience level**, **surplus**, **production cost**, export price and imported amount. The
**Manufacturing List** button in a nation's Research section opens the searchable list (unlocked
items or all 2,500; era, category, inputs, level/experience bar, daily output, surplus, cost,
price and imports).

- **Production:** for every unlocked item, after its item research finishes, daily output is
  `baseOutput × labour × (1 + 0.03 × min(level, 15)) × inputSatisfaction`.
  `labour = clamp(population / 1000, 0.02, 60)` — production is proportional to population: a 25-person settlement makes about a hundredth of what a 2,500-person realm makes.
  `inputSatisfaction` is the weakest supply ratio among the item's input resources (from the
  previous resource-economy step); **there is no production without inputs** — an item needing oil,
  marble, iron, etc. is only made from resources the nation owns, farms or imports. Planned
  `production × input quantity` is added to the nation's resource demand, so missing inputs create
  demand that resource imports (paid for with exports or treasury gold) can fill; if no supply is
  available, output for that item is zero.
- **Experience & mastery:** production builds experience every tick,
  `experience += produced × days × (0.6 + 0.4 × clamp((population/1000)^0.30, 0.4, 4.0))` — more
  people learn the craft faster — and `level = min(100, floor(sqrt(experience / 5)))`. Higher
  levels reduce production cost by up to 20 % and lower the export price (quality factor
  `1.12 − 0.15 × (1 − exp(−level/10))`).
- **Internal demand & comparative advantage:** each item has daily home demand
  `demandPerCapita × population`. Output satisfies home demand first; the remainder is surplus for
  export. Local resources lower the cost (`0.75 + 0.50 × (1 − inputSatisfaction)`), while a
  cheaper foreign producer can displace up to 20 % of a nation's local production when its price is
  below 90 % of local cost.
- **Goods trade:** for each item, connected nations (same landmass overland, shared border, or
  shipping sea route) with demand buy from the exporter with the best experience quality per gold
  (`(1 + 0.12 × quality) / price`), so experienced producers and countries with cheap local inputs
  win orders. Exports are subtracted from the exporter's surplus and added to the importer's
  imported amount. **Trade payments:** each nation's net trade balance (resource exports minus
  imports, plus manufactured exports minus imports, at current prices) is settled in gold every
  step — exporters earn treasury gold; importers pay from their treasury when they have nothing
  to barter (treasury never goes below zero).

**The 3D city window.** Clicking any city marker on the globe (or a city row in the nation sheet)
opens a separate, movable, resizable window for that city. The header gives population, crime
rate, wealth per person and the current era. The main panel is a live 3D Metal view of the city
that can be orbited and zoomed down to street level, with the legend and the sunlight/weather line
underneath (condition, cloud, sun elevation, local clock, temperature) plus the settlement class
chip and a line naming the settlement's houses, farm plots and the specific crops grown in its
fields. The details column beside it opens with the city's current conditions (weather, temperature,
local time, season, latitude and longitude, all live), then lists population and settlement level (with birth/death rate), crime rate (with tier), wealth
per person, city GDP, happiness, food supply, defence and founding date; **Era & architecture**
(era progress bar, live counts of older/current/already-restyled parcels, and the lighting note);
**Waterfront & transport** (the harbour of the current age on its sea coast or river, or inland; whether the railway
site and airfield site are reserved or open, with the age they open in); **People & movement**
(discipline, orderliness and the walker/car note); **Population & origins** (current owner's share
versus the original founder's share); and **Food, buildings & history** (crop basket, food mix,
the settlement's own field crops/farm count, buildings, capture count, last capture and date, and
the saved map seed/size/founding era).

How the city is built and updated:
- **Saved layout and population-driven houses.** The first time a city is opened,
  `CivilizationSimulation.ensureCityMap` assigns its saved `mapSeed` (a stable hash of name + id
  for old saves), `mapSize` (a size class from the population then) and `mapFoundingEra`. The
  street web, footprint and special sites are regenerated deterministically from those values and
  the terrain water side; the ordinary house parcels use a separate SplitMix64 stream and their
  target count comes from the **current city population** (`CityMapLayout.dwellingTarget`). When
  the population changes enough to change the target, `AppController` regenerates the layout and
  the renderer rebuilds the static mesh (also when the settlement class or population/dock size
  bucket changes) while keeping the same camera; growing the population appends new parcels
  without moving the existing ones, shrinking removes the last ones. Villages have only a small
  central square (and, once Market Squares is known, a market) with no civic/temple/park/railway/airfield sites; those appear
  progressively in towns and cities.
- **Organic shape and street plan.** `CityMapLayout.make` first defines a random area-normalised
  warped footprint (stretch, squash, odd harmonics and a unilateral lobe; never symmetric), then
  grows a central square ring, irregular ring roads hugging that footprint and the shore, wiggly
  radial lanes, a waterfront road and crooked side alleys. Parcels are rejection-sampled along
  those lanes in tightened asymmetric lots with random rotation, size, spacing and no 2×2 mirror
  grid; markets, plazas, civic buildings, temples, parks, workshop sites and the landmark (scaled
  by settlement class), plus a railway station edge parcel for towns/cities and an outlying
  airfield for cities of class 3+, are placed deterministically.
  Villages get a plain trodden-earth village green with a stone well and a broadleaf tree instead
  of a paved plaza/fountain/statue. The settled ground is drawn from the footprint polygon, and
  forests/rocks are kept outside it by point-in-polygon tests. **The city is not built on a flat
  plane:** the 3D scene generates a detailed rolling terrain mesh (132×132 grid) around the
  settlement from a seeded multi-wave height field. Relative relief comes from the world terrain
  cell's elevation and local ruggedness (`Simulation.cityTerrainProfile`): flat grassland still
  gets gentle ups and downs and micro-undulation, while hilly/upland/alpine cells get higher
  rolling hills and ridges. Ground normals are smooth-shaded, sloped ground exposes rock/earth
  tones, the built-up footprint is tinted into terrain colours, and every road/path ribbon,
  farm field, tree, rock, mountain, building, person, vehicle, train and aircraft follows the
  terrain height. Buildings and farm fields sit on levelled terraces/pads cut into the slope,
  with foundations extending into the hillside so nothing floats or is buried. Each parcel stores its own `variant` used both for the staggered
  era/street transitions and for shape variation. `CityMapLayout.population` stores the
  population the layout was built for; harbours read the live snapshot population directly.
- **Village, town and city.** Population decides the settlement class (`SettlementClass` in
  `CityMap.swift`): under 500 people is a **village**, 500–2,999 a **town**, and 3,000+ a **city**.
  The change is progressive, never a sudden rebuild: the dwelling target grows steadily with
  population while the farm target (`farmTarget(forPopulation:radius:)`) shrinks steadily — about
  20–24 farm plots around a small village, fewer and fewer through a town, and almost none at
  3,000 fading to zero by ~3,400 as houses, streets and urban infrastructure take over. A village
  has only 2–4 house parcels clustered near its green; streets exist only where the built parcels
  are. Farm plots
  are rejection-sampled outside the built-up footprint on their own SplitMix64 stream, so existing
  parcels and farms stay put when the targets change; the rendered farm count drops one plot at a
  time as the population grows.
- **Fields appear once farming is discovered.** A village or town has no fields until its nation knows
  an Agriculture technology beyond the Foraging it starts with (`knowsFarming`, `agriTech ≥ 2`).
- **They grow what that spot grows.** `cityFarming(id:)` runs the food simulation's own crop rule
  (`cropMix`) on the settlement's cell, using its lasting climate — mean temperature, soil moisture,
  normal rainfall, river, irrigation — and the nation's farming knowledge. Up to six crops share the
  plots by their weight in that rule. A desert without a river and the ice caps have no fields; new
  crops (rice, maize, potatoes, sugarcane …) appear when the nation has the knowledge for them. The
  city window names the crops that have a field, or says that farming is not discovered yet.
- **Every crop has its own plants** (`CityCrops.swift`): wheat and rye ears, nodding awned barley, oat
  sprays, millet tails, russet sorghum, rice in banked, flooded paddies, blue-flowered flax, maize with
  tassels and cobs, jointed sugarcane, bananas, taro, vines on posts and wires, olive and fig orchards,
  date palms, peas on sticks, low pulses, flowering potatoes, turnips, cabbages and leeks. Some plots have a
  post-and-rail fence and a small shed.
- **Fields follow the calendar, crop by crop.** Every crop has its own working year
  (`CityCropLook.Calendar`): bare worked soil, pale seedlings, deepening green, flowers or ears, the turn
  to its own ripe colour, harvest, stubble, and the plough again. Wheat and rye are sown in autumn, stand
  short through winter and ripen by July; barley and oats are sown in spring; maize, millet, rice and
  sorghum ripen in September; turnips stand into winter; rice and taro basins lie flooded before
  planting. Vines and figs open, set fruit, colour and drop their leaves; olives and dates stay green
  while the fruit ripens. Work starts later nearer the poles, the southern hemisphere is half a year
  apart, and where there is no real winter each field is sown again after its harvest, so neighbouring
  fields stand at different stages. Plants age with the simulated date (`CityWorld.grow(day:)`) without
  rebuilding the scene, a few days apart within a field.
- **No pre-made empty roads or paths.** The seeded street skeleton is generated first so parcel
  positions stay deterministic as the population changes, but after houses, markets, plazas and
  other built parcels are placed, every street is **pruned to the stretches that actually serve a
  building**. Stretches with no nearby parcel are dropped, so a small village is never left with a
  large empty road web where there are no houses. Villages also cluster their few houses around
  the central green and market (within about half the map radius), and the settled ground patch
  and tree line shrink to the extent actually built on (`CityMapLayout.builtExtentFraction`);
  the surrounding countryside fills the rest. As houses are added the streets serving them grow
  progressively around the real buildings.
- **Village pathways that grow into roads.** A small Stone Age village's lanes are drawn as
  simple **single-person walking paths**: very narrow, light trodden-earth trails with soft
  wobbly edges blended into a grassy/frosty seasonal verge, a barely visible trodden centre, no
  wheel ruts, shoulders, markings or road furniture. A `roadness` value (0→1) rises with both
  **population and era** (`pathRoadness`): as the village grows the path widens from about half a
  road's width, gains a worn centre and then soft ruts; once it is large enough or the era reaches
  cobbled/paved surfaces it becomes a wider mud lane, cobbled street or shoulder-edged asphalt
  road. Pedestrians use the same visual street width so they walk on the drawn path. Towns and
  cities widen into proper lanes, cobbled streets and asphalt roads as population and era advance.
- **Era transition.** `styleEra(for:development:foundingEra:)` is
  `clamp(floor(development + 0.25 − 0.75·variant), foundingEra, 13)` where `development` is
  era + research progress through the era. A parcel whose style era changes is re-modelled in the
  new style and grows up from 10% to full height over 3.2 s (eased), while its neighbours stay
  older until their own thresholds arrive. Street surfaces use the same threshold
  (`surfaceLevel(development:)`: packed mud below 4.7, cobbles to 8.7, asphalt after) and rebuild
  the static mesh when any street changes.
- **Crime and movement.** `cityCrimeRate` (crowding, discontent, unrest, indiscipline, poverty,
  era/stability order bonus and government `crimeMult`) is refreshed with the simulation.
  Orderliness = `clamp(0.15 + 0.65·discipline + 0.25·stability/100, 0.15, 1.0)` sets how tightly
  the streets are kept, as the window's text describes it; loiterers (in dark
  clothes, idling around markets/plazas/the landmark) scale with the crime rate. Cars appear once
  development ≥ 9.45 and drive only on asphalt streets.
- **Lighting.** `CitySceneRenderer` computes the sun direction from the city's latitude, local
  solar time (`localSeconds`) and season declination, plus cloud, rain/snow wetness and snow cover
  from the city's own live `RegionInfo` (refreshed with the simulation independent of what is
  selected on the globe). A 2048² depth shadow map rendered from the sun each frame feeds PCF
  shadowing of direct sunlight; hemisphere ambient light gives sky/ground bounce; distance fog
  thickens with rain and cloud; a sky pass draws the day/night/twilight gradient, sun disc and
  glow, overcast grey and stars at night. Emissive light sources (windows, lamps, neon, beacons,
  headlights, lighthouse, camp fires) are boosted when the sun is weak. Day-to-night and weather
  transitions are smooth because every frame eases by the sun elevation and cloud.
- **Project files.** `CityMap.swift` (layout, streets, agent specs, waterfront/transport data),
  `CityScene.swift` (Metal shaders, mesh builders, buildings, people, vehicles, boats, trains,
  aircraft, static/agent scene assembly), `CitySceneRenderer.swift` (Metal renderer, shadow map,
  lighting, orbit/zoom `MTKView`, SwiftUI bridge and the window drag handle), `CityMapUI.swift`
  (snapshot and the SwiftUI window content).

**The research tree (Civ-style horizontal tree view).** 14 eras — Stone Age, Bronze Age, Iron
Age, Classical Age, Early Medieval, High Medieval, Renaissance, Age of Sail, Enlightenment,
Industrial Age, Electric Age, Atomic Age, Information Age and Orbital Age — each with 10
categories (Agriculture, Construction, Metallurgy, Military, Writing & Science, Trade & Economy,
Medicine, Transport, Energy & Industry, Culture & Governance) and 4 tiers (base, Improved,
Advanced, Mastery), which with **Taxation**, the first technology of Trade & Economy, makes
**561 technologies**. A technology's prerequisites are the previous tier
of the same category, and across eras the top (Mastery) tier of the previous era plus one related
discipline of the previous era.

The dialog lays the whole tree out as a horizontal graph: **time runs left to right** — 57 columns
(one for Taxation, then 4 tiers per era × 14 eras, grouped under era headers with alternating bands) — and **each row is
one discipline**, with the discipline names pinned on the left. Every technology is a node card
(name, state icon, RP cost, a coloured stripe for its discipline, percent when being researched,
KNOWN / GRANTED tags) drawn at its era/tier column and discipline row. **Prerequisite lines** are
drawn as smooth left-to-right curves (straight and right-angled between neighbouring tiers in a
row, sweeping S-curves for the cross-discipline prerequisites from the previous era) with a dot at
the target; the lines touching the focused or hovered technology light up cyan so its path through
the tree is easy to follow. Node states: Known (green), Researching (amber, with percent),
Available (cyan ring and node), Granted for free while waiting for prerequisites (violet, gift
icon) and Locked (grey, padlock). Hovering a node shows its full tooltip (era, discipline, cost,
state, prerequisites, bonuses); the footer shows the legend and the focused technology's summary.

**Moving horizontally.** Selecting a technology — clicking a node (whether available or locked),
searching (the first match is focused automatically) or jumping with an **era chip** above the
tree — smoothly slides the tree horizontally so that technology's column sits in the middle of
the viewport, Civ-style. When the current research project changes (a project finishes, the AI
picks one, or you pick one) the tree also glides to the new project. The tree opens already
centred on the nation's current research (or latest known technology). Besides clicks, the view
scrolls horizontally with the mouse wheel or trackpad (vertical scrolling and horizontal swipes
both move it through the eras), with Shift-wheel / horizontal swipe, and with the draggable
horizontal scrollbar under the tree; only the columns in view are rendered and clickable.

**Clicking** a node once selects it to be researched first (the current research); **double-clicking** a node gives it to the selected nation for free together with every technology it rests on, back to the roots of the tree, all known at once (`TechTree.chain`, `grantChain`); if Taxation is among them, a nation of one city still has no treasury until it holds a second. Right-clicking any node opens a context menu: **Set as Current Research** redirects research to it, and **Gift Research to <Nation>** gives that technology to the nation for free (it activates at once if its prerequisites are known, otherwise it waits as a granted technology and activates when they are complete). Clicking an available node redirects research to it (the current research strip at the top shows
the project, progress in RP and output per day); clicking a locked node explains the missing
prerequisite in the footer. **Grant Technology…** (the free-technology picker) keeps its searchable
era-filtered card list. When a project completes, all its bonuses apply immediately (farm,
expansion, military, economy, research, happiness, health, stability, administration, irrigation,
assimilation, communication) and the available technology that can be finished soonest is picked
automatically, so
research never stalls. Progress invested in an abandoned project is kept.

**Granting a free technology.** The nation sheet's `Grant Technology…` button opens a searchable,
era-filtered picker with all 561 technologies. Clicking one gives it to that nation for free. If
every prerequisite is already known (including earlier grants) it takes effect at once. If the
chain is incomplete, the nation *receives* it but cannot use it — the card is marked `GRANTED`
(and the research tree card purple with a gift icon), and it waits: the instant the prerequisite
chain is complete — through research or further grants, cascading through several granted
technologies in one step — it activates automatically with all its bonuses. For example, gifting
Computer Science to a Stone Age people does nothing until its whole prerequisite chain is known,
then works immediately. Granted technologies are saved with the nation and listed in the nation
sheet and Markdown save.

**Education: schools, colleges, universities and literacy.** Nothing is created for free: every
settlement must **build and maintain its own schools, colleges and universities from the national
treasury**. Desired numbers follow the city's population, era and administration/research bonuses,
multiplied by the education funding ratio (policy spending vs baseline), so a government that
starves education or hoards gold instead of funding it wants and builds fewer institutions:

- **Schools** (all eras): base `max(1, round(population / max(300, 1200 / (1 + 0.25·era + 0.12·admin + 0.08·research))))`,
  then multiplied by the education funding ratio (clamped 0–4× and rounded).
- **Colleges** (from the Classical Age, era ≥ 3):
  `round(population / max(3500, 9000 / (1 + 0.45·era + 0.20·research + 0.12·admin))) × education funding`.
- **Universities** (from the High Medieval Age, era ≥ 5):
  `round(population / max(6000, 14000 / (1 + 0.40·era + 0.20·research + 0.12·admin))) × education funding`.
- Each new school/college/university has a one-off construction cost paid from the treasury and a
  daily upkeep (paid before policy spending). If the treasury cannot pay, or if education funding
  is cut so the desired count drops, excess facilities are closed. Facilities only work to the
  extent upkeep was actually paid.
- **Literacy** (0–100 %, shown on the nation sheet):
  `schooledLiteracy + knowledge × intelligence factor × coverageF`, where
  `schooledLiteracy = 0.45 × coverage × intelligence factor`,
  `coverage = clamp((schools × pupilsPerSchool + colleges × pupilsPerCollege + universities × studentsPerUniversity) / population, 0, 1)`,
  `pupilsPerSchool = 20 + 3·min(communication, 60)`,
  `pupilsPerCollege = 60 + 3.5·min(communication, 60)`,
  `studentsPerUniversity = 80 + 4·min(communication, 60)`,
  `coverageF = 0.45 + 0.55 × coverage`,
  `knowledge = 1 − exp(−(max(communication, 1) / 30)^1.3)` and the intelligence factor is
  `0.70 + 0.60·intelligence` (0.70–1.30). Effective school/college/university counts are scaled by
  the fraction of facility upkeep the treasury actually paid, so underfunded or unbuilt schools
  leave literacy (and research) low. Without schools only informal knowledge contributes.
  The nation sheet's education tile shows schools, colleges, universities, hospitals, facility
  quality and upkeep funding; built facilities are listed on each city.

**Research model.** Output in research points per day is

`0.00023 × people × growth × communication^0.80 × education × universities × creativity × intelligence × government × contentment × research techs × war penalty ÷ lead slowdown`

**Lead slowdown: progress keeps to Earth's calendar.** Every era has its real-world opening date:

| Era | Opens | Era | Opens |
|---|---|---|---|
| Stone Age | already half over in 3000 BC | Age of Sail | 1550 AD |
| Bronze Age | 2600 BC | Enlightenment | 1700 AD |
| Iron Age | 1200 BC | Industrial Age | 1800 AD |
| Classical Age | 500 BC | Electric Age | 1880 AD |
| Early Medieval | 500 AD | Atomic Age | 1940 AD |
| High Medieval | 1000 AD | Information Age | 1980 AD |
| Renaissance | 1400 AD | Orbital Age | 2020 AD |

A technology's own date lies within its era according to its tier (tiers I–IV open at 0, 25, 50 and
75 % of the era). From that date onward it is researched at full speed. Before it, research is
divided by `exp(20 × lead)`, where `lead` is how far ahead of the calendar it is, measured in eras,
up to 300× slower. Strong nations can therefore still run ahead of history, but only by a fraction
of an era, while small or late nations are not held back and can catch up. The slowdown applies to
the RP/day shown for the current project, and the research tree names it ("ahead of its time, N×
slower"). Dates and strength are `TechTree.eraStartYears`, `leadSteepness` and `maxLeadSlowdown`.

- **Population size** — science is done by people: `people = (population / 300)^0.45` up to a million
  (a 3,000-strong nation produces about three times as much as a founding band of 300), and beyond a
  million only half as much again for every tenfold.
- **Growth** — a growing people has more young minds and more exchange: the growth factor runs from
  0.78 for a stagnant population to 1.0 at about 0.8 % a year and up to 1.13 for faster growth.
- **Literacy** — the main engine: `education = 0.85 + 0.55 × literacy` (0.85 at 0 % literacy, 1.40
  at 100 %). Writing, printing, schools, universities, media and the internet all reach research
  through literacy rather than only through a raw communication multiplier. Rising literacy also
  determines the birth rate (demographic transition): `birth × max(0.35, 1 − 0.65 × literacy)` —
  births fall by up to 65 % at full literacy. Medical research separately lowers the death rate
  (`death × max(0.12, 1 / (1 + 0.12 × health bonus))`).
- **Universities & colleges** — `1 + 0.35 × (1 − exp(−universities / 5)) + 0.12 × (1 − exp(−colleges / 4))`:
  no universities/colleges = ×1.0, a handful of universities ≈ ×1.2, plus colleges ≈ ×1.3, many
  ≈ ×1.47. The whole research output is also multiplied by the fraction of facility upkeep the
  treasury actually paid (facilities only work when funded), and universities/colleges also
  contribute to literacy coverage.
- **Creativity** — `0.55 + 0.80 × creativity` (0.55–1.35): fuels research directly **even where
  literacy is low** — an illiterate but highly creative people still produces RP.
- **Intelligence** — `0.85 + 0.30 × intelligence` directly on research, and more importantly
  through literacy (`0.70 + 0.60 × intelligence`): intelligence assists education, so clever
  peoples turn the same schools into far higher literacy, which compounds into research.
- **Communication** (`1 + Σ communication` from researched technologies, raised to 0.80) — every
  technology adds a little by spreading people and trade (Writing & Science 0.022·k, Trade
  0.020·k, Transport 0.018·k, Governance 0.012·k, …), and milestone technologies add a step
  change spread over their four tiers: Early Writing +1.2, Alphabetic Script +1.2, Libraries +1.5,
  Monastic Schools +1.5, Universities +2.5, Printing +4.0, Scientific Journals +3.0, Encyclopedias
  +2.5, Public Schools +4.0, Electric Media +7.0, Computer Science +7.0, Internet +12.0, Digital
  Governance +6.0, Artificial Intelligence +10.0. Communication raises literacy and knowledge,
  and multiplies research directly, which is what lets science accelerate in the modern eras.
- **Government** (republic, technocracy and merchant republics ahead; theocracies and feudal
  realms behind), **contentment**, Research technologies (up to +144 %) and war (−20 %) scale the
  total. The nation sheet shows Literacy, Schools and Universities tiles and the research line
  ("Output +x RP/day · literacy X% · N schools · M universities · communication ×C") plus the
  creativity/intelligence contribution; Markdown saves record them too, and the AI rulers are told
  about education in their rules and state.

The practical effect, measured on simulated worlds run from 3000 BC to 2100 AD: a typical nation
opens the Bronze Age about 2600–2000 BC, the Iron Age about 1600–1400 BC, the Classical Age about
670–600 BC, the Early Medieval about 200–290 AD, the High Medieval about 900 AD, the Renaissance
about 1320, the Age of Sail about 1530, the Enlightenment about 1680, the Industrial Age about
1790, the Electric Age about 1870, the Atomic Age about 1935, the Information Age about 1980 and
the Orbital Age from about 2020. A tiny one-city people can lag by a thousand years or more.
Relative comparisons still hold: in an attribute comparison, a highly
creative but unintelligent people (creativity 95, intelligence 25) out-produced a highly
intelligent but uncreative one at the start; the intelligent people's higher literacy compounded
into faster growth and research later.

**Food from land, location, climate and altitude.** Each owned cell contributes up to three
kinds of food, scaled by the nation's farming knowledge and irrigation:

- **Crops** — from the cell's farmland rating (biome, soil moisture, river), multiplied by
  temperature and water availability. Temperature and moisture select the crop basket: wet
  tropical lowlands grow rice and bananas, temperate plains wheat, barley, oats, peas and lentils,
  Mediterranean and warm drylands wheat, barley, olives, grapes, chickpeas, and very cold lands
  rye, turnips and (with knowledge) potatoes. **A desert cell without a river grows no crops**; a
  river valley in the desert farms well (its river supplies water regardless of irrigation works)
  and grows barley, wheat, dates, figs and chickpeas. Frost lands can farm hardy crops.
- **Animal husbandry** — grazing potential from open grassland, savanna and steppe, modest in
  forests and rainforest, the mainstay of deserts, and **much limited in frost lands** (tundra,
  boreal forest, ice cap) and on high mountains; cold and drought cut it further.
- **Fishing** — a cell next to the sea (any of its eight neighbours) is a fishing coast and adds a
  large share of food (frozen seas give little); rivers add a small inland catch.

**Altitude** lowers both the farming and grazing potential of a cell (high ground is cold, thin
and steep), on top of its effect through temperature. Total production is

`yields × 4.2 × labour × (1 + 0.08 × farmsBuilt)`,

where `yields` sums every owned cell's crops, herding and fishing, `labour = max(0.85, density^0.62)`
with `density = population / (ownedRegions × 42)` — **more people work the same land more
intensively**, so production rises with population instead of hitting a fixed ceiling — and
farming research multiplies the land itself: `farmMult = 1 + 0.55·min(farmBonus, 12) + 0.03·agriTech`
(up to a much higher ceiling than before), with irrigation up to 1.8. More land adds more regions
(and farm plots); built farms add 8 % each; agriculture research lifts both the land multiplier
and the farmed-resource outputs.

The nation and city sheets show the food basket (crops plus *Pastoral Herding* and *Fishing* as
they actually contribute), the mix — e.g. *Farming 57% · Herding 37% · Fishing 6%* — food per day
and food security. Food security is production divided by need (`0.022` food per person per day);
shortages lower births, raise deaths (famine below 30 %) and lower happiness. Population capacity follows the
food supply: a city's cap is the greater of its housing (`760/600 × level × health × administration
× farm capacity`) and `population × food ratio`, so while food security is above 100 % the city can
hold and feed proportionally more people and growth continues (5× slower now, around 0.2–0.6 % a year even with softening
crowding, `crowdBirthF = max(0.45, 1 − 0.30·crowding²)`, `crowdDeathF = 1 + 0.18·crowding²`; `foodBirthF = 0.66 + 0.38 × clamp(food, 0, 1.40)` rewards abundant food, and war casualties never push a city below 25 or remove more than 35 % of the population at once);
populations settle near 100 % food security instead of stalling under a fixed housing ceiling while
food is still abundant.

**Expansion: as far as the population supports.** A region on the simulation grid is a large
tract of land (1.4° × 1.4°, about 150 km across). Nations now try to expand their borders as much
as possible: there is no slow multi-year pace and no growth gate. Each nation accumulates an
expansion budget at a fast base pace:
`perDay = (0.85 + 0.35·cooperation + 0.30·hardWork + 0.10·aggression) × government × technologies × food × war`,
where technologies multiply by Expansion knowledge (up to ×1.70), food security gives 0.70–1.05
and war gives 0.75. The budget may bank up to **12**; reaching 0.55 starts expanding, and up to
four frontier regions can be claimed per spatial step while the budget lasts. A frontier region
can be claimed only when the people living near it can hold it: the population of the nation's
cities within 4 grid cells (≈560 km) of that cell must be at least 42 for every region the nation
already holds in the same neighbourhood, counting the new one. A founding nation starts with a
compact 3 × 3 homeland (about eight or nine regions) around its capital; its frontier then fills
in promptly up to what its local population supports, and grows further only as the local
population grows — roughly one extra region per 42 additional residents living nearby. Only cells
with food potential (`landFood ≥ 0.05`) within a city's reach and affordable with the current
budget are settled.

**Territory grows around cities.** Every frontier cell must lie within the **territory reach of
one of the nation's own cities**:

`reach (grid cells) = 0.90 + 1.05 × log10(max(population, 60) / 100) + 0.04 × min(administration + expansion, 10)`, clamped to 0.85…3.40.

One cell is about 150 km, so a small town of 150 people reaches about 1.1 cells (≈165 km), a city
of 1,000 reaches 2.05, one of 3,000 reaches 2.55 and a metropolis of 10,000 reaches 3.1 cells
(≈460 km); a brand-new town of under ~120 people cannot expand beyond its own cell at all. As a
city grows its reach grows, and its frontier cells become eligible one by one. A new city starts as
a single cell and grows its own surroundings; it may remain separate if the land between is open,
or be absorbed into a larger neighbouring city (the existing town-merger rule) — and because
territory outside city reach is released, a merged town's far outskirts return to the wild unless
another city's reach covers them.

Every 30 simulated days the game also **trims territory outside city reach**: any owned cell
further than `reach + 0.50` cells from *every* city of its owner nation is released back to
unowned land (existing cities stay). Older far-flung claims and long arms are given back so the
border stays close to the nearest city (normally within about 1–3 cells, ≈150–450 km) instead of
stretching hundreds or thousands of kilometres into empty country. Released land can be settled
again later as a nearby city grows or a new town is founded.

When the budget can pay, one adjacent unowned frontier cell that is within a city's reach and
supported by the local population is chosen by its score:

- **Compactness** — how many of its eight neighbouring cells already belong to the nation
  (`support`): `compact = 0.60 + 0.42·support` (1 neighbour → 1.02, 4 → 2.28, 7 → 3.54). Cells that
  fill in around the city are strongly preferred over lone tips, so each city's territory grows as
  a rounded bubble instead of a thin line/arm.
- **Resource pull** — unclaimed, non-exhausted deposits within 4 grid cells of the candidate each
  pull it toward them: `worth = min(baseValue, 8) × (0.45 + 0.55·concentration)`, reduced to 45 %
  if the nation's era cannot use that resource yet, with distance decay `1 / (1 + 0.55·distance)`.
  Richer and more usable deposits therefore bend the frontier toward them, inland or otherwise.
- **Land appeal** — a minor term `0.28 × (cropBase + pastureBase)`; **fishing is excluded** (and
  coasts and riverbanks get no settler discount), so nations no longer creep in one-cell ribbons
  along waterways.
- A small random jitter (0–0.18) varies the frontier from year to year.

The final value is `(compact × (1 + 0.30·min(pull, 6)) + 0.20·landAppeal + jitter) / cost`, where `cost` is
set by the land itself: grassland and savanna 0.70, temperate forest 0.78, boreal forest 0.88,
rainforest 1.05, desert 1.45, tundra 1.55 and alpine highlands 2.20. Claimed cells are coloured on
the Political layer. Nations cannot walk through each other's land without war.**Civ V-style city founding and absorbed towns.** Population, not technology, sets city capacity:
`capacity = 2 + population / 500 + government bonus`, so every extra 500 people allow another
city. A nation must wait only `1 / (drive × tech × government)` years since its last founding
(about a year for a typical people), the treasury must pay for the expedition, and there must be a
valid site. The founding cost depends on the **expected population** of the new city (its settler
group), **how many people the city is allowed to hold** (its housing capacity from health,
administration and farms, or food-supported population), the **research the nation has conducted**
(`1 + 0.006 × technologies known`), the **age** (`1 + 0.30 × era²` — 1× in the Stone Age, 3.7× in
the Classical Age, 25.3× in the Industrial Age, 31× in the Electric Age and 51.7× in the Orbital
Age) and the number of existing cities:
`(50 + 4·expectedPopulation + 0.30·allowedPopulation) × 1.22^(cities−1) × (1 + 0.30·era²) × (1 + 0.006·technologies)`.
A small Stone Age settlement is cheap; a large, research-heavy modern city is very expensive. Site
selection follows Civilization V's logic:
- **Border placement** — a new city must be founded on the nation's border: an unowned,
  habitable, food-bearing frontier cell adjacent (8-neighbour) to territory the nation already
  holds, so the new city's border immediately touches the existing realm. It is never dropped in
  the middle of nowhere.
- **Spacing** — a new city must be at least **2 grid cells** from another city of its own nation
  (so territories can touch while centres stay apart) and at least **3 grid cells** from a foreign
  city.
- **Bubble growth** — sites are chosen around the *whole* border rather than only the side
  farthest from the capital. A border site that fills a bay (2–3 owned neighbours) is preferred
  over a lone tip (1 owned neighbour), and sectors with many own cities already near them are
  penalised. In addition, the realm's city centroid is computed each time: a candidate lying in
  the same angular direction from the centroid as existing cities is penalised by
  `24 × Σ exp(−(Δangle / 0.62)²)`, and one farther from the centroid than
  `max(2.8°, mean city radius + 2.2°)` is penalised by `5 × excess degrees`. This keeps new
  border-touching cities from stacking into a line or stretching into a thin arm, so cities and
  territory spread outward as a rounded bubble. (Seafaring colonies are exempt so overseas
  settlement remains possible.)
- **Site score (weather & river first, no random placement)** — within that border, workable
  rings 1–3 around the candidate are scored for food (`landFood`), live **growing weather**
  (`cityGrowingWeather`: a mild temperature band around 22 °C with frost/heat falloff, moist/fertile
  soil, river water and biome suitability), and production (forest, hills, mountain), plus nearby
  resource deposits within 3 cells (richer, more concentrated deposits are worth more), coastal
  access and hills, with penalties for overlapping the workable land of existing cities and a small
  outward bonus for settling the frontier. **River water dominates suitability:** a river on the
  site gives the strongest pull, and if no frontier site is on/next to a river the score keeps
  pulling toward the candidate closest to one (river-distance pull up to 6 cells). The highest
  scoring site wins deterministically — there is no random jitter.
**Seafaring and overseas colonies.** Once a nation has **water transport / shipping** (any
shipping level, 1–6) its city-founding search also looks for coastal colony sites: unowned,
habitable, food-bearing **coastal** cells (adjacent to ocean) that satisfy the same city spacing
rules and lie within the nation's **colony range** by great-circle distance from at least one of
its coastal cities or its port:

| Shipping level | Technology | Colony range |
|---|---|---|
| 1 | River Barges | 12° (nearby coasts across water) |
| 2 | Maritime Trade | 24° |
| 3 | Compass Routing | 48° (open-sea, other continents) |
| 4 | Dry Docks | 80° |
| 5 | Sextants | 115° |
| 6 | Steam Engines | 180° (global) |

A sea colony has **no border-touching requirement**: it may be founded on another continent, far
from its nearest settlement and away from the nation's main boundary. It claims its own coastal
cell on founding and then expands its own bubble normally. When both border and sea sites are
available, seafaring nations compare them by the same growing-weather/river/food score (with a
coastal bonus and extra preference for a different landmass) and pick the higher-scoring site
deterministically instead of rolling a random sea chance; if only one kind of site exists, that
kind is used.

Settlers are not created from nothing: the mother city (the largest city) must hold at least
`settlers + 260` people (settlers ≈ 85–190 depending on fertility and hard work), and that
founding group is deducted and becomes the population of the new town. The founding budget stops
growing at the interval while waiting for a mother city with people to spare or the gold; if no
legal border or sea site is available the search retries after 30 days, and the budget resets
after a founding.

**Taxation: from a people to a state.** A nation with a single city is not yet managed. It has no
taxes, no treasury and no maintenance: nothing is owed for the city or its soldiers, no public
buildings are put up, and mined gold and trade bring the state nothing. Warriors arm themselves,
villagers clear farmland without gold, and the settlers of the **second city** set out without gold
too. Holding two cities lets scholars research **Taxation** (8 RP), the first technology of
Trade & Economy; Barter and everything after it in that discipline follow from it. From then on the
nation has taxes, a treasury that starts empty, and all the costs below. Until it knows Taxation a
nation cannot found a third city. If a nation that knows Taxation falls back to one city, taxes,
upkeep and treasury rest until it holds two again. In saves from before this rule, nations with two
or more cities know Taxation already.

**City maintenance and infrastructure.** Once a nation has a treasury, every city costs gold every day, paid out of the
nation's treasury. Each city's base upkeep is
`24 × (1 + 0.04 × (cities − 1)) × (1 + 0.04 × era²) + 0.015 × cityGDP/365.2425` gold/day. The
fixed overhead rises with the **number of cities** the nation runs (more cities means higher
maintenance for every city) and with the **era** (modern infrastructure costs far more than a
Stone Age settlement, up to ~7.8× in the Information Age), plus a small 1.5 % share of the city's
own daily GDP. Because the overhead is fixed, a **new small city costs more to maintain than it
brings in taxes and production**; its maintenance stays high while its tax base is tiny, and only
once its population and production grow enough to pay taxes and cover its upkeep does it stop
being a drain on the treasury.

On top of that, each city builds and maintains **public facilities paid from the national
treasury**. Every facility has a one-off capital cost (deducted from the treasury when the project
starts; a city starts at most one project per 0.75 simulated days, or closes one excess facility
per day) and a daily upkeep paid before policy spending. Upkeep for a settlement scales with its
population and era: `unit = (0.8 + 0.18 × population^0.65) × (1 + 0.015 × era)` gold/day, weighted
by facility type (footpath 0.70, road level 0.90, water level 0.85, power level 1.10, defences
level 0.80, school 1.00, college 1.20, university 1.70, hospital 1.15, park 0.60, bank 0.70, civic
building 0.90, dock level 0.80).

- **Footpaths** — Trails: level 1 (all settlements). **Roads** — Road Networks (1) through Maglev
  Networks (5), built up to a settlement-size cap (`1 + (cityLevel − 1)/2`, max 5) and only in
  towns/cities, not villages.
- **Water supply** — Aqueducts (1), Public Health (2), Reinforced Concrete (3).
- **Electrical grid** — Coal Power (1), Power Grids (2), Nuclear Fission (3), Solar Power (4),
  Fusion Power (5). Both water and power levels are capped by settlement size.
- **Defences** — Mudbrick Walls (1), Stone Masonry (2, Stone Walls), Castles (3), Star Forts (4),
  Reinforced Concrete (5). Each built wall tier adds `+120` city defense strength and slows a siege
  by `+0.85` pressure steps, so walled cities hold out longer before falling.
- **Schools / colleges / universities** — built as above (education funding ratio controls demand).
- **Hospitals** — from era 4 (Early Medieval): base
  `round(population / max(450, 1600 / (1 + 0.20·era + 0.10·min(health tech bonus, 2.5)))) × health funding`.
- **Parks** (population ≥ 600), **banks** (era ≥ 2, towns/cities), **civic buildings/town halls**
  (every settlement, scaling with population) and **docks** (settlements beside sea/river; village
  jetty for ≥140 people, town landing, city docks up to level 5 capped by size).
- **Places that draw people** (`CityVenues.swift`): burial mounds and graveyards, longhouses and
  concert halls, wells and fountains, monuments, wrestling rings, amphitheatres and stadiums, inns and
  hotels, baths and pools, libraries, theatres, gardens, clock towers, fire stations, museums, zoos,
  racecourses, fairgrounds and exhibition halls. Each needs an age and a number of people, costs 260
  days of its own keep to build and has upkeep `weight × 0.11 · population^0.85 × (1 + 0.015·era)`.
  Together they give the city an **attraction** of 0–100: more migration towards it, up to +10
  happiness, up to +6 % city GDP from visitors and a few settlers from the country round about.
  A city spends at most 8–32 % of its own taxes on them (20 % at the usual culture budget) and no
  more than three fifths of what its other bills leave; what is left of that share is laid by, and when it
  covers the price the city builds the one with the best draw for its keep that fits. It lets places wear down while upkeep goes unpaid, and gives up the least useful
  one when it stays over its means for a year and a half. Before taxation the people build and keep
  them by their own work, which costs a little output. All of them stand in the 3D city in the
  style of the age, with building sites, visitors, players and spectators, and the city window lists
  what each brings and costs.
- **Construction priority:** paths → water → schools → civic → roads → hospitals → power →
  defences → docks → parks → banks → colleges → universities. A city waits for its construction
  cooldown and only starts a project if the treasury can pay its capital cost.
- **Unpaid upkeep and hoarding:** payments are limited by the treasury (no free deficit). City
  maintenance is paid first, then facility upkeep, then policy spending, then new construction from
  whatever surplus remains. If facility upkeep cannot be fully paid, facility services are scaled
  down immediately, disrepair builds up and facilities close one by one. A government that keeps
  education/health policy low while hoarding gold ends up with fewer schools, colleges,
  universities and hospitals — slower literacy/research, lower quality of life and shorter life
  expectancy.
- **What built facilities provide:**
  - **Education coverage** (schools, colleges, universities) → literacy, research and part of
    quality of life.
  - **Hospitals & clean water** → health coverage: lowers city death rates (`death × max(0.55,
    1 − 0.32·healthCoverage)`) and adds up to `+8` years for hospitals and `+5` for water to life
    expectancy; power adds `+2`; neglect of facilities subtracts up to `−2.5`.
  - **Quality of life** (weighted water/power/hospital/education/park/civic/bank coverage, scaled
    by upkeep funding) feeds happiness: `clamp((quality − 0.40) × 20, −10, +10)`.
  - **Productivity** (roads, power, water, docks, banks, civic) gives a modest city-GDP multiplier
    up to `×1.35`.

**Government spending by era.** The state also pays daily expenses out of the treasury that mirror
what real governments had to fund in each age, all as shares of daily GDP (`GDP/365.2425`) so
they grow with the economy and become more modern with the era:
- **Standing army & defence:** every nation keeps its own standing army of professional soldiers
  (`max(2, population × (1.2% + 0.22% × era + 0.15% × strength + 0.0006% × technologies))`).
  The daily cost per soldier rises with **era and research level**:
  `0.18 + 0.09 × era + 0.05 × min(military tech bonus, 6) + 0.0008 × technologies` gold/day,
  multiplied by the government's military multiplier and by **1.5 while at war**. It is an average:
  a knight or tank crew costs about twice as much a day as a spearman. The army count and its total
  gold/day are shown in the nation sheet's Military tile and budget; soldiers also contribute to
  city defense.
- **Units, weapons and armour:** the army is made of the **fixed unit types of its era** (e.g.
  Legionaries, Auxiliary Archers, Cavalry and Siege Engineers in the Classical Age). A soldier joins
  only when the state has **bought the whole kit** of the unit: weapons, helmet and armour, a war
  horse for riders, a share of the gun or tank for crews. A kit costs 60–520 days of that soldier's
  upkeep; the nation sheet lists every part and its price. Order of payment: soldiers' pay and
  upkeep right after city and facility upkeep, then purchases alongside the other policies. Ships and
  aircraft are bought from the same budget. About 4 % of the soldiers retire a year and, with the
  fallen, have to be replaced at full price. When a new era brings new arms, units keep their old
  weapons until they are re-equipped at 60 % of a kit. Unpaid soldiers leave within months. An army
  that is small, outdated or unpaid lowers the nation's military strength (to as little as 41 %),
  a large modern one raises it by up to 25 %.
- **Administration & courts:** `0.20% + 0.05% × era + 0.03% × cities`.
- **Education & schools:** `0.04% + 0.07% × era + 0.40% × literacy`.
- **Health & sanitation:** `0.03% + 0.06% × era + 0.10% × min(health tech bonus, 2.5)`.
- **Religion, culture & arts:** `0.15% + 0.02% × era` (×1.2 for theocracies).
- **Law & order:** `0.02% + 0.004% × era² + 0.03% × cities`.
- **Poor relief & welfare:** from the Enlightenment (era 8) onward,
  `0.12% × (era − 7) × (0.6 + 0.4 × literacy)`.
- **Science & research:** `0.02% + 0.03% × era`.

So Stone Age states spend mainly on defence, their rulers/courts and religion; medieval and early
modern states add education and health; industrial and modern states carry large
education, health-care, law-enforcement, welfare and science budgets. Warfare raises military
spending by 50 %.

**AI-directed policy spending and its links.** For AI-led nations the ruler chooses each
government spending share in `"spending"` (percent of GDP per day, 0–25 % each):
`military`, `administration`, `education`, `health`, `culture`, `law_order`, `welfare`, `science`.
The planned expense is `dailyGDP × share`, but only what the treasury can actually pay is spent
(city maintenance and facility upkeep take priority, so policies may be partially underfunded when
the treasury is empty; deficits are not free). Missing categories receive the AI's need-based balancing proposal
(literacy gap → more education; life expectancy lagging the era → more health; war → more
military; high crime → more law & order; low happiness → more culture and welfare; research
behind → more science). Spending policy is linked to real outcomes:
- **Education → schools, colleges, universities & literacy:** facility demand is multiplied by the
  education funding ratio; more spending builds and maintains more schools/colleges/universities
  and raises literacy, while starving it closes excess institutions.
- **Health / medication → hospitals, life expectancy, deaths & happiness:** health funding controls
  how many hospitals cities want and multiplies the mortality factor
  (`clamp(1.25 − 0.25 × healthFunding, 0.70, 1.20)` beside medical research), raises life expectancy
  (`24 + 3.2·era + 0.9·min(20, 1.5·medicalKnowledge) + healthSpendLift + foodLift + hospital/water/power
  facility lifts − neglect penalty`, clamped 20–96 years) and adds happiness
  (`+clamp((healthFunding − 1)·10, −5, +12)`), with unpaid policy payments reducing the effect.
- **Law & order → crime & stability:** crime is multiplied by
  `clamp(1.30 − 0.30 × min(lawFunding, 2.5), 0.50, 1.30)`; stability rises with law and
  administration funding.
- **Culture, welfare, health → happiness:** happiness target adds
  `(cultureFunding − 1)·7`, `(welfareFunding − 1)·6`, `(healthFunding − 1)·10` and a small
  life-expectancy lift; welfare and law also lift stability.
- **Science → research:** research output is multiplied by
  `clamp(0.75 + 0.25 × scienceFunding, 0.75, 1.75)`.
- **Administration → tax collection & stability:** tax revenue is multiplied by
  `clamp(0.80 + 0.20 × adminFunding, 0.80, 1.20)`.
- **Military → standing army & defense:** the military budget sets the army it can keep
  (`90 % of the budget / (soldier cost × government × war factor)`, at most 12 % of the people, 16 %
  in war); what upkeep leaves over buys kits, new weapons, ships and aircraft, so an army grows and
  modernises over years rather than at once.

Non-AI nations fall back to the era baseline rates below. The nation sheet shows the chosen
percentage beside each expense line and adds a **Life expectancy** tile.

**Government budget.** The nation sheet shows a **Government Budget** panel in gold per day:
- **Income** — taxes on GDP (cities and realm production), gold mining, net resource trade and
  net manufactured-goods trade.
- **Expenses** — city maintenance, footpaths, roads & transport, water supply, power plants &
  grid, city walls & defences, school/college/university upkeep, hospital upkeep, park/bank/civic
  building/dock upkeep, military & defence, administration & courts, education & schools, health
  & sanitation, religion/culture & arts, law & order, poor relief & welfare (when active), science
  & research and public works/facility construction.
- **Net balance → Treasury** — income minus actually paid expenses is added to the treasury every
  step (the treasury cannot fall below zero); one-off costs such as farm building, facility
  construction and new city expeditions are paid from the treasury.

Clicking a city on the globe opens its city map and details column, which now shows a **Taxes &
City Expenses** panel immediately: taxes generated by that city's GDP, city maintenance,
footpaths, roads & transport, water supply, power plants & grid, defences, school/college/
university/hospital/park/bank/civic/dock upkeep, and the city balance (gold per day). The city sheet (when opened) has the same **City Finances** panel.
For a nation without a treasury both panels say what it still needs instead.
The nation sheet's Treasury tile also shows tax rate and total daily upkeep (`upkeep X/day`).

**Absorption is deliberately rare.** A nation's urban reach is
`1.15° + 0.20°·era + 0.10°·min(administration + expansion bonuses, 10)` (about 1.2° in the
Stone Age, ~2° in the Classical Age, ~3.3° in the Electric Age, ~3.9° in the Information Age,
capped at 4.2°). A town can only be **absorbed** when it has existed for at least **200 years**
and another city of the same nation is at least **100× more populous** and lies within that
reach: then its people move into the larger city (which grows larger on the map), the city
records the absorbed town's name and gains housing capacity for its district
(`min(420, max(60, 0.9 × town population))`), and the town disappears as a separate marker.
Because most towns are far closer in size than 100:1 (and must survive 200 years first), almost
all new cities stay as separate settlements and grow their own territory around themselves. The
city sheet lists the absorbed towns
("Absorbed 5 neighbouring towns as the city grew — New Pataliputra · Lower Cusco · …"), and
Markdown saves include them.

**Trade, war, capture and peace.** Nations prefer to trade rather than fight. A **trade link**
between two living nations at peace grows each year in strength toward 100 %, lifting both
nations' GDP (up to +7 % per full link, at most 2.5 links' worth) and happiness (+2.5 per full
link, at most 2). Links form in three ways:

- **Shared land border** — every peaceful border pair grows a link (faster for cooperative peoples
  and longer borders).
- **Overland travel to other places** — any two nations whose capitals lie on the **same
  landmass** trade overland even if they share no border (people travel across the land to trade).
  The link starts at 8 % and grows at `(0.32 + 0.85·cooperation) × 1 / (1 + distance°/90)`,
  where distance is between the capitals, so closer neighbours trade faster; most same-landmass
  pairs end up trading.
- **Sea routes** — if water lies between two nations (different landmasses), no land link forms;
  they only trade when both have **shipping** (see *Sea routes* above) and the crossing between
  their ports fits the lower of their shipping levels.

A trade link is broken when war breaks out and rebuilds during peace; an overland link ends if the
two are no longer on the same landmass (and have no sea route), and a sea link ends if it falls
outside shipping range or either nation loses its port. The nation sheet marks links beyond a
shared border with a `LAND ROUTE` or `SEA ROUTE` chip.

**Sea routes.** Trade links also form across water. A nation **has shipping** once it knows any
tier of a shipping milestone technology; its **shipping level** is the highest milestone reached:

| Level | Technology (base; any tier) | Era | Sea routes it can take | Max route range |
|---|---|---|---|---|
| 1 | River Barges | Bronze Age | coastal sea routes | 24° |
| 2 | Maritime Trade | Classical Age | regional sea routes | 48° |
| 3 | Compass Routing | High Medieval | open-sea routes | 80° |
| 4 | Dry Docks | Renaissance | oceanic sea routes | 115° |
| 5 | Sextants | Age of Sail | long ocean routes | 150° |
| 6 | Steam Engines | Enlightenment | global sea routes | 180° |

Every living nation's **port** is the owned land cell next to the ocean that lies nearest its
capital (none if it is landlocked). Two coastal nations at peace with no shared land border form
a **sea route** trade link when both have shipping and the great-circle distance between their
ports is no more than the sea-route range of the **lower** of their two levels — so a River Barges
coast can only reach nearby coasts, while Maritime Trade and later levels cross wider seas, and a
route needs both partners to have the reach for it. The route starts at 2 % strength and grows
each year at `(0.30 + 0.85·cooperation) × min(1.6, 0.75 + 0.10·level) × distance factor`, where the
distance factor falls from 1.25 for a short crossing to 0.50 at the edge of the range. Sea links
count exactly like land links for GDP, happiness and the resource-trade network (so resources
can be exported and imported overseas along them), are pruned if a nation falls, war breaks out,
the two gain a land border (it becomes a land link), or either side loses its port or the route
falls outside its range. Clicking a nation shows its **Trade & Shipping** section: shipping level
and route kind, maximum range, port coordinates and number of sea routes, and each trade partner
carries a `SEA ROUTE` chip when the link is a sea route. **War is the last resort, but it
happens.** Any two living nations in contact (a shared land border, the same landmass with a trade
link or capitals within 25°, or a sea trade link within 60°) roll for war each day at
`0.00050 × (0.08 + 4.2·aggression²) × (0.60 + 1.3·confidence) × contact factor × resource dispute × trade factor × size factor`, where `size factor = min(1, 0.20 + min(population A, population B)/1200)` so tiny peoples are rarely attacked,
where the contact factor grows with shared border length (up to ×1.8) or falls with capital
distance for non-border neighbours, `resource dispute = 1 + min(0.8, 0.12 × resource deposits
lying next to the other nation's border)`, and `trade factor = (1 − 0.70·trade strength)`, raised
×1.25 when trade is weak or absent (under 25 % link). So strong trade makes war unlikely but not
impossible, while failed trade, disputed borders and resource-rich frontiers push nations toward
attacking. Aggression now weighs much more heavily (quadratic, from ×0.46 at 30 % aggression to
×2.77 at 80 %): peaceful rulers rarely fight, while aggressive, confident rulers are most likely to. Automatic background wars now also
occur for AI-controlled nations. A nation fights at most two wars at once and must keep 120 days
of peace after a previous war. Each war has a front line — the middle of the shared
border, shown on the globe as a pulsing **crossed-swords marker** — and standing armies: people
still fighting on each side (`max(2, population × (0.04 + 0.03·strength))` at full strength).
Fighting is slow: each side accumulates pressure at `0.018 + 0.040·advantage + 0.005·military
technology` per day (roughly one region every 12–50 days of campaigning); each completed pressure
step takes one frontier region from the defender, or advances a siege if the only frontier target
is a city. **Home-terrain familiarity:** a side whose capital city area sits on the same kind of
land as the battlefield — forest, plains, desert, tundra or alpine highlands; forest includes
boreal, temperate and rainforest, plains include grassland and savanna — is used to that ground
and fights there with a **+22 % battle advantage** (its effective fighting strength is multiplied
by 1.22 for battle advantage, casualties and who is winning). On any other ground, such as a
forest people fighting on open plains, it gets no advantage; if both capitals match the
battlefield, both get the bonus. The battlefield is the war's front cell, recomputed each step as
the front moves. A city on the front is not stormed at once: it holds out for `1.6 + 0.45·(level−1)`
pressure steps of siege (weeks to months) and shows `UNDER SIEGE` on its sheet while it is being
reduced; only then does the city and its cell change hands. Every day of fighting kills soldiers
on both sides (faster for the side losing ground; about 0.1–0.4 % of the troops a day, with new
recruits slowly refilling the ranks): **the fallen are subtracted from the population** of the
realm they died for, spread across its cities, and accumulated as each side's battle deaths.
Wars wind down into peace after at least 30 days (daily peace chance 0.9 %, rising to 5 % after
180 days and 30 % after 300 days). Clicking the crossed swords opens the **war sheet**, which begins with **Why they fought** —
a brief reason recorded when the war began (a resource dispute over frontier deposits, a crowded
shared border or land claims, failing or absent trade, or ambition and old rivalries, plus who
attacked and whether they were confident of victory); the same reason appears under each active war
in the nation sheet. It then shows who is
winning and by how much (judged from current military strength, home-terrain advantage on the
battlefield, and regions and cities taken), the battlefield land type, each side's **home terrain**
(its capital city area) and whether that gives it the familiar-ground bonus, how many people are
still fighting on each side, how many have fallen, each side's military technology (number of
Military-category advances, their latest era and cumulative military bonus), each side's ships and
aircraft with those lost so far, military strength and conquests.
**Navy and Air Force.** The Navy (needs a coast) advances with *Maritime Trade* (war galleys),
*Compass Routing* (fighting cogs), *Ship of the Line*, *Bessemer Converters* (ironclads), *Alloy
Steels* (battleships), *Mechanized Divisions* (destroyers and carriers), *Precision Strikes*
(missile ships) and *Orbital Defense* (fusion fleet); the Air Force with *Automobiles* + *Alloy
Steels* (biplanes, then monoplanes at the third tier of both), *Jet Aviation*, *Precision Strikes*
(stealth fighters and drones) and *Orbital Defense* (spaceplanes). 10–16 % of the standing army
serves at sea and 8–14 % in the air; that sets how many hulls and airframes a nation can man. A full
navy takes 8–12 years to build and a full air force 6, faster in war and only as fast as the
military budget can buy them; hulls and airframes wear out in about thirty years, and a new generation starts with about a third of the old numbers. In war the two fleets
(where the front is near a coast) and the two air forces wear each other down; whoever rules the
sky gains up to +25 % strength as attacker or +35 % as defender, and whoever rules the sea +18 % or
+28 %, so both weigh most for a nation defending itself.
**Battlefield view.** The battle window simulates both armies unit by unit at 30–60 steps a second,
apart from the world simulation: the war decides who fights, with what arms, how strongly and who
wins, and the battlefield shows it. Troop types follow the nation's real mix of infantry, missile troops,
cavalry, artillery and armour and its era; formations advance, shoot, charge, brace and break ranks to
fight. Everyone who fights is on the field when the battle begins; no soldier, gun, ship or aircraft is added
later, and the window shows how many are left of how many. 
**Generalship** (`BattlePlan.swift`). Both armies stand in order for a few seconds before they set off, and how they stand
depends on the intelligence of the nation's leader. Below 40 there is no plan: units stand anywhere and set off one by one. From 40
there is a plain line with the archers behind it. From 56 a proper battle line: infantry of different kinds taking turns in the centre, archers behind,
horse on both wings, guns spread over the higher ground and a reserve. From 72 the leader picks a manoeuvre for the troops at
hand and the enemy opposite: *Stand and shoot*, *Hammer and anvil*, *Oblique order*, *Encirclement*, and with armour *Breakthrough* or
*Pincers*. Position counts: shields and breastplates are no help against a blow from the side or from behind, riflemen cannot aim through comrades of
another unit, and an army with a poor leader loses heart sooner. At equal strength the cleverer leader wins most battles, not
all. The window shows each side's leader, their intelligence and the plan. `--battle-shot era=5 duel=5` fights leaders
of all four kinds against each other.

**By day.** Before the Electric Age nobody fights at night. When it is dark at the front, or the day is nearly over, the battle is
fought on the next morning, and its light does not fail before it is over; in the polar night it is fought at noon. From the Electric Age on battles are
fought at any hour. `--leader-check [copy of a saved world]` tests the hours and the leaders.

Few fight to the last: units that bleed lose people
one by one, and an army worn down far enough against a stronger enemy breaks as a whole. Some throw their weapons
away and run for their own rear, others raise their hands and go down on their knees, crews leave their guns and
vehicles standing and riders dismount; those with the enemy upon them, or under modern fire, surrender more often. People who run
can still be cut down or caught, but nobody harms those who have surrendered. The battle is over as soon as one side has nobody left who still
fights, though the war may go on: the window says who won and how many fell, ran away and surrendered on each side,
the victors cheer, stand guard over the prisoners, and free their own who had been taken. A few seconds later a **Battle ended** panel shows the winner, their leader and plan, and for both sides how many took the field, fell, ran away, surrendered and are left standing. **Go back** (or Return) closes the battlefield and returns to the globe; **Stay on the battlefield** puts the panel away and leaves a Go back button at the top. While the game is paused or runs at any other speed, a **Start** button at the bottom of the battlefield sets it going at 1×. When the war itself ends first, the losing army gives up within moments. Leaving the window and coming back within 30 days of game time shows the same battle with its
dead; after that, or when another war was watched in between, a new one is fought. Guns, bombs and missiles leave craters, smoke and wrecks.
Fleets fight offshore when the front is near the sea and aircraft duel, bomb and strafe above it.
Land, sea, trees, light, shadows, clouds, fog, wet or snowy ground and wind are those of the front
line, drawn by the same renderer as the cities and refreshed with the simulation. The camera has a
lens: what it looks at is sharp, and the land before and behind goes soft; dust and powder smoke hang
over the field, turf is worn to mud, and uniforms, arms and vehicles are dirty, chipped and used. When the war
ends the winners cheer and the losers leave the field. When a city is captured, it changes owner, loses
part of its population and keeps a `founderShare` for its original inhabitants that decays over
time as the conqueror's settlers and assimilation take over. **Research inheritance:** each city
captured transfers one technology the defeated nation knows and the capturing nation still lacks
(the defeated nation never loses its research). A technology whose prerequisites the capturer
already knows takes effect immediately; otherwise it is granted pending and activates once its
prerequisites are complete. The inherited technology is shown in the city's Conquest History.
A nation that loses its last city collapses and its remaining lands pass to the conqueror.
**Foreign-rule unrest and revolts:** a city whose founder was another nation keeps a latent old
nation; in an overextended empire (many cities, sprawling territory, far from the capital) with
low stability/happiness and few administration/law controls, its foreign-origin quarters build
`unrest` (0–1, shown in the city's Conquest History and city map). When unrest passes a low
threshold a small daily chance (about 1–2 % per year per city at high unrest) lets the city
**flip back to its old nation**: the city and a small ring of neighbouring non-city land are
transferred, the old owner keeps the rest (or collapses if it was its last city), and if the old
nation had previously collapsed it is **revived** with this city as its new capital. The city
records the revolt year and restored nation in its history. Captured cities can be retaken in later
wars.**GDP, happiness and government.** **GDP is gross domestic production per year** — the total
value of everything produced annually: city output (population, hard work, intelligence,
creativity, Economy technologies, government, happiness, peace, trade links and resource bonus)
plus the yearly value of all mining, farming, fishing and manufactured goods. City GDP is each
city's annual contribution and national GDP is their sum plus resource and manufacturing
production; **GDP per person is GDP / total population**. Taxes flow into the treasury daily at
`(annual GDP / 365.2425) × tax rate`, the treasury funds city maintenance, facility upkeep and
construction (schools, colleges, universities, hospitals, roads, footpaths, water, power, docks,
defences, parks, banks and civic buildings), policy spending, armies, expansion, farms and city
founding, and it also receives every unit of mined gold (and net trade earnings). Payments are
limited by the available treasury; unpaid upkeep closes facilities.
Happiness is a target toward which each nation relaxes, driven by food security, war weariness,
taxation, government, attributes, stability and recent conquests; stability is driven by
government, discipline, cooperation, wars and city count. Happiness and stability both feed
military morale, research and growth.

**Political layer and city markers.** The Political layer samples a 256 × 128 RGBA ownership
texture in the globe shader: owned cells tint the terrain with the owner's colour while keeping
biome shading, and rim cells are outlined with a slim border that is also self-lit on the night
side; close up, the colour wash is lighter so the terrain stays readable between the towns. City
markers are camera-facing billboards tinted in the owner's colour (dome for capitals, temple for
large cities, houses for towns) drawn through clouds with depth testing against the globe; they
pulse when selected and are hit-tested in screen space so a click opens the city. Markers keep a
steady screen size at every zoom level (their world size scales with camera distance), so zoomed
in to town scale the capital dome and the house markers of nearby towns sit side by side without
swamping the map, and each is individually clickable.
Each active war adds a pulsing **crossed-swords** billboard (its own steel and gold colours with
a red halo) at the middle of the front line, drawn over the cities and hit-tested first, opening
the war sheet.
In the other layers a subtle territorial tint is still drawn so expansion remains visible while
watching the weather.

**Session resume.** At 15-second intervals, after pinned-place or resource changes, and on window
close/quit, WorldSim writes `~/Library/Application Support/WorldSim/session.plist` (binary
property list). It stores:

- world seed and display name, the seed input field, and the land percentage;
- gases, speed selection, Day/s state, Year/s state, pause state, display layer, right
  panel tab and the selected nation;
- pinned places, map resources for every seeded world, and the currently selected coordinates;
- camera yaw, pitch, zoom distance and their targets;
- a full simulation snapshot: simulated clock, RNG state, storms (position, radius, intensity,
  age, lifetime, phase) and every dynamic grid field (temperature, humidity, cloud, rain, soil
  moisture, instability);
- a complete civilisation snapshot: nations (name, colour, government, attributes, researched
  technologies, invested progress, current project, bonuses, treasury, GDP, happiness, stability,
  food, population, territory, expansion budget, era, flags), cities (name, owner, founder,
  position, population, GDP, buildings, founder share, capture count), wars (attackers,
  defenders, start day, cells and cities taken by each side), the finished-war history
  (`CivWarRecord`: who fought, cause, winner, gains and losses, deaths, collapse and end reason),
  the 256 × 128 ownership map and the civil elapsed-days clock;
- the **Dialogs** tab history: every AI-to-AI conversation (`AIDialog`, with its lines, models and
  outcome) and every internal AI decision record (`AIDecisionRecord`, including what was decided,
  the reason, the full request and raw reply);
- the **War Like** tab history: every near-war crisis record (`NearWarRecord` — aggressor, target,
  year, cause, threat, target ruler's reply and model, outcome and whether it was defused).

On launch the window frame is restored by AppKit, the world is regenerated deterministically from
its saved seed, and the snapshot is restored over it before the first frame. The clock, clouds,
storms, weather and local time therefore continue from the previous session. Deleting the
`WorldSim` folder in Application Support resets to the fresh home world.

**Save files (Markdown).** The `Save` button in the World panel opens a save dialog (default
`~/Documents/WorldSim - <World> - <Year>.md`) and writes the complete game as one Markdown file.
It is both a readable record and a loadable game:

- **Readable part** — a summary table (world, seed, clocks, speed, layer, selections, counts),
  atmosphere and climate settings, live weather and cyclone table, camera, pinned places, map
  resources for every world seed, a section per nation (status, government and its character,
  colour, founding and capital, population, GDP, treasury and tax, happiness, stability, food,
  territory, budgets, cities, era, technologies, current research with RP, crops, attributes,
  every technology bonus, the full list of known technologies and wars), a per-nation city table
  (flags, population, level, GDP, happiness, founding, founder, founder share, captures, siege
  progress, buildings), a table of all cities with coordinates and cell indices, and a wars table.
- **Machine part** — a fenced `worldsim-state` block: the complete session snapshot (the same
  structure used by the automatic session save) encoded as a binary property list, zlib-compressed
  and base64-wrapped. It contains every single field needed to restore the game: world seed and
  name, seed input, gases, speed index, Day/s and Year/s flags, pause, overlay, right-panel
  tab, selected nation, pinned places, resources for all worlds, selected coordinates, camera
  snapshot, the full weather simulation snapshot (clock, RNG, cyclones and every grid field), the
  full civilisation snapshot (elapsed days, RNG, every nation, every city, every war, the war
  history and the 256 × 128 ownership map), and the Dialogs and War Like history (AI
  conversations, internal decisions with requests/replies, and near-war crisis records).

`Load` opens a file picker, reads the `worldsim-state` block, regenerates the saved world from its
seed (including its rivers) and restores the snapshot over it, so a saved game resumes exactly
where it was written — even if it belongs to another world or another nation than the current
session. Files that are not WorldSim saves (no valid state block) are rejected with a status
message under the World panel; the last save/load result is also shown there for a few seconds.

## AI nations (Ollama)

The **AI** tab in the lower-right panel connects the simulation to an LLM through Ollama.

- **Engine toggles** — three on/off toggle buttons: **AI Ollama** (Ollama Cloud at
  `https://ollama.com` or any custom Ollama server), **Ollama Local** (defaults to
  `http://localhost:11434`, no API key needed; start it with `ollama serve` and
  `ollama pull <model>`; only on-device models are shown — Ollama cloud stubs reported by
  `/api/tags` are filtered out), and **MLX** (defaults to `http://127.0.0.1:19500` for oMLX; use
  `http://127.0.0.1:8080` for `mlx_lm.server`; an MLX OpenAI-compatible server using `/v1/models`
  for the model list and `/v1/chat/completions` for decisions; only `llm`/`vlm`/chat models are
  listed, and if the server requires an API key — as oMLX does — enter it in the API key field;
  MLX keys are stored in a separate Keychain account from the Ollama Cloud key). **Only one
  engine can be on at a time:** turning one on automatically turns the other two off; clicking the
  active toggle turns AI off (WorldSim's own automatic rules then decide). The **MODEL — ALL
  ENGINES** dropdown at the top of the AI tab is one combined list of every chat model from
  **Ollama Cloud**, **Ollama Local** and **oMLX**, grouped under those three headings; picking a
  model also switches the active engine to that model's engine (the toggles follow it). Each
  engine has its own URL and Keychain key (Ollama Cloud: `ollama-api-key`; oMLX: `mlx-api-key`),
  and the manual model field can still add a model name not listed. Each nation's own model
  dropdown (Nation Models list and nation sheet header) offers the same combined list, tagged by
  engine; if a nation has no model selected it falls back to the default model and engine chosen
  in the AI tab.
- **Combined model dropdown at the top** — fetches three lists in parallel with a refresh button:
  Ollama Cloud (`/api/tags` on the cloud/custom URL with its Keychain key), Ollama Local
  (`/api/tags` on `localhost:11434`, on-device models only, cloud stubs filtered out) and oMLX
  (`/v1/models` on `127.0.0.1:19500` with its separate Keychain key, `llm`/`vlm` chat models only).
  All models appear in one dropdown grouped under **Ollama Cloud**, **Ollama Local** and
  **oMLX**; choosing a model selects its engine automatically and that model becomes the
  **default** for nations without their own model. The server box and labels change to match the
  selected engine (Ollama Cloud Server / Ollama Local Server / oMLX Server, with the matching API
  key label). Each nation's model details dropdown selects from the same combined list and records
  the engine that serves its chosen model. The non-secret settings live in
  `~/Library/Application Support/WorldSim/ai_settings.json` (provider, server URL, default model,
  decision interval), separate from the game session, so they persist across worlds and launches.
  **The API key is never stored in the repository, the settings JSON, the session file or logs:**
  it is entered in a masked `SecureField` and stored only in the macOS **Keychain**
  (service `com.tanaazcyr.worldsim`, account `ollama-api-key`), or supplied at launch through the
  `WORLDSIM_OLLAMA_API_KEY` environment variable (which takes precedence and is not persisted).
  Older builds that wrote a plain-text `apiKey` into `ai_settings.json` are migrated automatically:
  the key is moved into the Keychain and stripped from the file on first load. The default server
  is `https://ollama.com`. Point the server field at `http://localhost:11434` to use a local Ollama
  (no key needed) and press refresh.
- **A model per nation** — the **Nation models** list in the AI panel shows every living nation
  with its own model menu (the colour dot matches the nation on the map); picking a model assigns
  it to that nation only, and the nation is asked again straight away so the new model's
  decisions can be compared. **Spread models** cycles through the server's chat-capable models
  and gives each living nation a different one. The nation sheet's header shows the same
  `AI · model` menu, and the assigned model is saved with the nation (session and Markdown
  save). A nation whose assigned model is missing from the server list falls back to the default
  model. Different nations can therefore be led by different models (all using the same key),
  each pursuing its own nation's interests; the decision log tags every entry with the model
  that made it.
- **Decision cadence (one synchronized clock)** — all nations share ONE decision schedule:
  the simulation year is taken modulo the selected interval (**Decide every 2 / 4 / 8 / 15 yr**;
  default 4) and whenever `year % interval == 0` the AI cycle fires for every living nation at
  once. Research progress, tech changes and different nation founding times never trigger
  extra or staggered calls. **Outside source vs local models:**
  - **Outside source (AI Ollama / cloud):** all living nations sharing the same engine + server +
    model are packaged into **one single batched request** (the shared rules once, then a clearly
    delimited brief for each nation; the model returns one `{"decisions":[...]}` JSON object with
    one decision per nation). Request count equals the number of distinct cloud models in use.
  - **Locally installed models (Ollama Local / oMLX):** the cycle is split into **one separate
    single-nation request per nation**, queued and sent one at a time so each prompt is small and
    local RAM use stays low. Each local call uses the full single-nation prompt (rules + that
    nation's brief + field definitions) and its reply applies only to that nation. The waiting
    dialog shows the nation currently being asked; the queue continues automatically until every
    nation in the cycle has its own call. Request count therefore rises by one per nation for
    local models, while a cloud model gets one call per cycle.
  A model whose previous batch (or local queue) is still in flight skips that cycle until the next
  one; **Ask AI now** is the only way to force an extra immediate cycle. **No AI calls happen
  between cycles:** trade-talk replies and near-war crisis replies are resolved by deterministic
  local rules instead of additional AI requests, so the waiting dialog and auto-pause appear only
  on the scheduled 2/4/8/15-year cycle (or when you press Ask AI now). A cloud model therefore
  makes exactly one request per cycle for all its nations.
  Requests run asynchronously. **Auto-pause:** while any AI request (decision batch, trade talk
  or near-war crisis) is waiting for a reply, the simulation pauses automatically and resumes only
  when the last answer has arrived (a manual pause before the request is preserved). The AI tab
  shows **Requests sent to models: N**, how many requests are currently waiting for a reply, and
  whether the simulation is paused for AI. **Waiting dialog:** while a request is in flight, a
  dialog shows the live counters — prompt **tokens sent**, **output tokens** generated so far,
  **prefill TPS** and **generation TPS**, elapsed time and the model's output-token cap — updating
  every 0.8 s for oMLX via its `/admin/api/activity` endpoint (Ollama engines show an estimated
  prompt-token count and no live output/TPS because Ollama does not expose live counters). The
  dialog closes by itself when the last reply arrives; closing it with the X, Hide or Esc hides it
  while the request continues in the background. **Cancel AI** (in the dialog and next to Ask AI
  now in the AI tab) cancels every waiting request's URLSession task immediately: cancelled replies
  are ignored (no decisions applied, no error entries or trade/crisis dialogs recorded), the
  waiting dialog closes, and the simulation returns to its previous pause state so the engine,
  model or settings can be changed right away.
- **Rules and objectives in the prompt (kept compact)** — before deciding, every nation's ruler is
  given a compact set of decision-relevant rules in the system prompt: time and decision cadence,
  population growth and deaths (food security, famine below 30 %, crowding, literacy, medical
  knowledge, war), food and farm effects, research points and how the `research` choice works,
  town founding conditions and upkeep, farm building, national and city taxes, government
  spending categories and their outcomes (payments limited by the treasury; facility construction
  and upkeep, hoarding consequences), income sources, trade links and
  talks, automatic territory growth, and the war rules (one land neighbour, one war at a time,
  2-year truce, aggression 60+/40−, fronts, sieges, battle deaths, automatic peace, collapse when
  the last city falls). It also states the nation's **objectives**: keep people fed, growing and
  content; advance knowledge and communication; allow towns and territory to grow; prefer trade
  and peace and fight only when war is clearly winnable and advantageous, seeking peace when a
  war turns against the nation. Implementation details the model cannot act on (city-site scoring
  and bubble placement formulas, colony degree ranges, the full technology tree layout, the exact
  farm-cost formula, per-line repetition of the same labels) are omitted. The user prompt then
  describes the nation compactly: year, government, era, people (population, growth, happiness,
  stability, food security, treasury, GDP, tax rate), ruler attributes, realm summary, cities
  (population/capacity, crowding, happiness, crime, city tax), life expectancy and health
  knowledge, current spending policy, a one-line budget summary, farm availability and next cost,
  education, wars, land neighbours with strength and trade relations, current research, and the
  up-to-12 cheapest available technologies with cost and effects. In a multi-nation batch the
  shared living-nations list appears **once** at the top instead of being repeated in every
  nation's block. The prompt asks for one JSON object:
  `{"research": "<available technology name>", "attack": "<neighbour name or none>", "peace": true|false, "found_city": true|false, "tax_rate": 15, "city_taxes": {"City name": 18}, "spending": {"military": 2.0, "administration": 1.0, "education": 2.0, "health": 1.5, "culture": 0.5, "law_order": 0.8, "welfare": 0.5, "science": 1.0}, "reason": "<short sentence>"}`.
  - **Taxes** — `tax_rate` sets the national rate; optional `city_taxes` maps exact city names to
    that city's own tax percentage (city rates are clamped to 2–45 %). The prompt explains that
    taxation strongly moves population: higher city taxes push people out and lower births, lower
    taxes pull immigrants in and raise births. Cities omitted from `city_taxes` are assigned the
    AI's balancing rate based on crowding and happiness, so every AI-managed city has its own
    proper tax rate after each decision.
  - **Spending** — `spending` sets the government's daily policy shares of GDP (percent, 0–25)
    for military, administration, education, health, culture, law_order, welfare and science.
    These are paid from the treasury only as far as it can pay (no free deficit); omitted
    categories get the AI's need-based proposal. Education/health shares also determine how many
    schools/colleges/universities/hospitals cities want to build and keep; low shares/hoarding
    reduce literacy, research, life expectancy and quality of life. Each category is linked to
    outcomes (schools/literacy, health/life expectancy/deaths, crime, happiness, research, tax
    collection, army size).
  - **Research** redirects the nation's current project to the chosen available technology.
  - **Attack** declares war on that land neighbour (same setup as an automatic war: standing
    armies, front line and crossed-swords marker, broken trade link); invalid targets (not a
    neighbour, already at war, truce or war limit) are reported in the log. The prompt stresses
    that aggression is the main driver of war: rulers above 60 aggression are told to readily
    attack a weaker neighbour when a dispute exists, while rulers below 40 prefer peace and trade.
  - **Near-war crises** — while AI is on, an aggressive ruler (aggression ≥ 34) periodically
    threatens a land neighbour with war over a border dispute, resource deposit, failed trade or
    expansion pressure (at most one crisis at a time, about once a year per aggressor). The
    target's reply (an argument, a deal or defiance) is chosen by deterministic local rules from
    the target's attributes, military strength and trade ties — **no extra AI request is made**,
    so the cycle stays one cloud call and never pauses the simulation between cycles. An argument
    defuses the crisis when the aggressor's aggression is low, the target is militarily strong,
    or trade ties are good; a deal creates or strengthens a trade link (or pays 15 % of the
    target's treasury in tribute if no trade route is possible); defiance usually means war
    unless the aggressor is weak or backs down. Defused crises and crises that turn into war are
    both recorded in the **War Like** tab (reply model `Automatic`).
  - **Peace** ends all of the nation's current wars immediately as a white peace.
  - **Found city** — `false` pauses town founding for that nation; `true` releases it.
  - While AI is on, automatic random border war declarations skip AI-controlled nations, so their
    wars come only from the model's decisions; the rest of the simulation (demography, food,
    expansion, city founding, battles, peace treaties after long wars) keeps running as usual.
- **Robust parsing and log** — the reply may include code fences, thinking text or extra prose;
  the first JSON object is extracted, booleans are accepted as `true/false`, `"yes"/"no"` or 1/0,
  research names are matched case-insensitively (and by containment), and attack targets by
  exact or partial nation name. Every outcome is applied and written to **Recent decisions**
  (nation, year, what changed, the model's reason), with request errors shown in coral. If a
  request fails (offline, bad key, unknown model) the simulation simply continues with its
  automatic rules and the panel shows the error.

## How the model works

The simulation runs at 30 Hz on the CPU while Metal renders at display refresh rate.

**Time and sunlight.** Day 1 starts at 15:48 UTC in early northern summer. `simSeconds` is the
simulated time since 00:00 UTC on day 1 and advances by `realDelta × speed` each tick. The subsolar
longitude is `180° − 15° × UTC_hours`, so it moves 15° westward per simulated hour; solar
declination follows the day of year. Local mean solar time at a longitude is
`UTC + longitude / 15 h` (4 minutes per degree east). Solar elevation at the selected cell is
computed from latitude, declination and hour angle, and determines the day/night label. The
temperature equilibrium is now an Earth-like energy-balance climatology:
- **Zonal annual mean** — `27 − 0.00815·latitude²` °C at sea level (~27 °C at the equator,
  ~20 °C at 29–30°, ~10 °C at 45°, ~0 °C at 60°), centred to zero area-weighted mean so the
  global mean stays exactly at the gas equilibrium temperature (14.5 °C default).
- **Elevation** — standard environmental lapse rate `6.5 °C per 1000 m` (normalized elevation 1 =
  3000 m → −19.5 °C), not the previous excessive 51 °C.
- **Seasons** — amplitude `15·(1 − exp(−(|lat|/30)^1.8))` °C (signed by hemisphere) with
  continentality: land × `(0.85 + 0.35·aridity)`, ocean × 0.42; thermal lag is 25 days over land
  and 45 days over ocean, so July/August are warmest in the north and seasons are opposite in
  the south.
- **Diurnal cycle** — peak-to-trough range `7.5 + 9.5·aridity` °C over land (about 7–9 °C humid,
  15–18 °C desert) and 1.8 °C over ocean, driven by the full daily insolation curve shifted
  3 hours after local noon (mid-afternoon maximum), so a 29°N sea-level desert reaches about
  **39–40 °C in summer afternoons** and cools to about 25 °C at night, with winter highs near
  20 °C; humidity stays around 15–30 % and precipitation is zero when no rain is falling.
- **Thermal response** — land relaxes in about 3.6 simulated hours and ocean in about 19 hours.
At Day/s a whole day passes every second, a day/night temperature swing plays out in about a
second, and a greenhouse-gas change works through the temperature field in tens of seconds. A
+1h jump moves the sun 15° and advances each surface cell one hour's worth of heating or cooling.

**Fast speeds (week, month and year per second).** The clock and the civilisation layer advance by
exactly the time asked for, whatever the speed and however long a frame took. Integrating a year of
five-minute weather substeps every second is far beyond the CPU, so above Day/s each step takes at
most two longer weather strides that together cover the whole step; storms are moved in substeps of
at most a quarter of a day, and the seasons stay in the temperature at every speed. What the globe
and the region panel show is the weather averaged over the time each picture covers. Above two days
a second day and night are merged into the daily mean light, which also keeps the globe from
flickering.

**Cloud and storm motion.** Clouds and rain are advected by the upper-level wind (2.5× the surface
wind), while heat, humidity and soil moisture mix with the surface flow. This is deliberately
physical pacing: storms drift a few degrees per day and clouds cross a region at wind speed, so
at Day/s (one day per second) cloud systems travel visibly across the globe, a storm crosses tens
of degrees during its multi-day lifetime, and a +1h jump moves clouds and storms by exactly their
hourly wind displacement. Storms are steered by the zonal wind plus a poleward beta drift;
their growth, decay, ageing and spawning rates use simulated days, so they evolve correctly under
every speed mode and jump.

**Hydrology and clouds.** Evaporation depends on temperature, wind, soil moisture, humidity
deficit and the H₂O reservoir factor. Convergence and orographic lift (wind blowing up mountain
slopes) push humidity above saturation, forming cloud; cloud water condenses into rain (or snow
when cold), depletes humidity and recharges soil moisture. Cloud cover relaxes on a ~7-hour
timescale and rain on a ~2-hour timescale, so at Day/s weather builds, rains out and clears within
seconds, and the +1h jump integrates both relaxation and advection accurately in 5-minute
substeps.

**Surface and geography.** A seeded 3D simplex-noise field, gently domain-warped, defines
continents on the sphere. Sea level is placed by percentile so each world lands in a target
ocean/land ratio. Ridged noise adds mountain belts; temperature, moisture and latitudinal climate
bands select biomes and colours. The **4096 × 2048** albedo + ocean mask (32 MB) and R16F height
field (16 MB) are uploaded to Metal textures; both are built in parallel across all cores, so a
world still generates in about the same second as before. Beyond the coarse geography, the
surface adds fine relief (ridged detail on highlands, rolling texture on lowland, mottled
forest/soil patches and rock grain at scales down to ≈ 1°) and stores that relief in the height
field, so bump shading carries crags and dunes when zoomed in; the globe mesh is 512 × 256
segments. Close up, the shader adds 3D-noise warping of the texture lookup (breaking texel steps
along coasts and rivers), finer colour/vegetation patches, a sub-texel relief bump and finer cloud
billows. The simulation grid samples the same coarse generator, so climate and gameplay are
unchanged.

**Rivers (rainfall → flow accumulation).** Rivers are computed for every new world on a
1024 × 512 routing grid (0.35° cells):

1. **Rainfall.** Each cell gets its climate wetness (the terrain moisture: wet equatorial ITCZ,
   stormy mid-latitudes, dry subtropics and moisture noise) modulated by temperature (cold air
   carries little water, `tempF = clamp((T + 12)/42, 0.10, 1)`) and by 16 % extra evaporation over
   open water. Each latitude row is then swept in the direction of its prevailing zonal wind
   (trade easterlies, mid-latitude westerlies, polar easterlies — the same bands the weather model
   uses). Air starts saturated over the upwind ocean; climbing a windward slope adds orographic
   lift (`oro = min(11·Δh, 1.6)`) and rain, and every land cell rains out carried moisture in
   proportion to altitude gain, so windward coasts and mountains are wet and leeward interiors dry
   out into rain shadows.
2. **Depression filling.** A priority-flood (min-heap ordered from every ocean cell outward) raises
   closed basins to their spill level with a small epsilon, so every land cell has a monotonically
   descending path to the sea and no water is trapped.
3. **Flow routing.** Every land cell adopts the steepest-descent D8 neighbour on the filled surface
   (diagonals weighted by √2; on flats the only lower neighbour is the flood parent).
4. **Flow accumulation.** Cells are processed from highest filled elevation to lowest, passing
   their accumulated rainfall to their receiver. A cell is a river when its total upstream flow
   reaches the river threshold (the top ~4.5 % of land cells, and never a catchment below 6 rain
   units); its strength grows logarithmically with the basin ratio, from 0.42 to 1.0.
5. **Painting.** Each river cell draws an anti-aliased tapered segment to the cell it drains into
   (half-width ≈ 1.4–3.1 texels on the 4096 × 2048 albedo, the same physical width), so rivers trace the real flow path smoothly:
   thin dark creeks merge into wide, lighter trunk rivers that reach the coast. Ice-cap and sea-ice
   cells are skipped.
6. **Civilisation.** River strength is aggregated onto the 256 × 128 simulation grid. A cell with
   river influence above 0.25 is always habitable and farmed, even in desert or alpine country
   (effective base fertility at least 0.62, 0.32 in mountains), gains `×(1 + 0.45·river)` farm
   yield, costs less settler effort to claim, and gets a bonus in city-site scoring.

**Atmosphere.** Composition is stored as volume percentages: CO₂ (0.001–8 %), CH₄
(0.0001–2 %), H₂O vapour (0.01–8 %), O₂ 20.95 %, Ar 0.93 % and N₂ as the remainder. Three simple
greenhouse forcings are combined:

- CO₂: `5.35 · ln(C / 0.042 %)`
- CH₄: `1.20 · ln(M / 0.0002 %)`
- H₂O: `7.20 · ln(W / 0.45 %)`

Equilibrium mean temperature is `14.5 °C + 0.52 · forcing`. Mean molar mass changes with
composition, so CO₂-rich air is denser (higher surface pressure) and humid air is lighter. The
H₂O slider also scales evaporation and precipitation efficiency directly, so a dry atmosphere
barely rains even before it cools.

**Weather.** Each step:

1. **Storms** are steered by the zonal wind plus a poleward beta drift, grow over warm ocean with
   a moist, unstable atmosphere, weaken over land and cold water, and are replaced by new
   candidates when the climate can support more.
2. **Pressure** falls with warm, moist columns (`p' = -0.52·ΔT - 11·Δq` hPa) and pressure
   gradients drive friction-regularised geostrophic wind anomalies on top of trade winds,
   mid-latitude westerlies and polar easterlies. Storm circulations add rotating inflow.
3. **Advection** uses a semi-Lagrangian backtrace. Cloud and rain ride the upper-level flow
   (2.5× surface wind); temperature, humidity and soil moisture use the surface flow, with a
   mean-preserving correction so semi-Lagrangian transport does not drift the global heat or
   moisture budget. Large time advances (Day/s frames and the +1h jump) are split into substeps
   of at most five simulated minutes before integration, keeping advection and storm positions
   accurate.
4. **Thermodynamics** relaxes temperature toward the accurate Earth-like equilibrium above
   (latitude, season with thermal lag, aridity-driven continentality and diurnal range,
   mid-afternoon peak, elevation lapse, ocean thermal inertia). Evaporation depends on
   temperature, wind, soil moisture, humidity deficit and the H₂O reservoir factor. Convergence
   and orographic lift trigger condensation; cloud cover condenses into rain (or snow when cold),
   which depletes humidity and recharges soil moisture. Arid land is dried faster (desert
   humidity ~14–25 %, humid forest/rainforest ~75–90 %, clear-sky deserts ~0 precipitation),
   clouds/rain over deserts are suppressed, and precipitation below the light-rain threshold is
   reported as 0.0 mm/h; rainfall rates use the standard scale where light rain begins at
   1.4 mm/h and heavy rain at 7.7 mm/h (maximum about 21 mm/h).

Global statistics (area-weighted mean temperature, pressure, wind, cloud/rain coverage, active
cyclones) and local conditions are computed from the live fields.

**Civilisation model.** The civil simulation advances with the weather clock: continuous daily
updates (population, food, gold, happiness, stability, research, war declarations and peace) run
every step, while spatial updates (expansion, city founding, front-line combat and city capture)
run in chunks of 0.125 civil days so fast speeds stay responsive. The `Day/s` speed advances 86400
simulated seconds per real second; the weather model still substeps in at most 300-second chunks,
and the same weather fields (temperature, rain, moisture, season) feed every farm and every
soldier. The civil clock is kept in elapsed days since 3000 BC so it is independent of the
weather clock and is saved with the snapshot.

**Rendering.** The Metal pipeline draws:

1. a procedural space background with stars, galactic band, nebula, sun glare and an
   aspect-corrected atmospheric halo;
2. the globe with normal-mapped terrain, cloud shadows, ocean glints, air rim-scatter, city lights,
   the political territory wash/borders and the selected data layer;
3. a slightly larger transparent cloud shell with drifting 3D detail, procedural cyclone spirals,
   eyes, lightning and per-layer opacity;
4. resource deposits and city markers as tinted camera-facing billboards from procedural icon
   atlases;
5. an additive selection pin.

The UI is SwiftUI hosted over the `MTKView` in transparent frosted panels, driven by an
`ObservableObject` app state; nation, city and research dialogs are hosted in a full-window modal
container above the HUD.

**GPU and memory efficiency.** The visual result is unchanged, but most of the per-pixel work is
hoisted out of the frame loop into small static lookups (`SpaceResources.swift`):

- **Baked space backdrop** — the deep-space gradient, galactic band, nebula clouds and dust lanes
  depend only on view direction, so they are rendered once at launch by `spaceBakeFragment` into a
  1024 × 512 RGBA8 sRGB equirectangular texture (2 MB). The per-frame background pass samples it
  instead of evaluating twelve 3-D fbm octaves for every pixel; only twinkling stars, sun glare
  and the planet halo are still computed per frame.
- **Star-cell table** — the star field's per-cell random values (presence, centre, magnitude,
  hashed with the shader's own `hash21` for exact star positions and brightness) are baked once on
  the GPU into a 1024 × 512 RGBA8 table (2 MB). Each star layer reads one cell in a single
  nearest-neighbour lookup instead of four hashes and a `pow`, and empty sky cells return before
  any further work.
- **Value-noise lattice** — an R8 128³ 3-D texture (2 MB) holds the random lattice values that
  `noise3` used to hash on the fly. Sampled with trilinear filtering and the same cubic warp, one
  texture fetch reproduces the value-noise field for the terrain grain, the city-light mask and
  the cloud detail, replacing eight `hash31` evaluations per octave.
- **Exact early-outs in the shaders** — the four extra political-border taps are only sampled in
  the Political layer; the four height-bump taps are skipped on open water; the seven noise octaves
  behind the city-light mask only run where the night factor is non-zero; and the cloud layer
  returns immediately for clear-sky pixels when no cyclone is within reach (the detail noise can
  raise coverage by at most 0.04, so below 0.25 base cover the fragment is provably transparent).
- **Fewer transient allocations** — resource and city billboard instances are written into a
  three-slot ring of reusable shared-storage Metal buffers instead of a new `MTLBuffer` every
  frame; resource and city scratch arrays keep their capacity.
- **Leaner memory** — the generated terrain arrays (12 MB of albedo and height data) are released
  once uploaded to their textures, the layer is limited to two drawables instead of three (saving
  one full-resolution framebuffer, ≈20 MB at window size and 33 MB at 4K), the routing heap uses a
  modest reserve, and the baked lookups are compact 8-bit textures.

Measured with an offline Metal harness that renders the same passes at the same camera and world:
GPU time per frame drops from **7.4 ms to 1.7 ms** at 2880 × 1800 (window size) and from
**11.4 ms to 2.5 ms** at 3840 × 2160 (full screen) — a 4.3–4.6× reduction, leaving the GPU roughly
10–15 % busy at 60 Hz instead of 45–70 %. The render is visually equivalent: composition, colour
statistics, cloud density and shading, star positions and brightness, nebula, lighting, sharpness
and detail level are unchanged; only the exact random placement of fine terrain grain, cloud wisps
and city-light clusters differs (the lattice lookup is the same value-noise field with a different
random phase).

## Project layout

```
Package.swift                  SwiftPM manifest (no dependencies)
Sources/WorldSim/
  main.swift                   App entry point
  AppController.swift          Window, panel layout, input bridging, world generation, session save/restore
  AppState.swift               Observable UI state, gas sliders, seed name, pinned places, formatting
  Persistence.swift            Seed-name hashing, pinned places, session/sim/civilisation snapshots and storage
  Technology.swift             561-technology tree: eras, categories, tiers, prerequisites, costs, effects
  Civilization.swift           Nations, cities, wars, government/attribute models and the civilisation simulation
  CivilizationIcons.swift      Procedural CoreGraphics atlas for city markers (capital, city, town)
  CivilizationUI.swift         Nations tab, nation founding dialog, research tree, nation sheet
  CityMap.swift                Deterministic organic city layout: winding streets, parcels, agents, waterfront, transport sites
  Army.swift                   Army units by era, kits and prices, upkeep, purchases, re-equipment, readiness
  SeaAir.swift                 Navy and Air Force: classes, technology levels, strength, command of sea and sky
  BattleSim.swift              Real-time battle: orders of battle by era, squads, soldiers, gunnery, ships, aircraft
  BattlePlan.swift             How leaders draw up their armies, and the hours battles are fought at
  BattleModels.swift           Procedural weapons, armour, engines, vehicles, ships and aircraft
  BattleScene.swift            Turns the battle into animated figures, equipment, smoke and fire for the renderer
  BattleUI.swift               Battle window and Watch the battle button
  SimClock.swift               The one clock that the globe, the cities and the battles run on
  SnowCover.swift              Snow on the ground, its thaw, and the meltwater travelling down the rivers
  SnowTool.swift               Developer tool: follows snow and rivers through a year (`--snow-check`)
  TimeTool.swift               Developer tool: checks that every speed keeps time (`--time-check`)
  BattleTool.swift             Developer tool: off-screen battle stills and timings (`--battle-shot`)
  CityScene.swift              City 3D shaders, geometry (buildings, terrain, waterfront, people, vehicles, boats, trains, planes)
  CityCrowd.swift              People of a city: cast, colouring, families, children at play, positions
  CityJobs.swift               Trades of each age, how many follow them, and the workshops they work in
  CityAges.swift               Births, growing up, ageing and deaths of a city's people
  CityHours.swift              Working, school and rest hours of each trade, from the sun and the age
  CityRounds.swift             Street routes, daily rounds from door to work and back, and field crews
  CityTools.swift              Tools, loads, barrows, tractors and livestock as models
  CityPeople.swift             Scanned people: meshes, motions, textures and their period clothes
  CityClothes.swift            Tailor: cuts garments and hats to each scan's body
  CityFlesh.swift              The body under the clothes as one smooth surface
  CityCrops.swift              The crops of the fields: planting, seasons and plant models
  CityShore.swift              Natural shoreline: the coast or river read off the world map, with coves and points added
  CityHarbour.swift            Harbours of each age: landings, jetties, wharves, quays, container terminal, and boat traffic
  CityShips.swift              Boats and ships of each age, from rowboats to container ships and liners
  CityHuts.swift               Stone Age homes for each climate, and the hearths and tools around them
  CityFashion.swift            What men, women and children wear in each age and climate
  CityUmbrella.swift           Umbrellas of each age, who owns one, and the raised arm that holds it
  CitySceneRenderer.swift      City Metal renderer, sun/weather lighting, shadow map, orbit/zoom view, window drag handle
  CityLeader.swift             City leaders: traits, candidates, succession, portraits and the views that show them
  NationOrders.swift           God's orders to leaders of nations: reading them, standing orders, families, the leader's voice
  NationTalk.swift             The leader's panel beside the globe
  KingTool.swift               --king-check
  NationLeader.swift           Leaders of nations: titles, succession, the card in the nation window
  LeaderTalk.swift             Conversation with a leader: knowledge of each age, the brief for the model, the leader's page
  CityLeaderProps.swift        What leaders of each age carry in their hand
  PortraitStudio.swift         Developer tool: renders the leaders' portraits (`--portraits`)
  CityMapUI.swift              3D city window content: live header, city view, era/waterfront/people/origin/history details
  SaveFile.swift               Markdown save files: readable game record + compressed worldsim-state block
  Resources.swift              Resource types, categories, colours, glow and deposit model
  ResourceGeology.swift        Geology of a world, and the provinces where each resource lies
  ResourceIcons.swift          Procedural CoreGraphics icon atlas (metals, crystals, oil, trees, ...)
  UI.swift                     SwiftUI HUD (panels, sliders, seed field, pinned places, resources, nations, dock)
  Renderer.swift               Metal pipelines, textures, resource and city billboards, per-frame submission
  SpaceResources.swift         Baked space backdrop, star-cell table and value-noise lattice (static GPU lookups)
  Shaders.swift                Embedded Metal shader source (including political overlay and city tinting)
  Camera.swift                 Orbit camera, inertia, zoom, picking
  PlanetView.swift             Mouse / trackpad input for the globe
  Simulation.swift             Atmosphere and weather model
  Terrain.swift                Procedural world generation and palette
  Noise.swift                  Simplex noise, RNG and math helpers
Resources/
  Info.plist, AppIcon.icns     Bundle metadata and icon
  Portraits/                   Portraits of city leaders by age, region and sex; full figures in Full/
scripts/
  build_app.sh                 Builds dist/WorldSim.app
  make_icon.swift              Regenerates the icon artwork
docs/
  screenshot.png               Full-screen preview
  screenshot-window.png        App window preview (Political layer, Nations tab)
  screenshot-nation.png        Nation sheet
  screenshot-research.png      Research tree
```

## Notes

This is an illustrative, real-time model rather than a full general-circulation model: it is
designed to be responsive, stable and legible while preserving the important couplings between
atmospheric composition, energy balance, the water cycle and storm activity.

The default world seed is `0A1B2C3D` (NEREIA-2C3D). Every **Random Map** uses a fresh seed and
preserves the current atmosphere settings.
