# WorldSim

**A native macOS planetary weather simulator built with Metal and Swift.**

WorldSim renders a living 3D planet in real time and runs a coupled atmosphere model on top of it.
Oceans evaporate, winds carry heat and moisture, clouds condense into rain and snow, and tropical
cyclones spin up, roam and decay. The composition of the atmosphere is part of the model: move the
CO₂, CH₄ or H₂O sliders and the climate, pressure, wind field, cloud cover, rainfall and storm
frequency all respond.

On top of the weather runs a civilisation layer that begins in **3000 BC**: you create nations with
their own colour, government and people, settle them on the globe, and watch them farm the land,
expand their borders, found cities, trade and research through a 560-technology tree, and go to war
over territory, resources and ambition.

![WorldSim](docs/screenshot.png)

## Highlights

- **Metal-rendered globe** — procedural albedo and height textures, normal-mapped terrain, ocean
  specular glints, a translucent cloud shell, atmospheric limb scattering, night-side city lights,
  a star field with a soft Milky Way band, and a slowly moving sun.
- **Living weather model** — a 256 × 128 lat/lon grid integrates temperature, humidity, pressure,
  geostrophic winds, convergence/orographic lift, cloud water, precipitation, soil moisture and
  convective instability. Clouds and rain are carried across the planet by the upper-level wind
  field; they form from evaporation, converge and rise over mountains, grow into rain or snow,
  and clear as dry air moves in. Cyclones are tracked as moving systems that intensify over warm
  ocean, decay over land and are rendered as animated vortices with an eye, spiral bands and
  lightning.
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
  past every second; at 1 yr/s the sun keeps sweeping once around the globe per second while the
  axial tilt swings through a full year of seasons every second.
- **Atmosphere editor** — CO₂, CH₄ and water vapour have log-scaled sliders. Nitrogen is solved as
  the balance to 100 %, with O₂ and Ar held at Earth-like levels. The panel shows the full
  composition bar, radiative forcing (W/m²), equilibrium temperature and pressure.
- **Fixed, random and named-seed worlds** — the home world is a fixed seeded planet. `Random Map`
  generates a new seamless spherical world (continents, mountain belts, deserts, forests, ice caps)
  in about a second on a background thread. You can also type any **seed name** and press
  `Generate`; the same name always produces the same world, and the name becomes the world's title.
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
  thorium are rare. Each type is placed where it belongs on the land — wood in forests, coal and
  oil/gas in lowlands and warm drylands, ores, gold and gems in mountains and uplands, bauxite in
  the wet tropics, salt, gypsum and sulfur in deserts, and so on. **Farmed crops and fibres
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
  battle deaths, collapse and the peace or collapse reason). **War Like** lists near-war crises:
  an aggressive ruler threatens a land neighbour with war, and the target nation's own AI ruler
  answers with an **argument**, a **deal** (a trade agreement or tribute gold) or **defiance**.
  Each card shows aggressor and target, year, the cause, the aggressor's threat, the target
  ruler's reply and model, and the outcome — **DEFUSED** (argument accepted, deal struck, or
  aggressor backed down) or **WAR** (defiance or a rejected argument led to war). **Dialogs** shows the nations' internal AI decisions
  (what they chose and why) and the short AI-to-AI conversations: when an AI ruler names another
  nation in `trade`, its proposal is sent to that nation's AI model, which answers AGREE or DECLINE
  in one line; an agreement creates or strengthens a trade link (overland on the same landmass, or
  a sea route when both have shipping range). A conversation never exceeds four lines. Selecting a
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
- **Rivers and rainfall** — every generated world calculates where rain falls most heavily and how
  that water runs down to the sea. Climate wetness (wet equatorial belt, stormy mid-latitudes, dry
  subtropics, moisture noise) is modulated by temperature and by orographic lift along the
  prevailing zonal winds, wringing moisture out on windward slopes and leaving rain shadows
  downwind. A priority-flood depression fill gives every land cell a descending path to the ocean,
  steepest-descent D8 routing picks the receiving cell, and flow accumulation sums the upstream
  rainfall. Cells draining more than the river threshold become rivers, painted as anti-aliased
  channels that start as thin creeks, merge into wider, lighter trunk rivers and reach the coast;
  polar ice sheets carry none. Rivers also feed the civilisation layer: river valleys count as
  fertile land even in deserts and mountains, add farm yield, cost less settler effort, and are
  preferred sites for cities.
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
- **560-technology research tree** — 14 eras (Stone Age to Orbital Age) × 10 categories × 4 tiers.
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
- **Real cities, not grids** — each city's map is generated once from its own seed, founding size
  and founding era and saved with the city, so its layout never changes between visits. Streets
  form an organic, irregular web: winding radial lanes, crooked irregular ring roads, scattered
  side alleys and a waterfront road if the city lies on a river or the sea. In old ages most roads
  are uneven packed-mud tracks with wobbling edges and ruts; each lane is cobbled later and paved
  with asphalt (and lane markings) in the industrial age, one at a time. Parcels sit at free angles
  along the lanes: round thatched huts, hide tents and adobe houses in the Stone/Bronze/Iron/
  Classical ages (with camp fires in the poorest yards), timber-framed townhouses and thatched
  cottages in the medieval ages, masonry townhouses with varied roofs, brick terraces and chimney
  stacks in the industrial age, concrete apartment slabs with ribbon windows in the electric /
  atomic age, and glass skyscrapers with luminous crowns in the information / orbital ages.
- **Living streets** — walking people are fully modelled 3D figures (head, hair or hat, torso,
  swinging upper arms, forearms, hands, swinging thighs, shins and shoes) with varied clothing,
  skin and hair colours, casting shadows and stepping in pace with their stride. Discipline and
  stability set how orderly they walk: tidy sidewalk lanes or chaotic wandering across the road.
  On paved roads in the motor age, 3D cars, vans and buses drive in lanes with headlights and
  taillights; after dark or in heavy storm they use their lights. High crime gathers loiterers
  around markets and squares. Clicking any city opens its window and the simulation keeps running;
  the window can be dragged anywhere by its header, resized, orbited (drag), zoomed (scroll or
  pinch), and the view resets with a double-click.
- **Slow, staggered era changes** — every parcel and every street has its own `variant` threshold
  around the era boundaries, so a new era never swaps the whole city at once: early adopters
  restyle in the last quarter of the previous era, the rest follow over the first three quarters of
  the new one, and each restyled building rises over a few seconds. The live counts of older /
  current / already-restyled parcels are shown in the window.
- **Waterfront, railway and airport** — a city beside a river or the sea (from the terrain field)
  gets its fishing quarter on the water side: a beach or bank, timber jetties, stilt fishing huts,
  net-drying racks, moored and drifting sailing boats, and a lighthouse. In the industrial age and
  after these give way to a stone quay with bollards, warehouses and trawlers. A reserved edge
  parcel becomes a railway station with platform, canopy, clock tower, rails and sleepers (with a
  steam or electric train running through) in the industrial age, and a larger town reserves an
  outlying airfield that opens in the electric age with runway, taxiway, apron, glazed terminal,
  jet bridges, control tower, hangars, a parked airliner and an aircraft circling overhead.
- **Countryside follows the terrain** — the land around each city reflects the biome of its cell:
  **grassland** shows open green meadows with soft colour patches, grass tufts, a few lone trees
  and bushes; **temperate forest** is ringed with broadleaf woods mixed with conifers;
  **boreal forest** with dense dark evergreens; **rainforest** with lush tropical broadleaf trees
  and palms; **savanna** with flat-topped acacias and dry grass; **desert** with sand, dunes
  patches, rocks, dead snags and a few palms; **tundra** with stony grey ground, low conifers and
  boulders; **alpine** highlands with a ring of snow-capped rocky peaks, shoulder ridges, conifers
  and scree; **ice cap / sea ice** with white-blue pack ice ground, jagged ice ridges and frozen
  water. Rivers carry the same countryside along their far bank.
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
| Look around a city (3D map) | Drag inside the city view to orbit; scroll or pinch to zoom in to street level; double-click to reset the view | — |
| Move the city window | Drag its header strip (the top of the window) | — |
| Close the city window | Close button (red) — the app and the globe stay open | — |
| Open a war from the map | Click the crossed-swords marker at the front line | — |
| Open the AI panel | **AI** tab in the lower-right panel | — |
| Pick the AI model | Model menu at the top of the AI panel (refresh ⟳ reloads the list from the server) | — |
| Turn AI decision-making on / off | **Off** / **AI · Ollama** buttons in the AI panel | — |
| Ask the AI for decisions now | **Ask AI now** in the AI panel | — |
| Give a nation a free technology | Nation sheet → `Grant Technology…` → click a technology | — |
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
result is equivalent to stepping the model second by second. **1 yr/s** is a civilisation
fast-forward: the calendar and the civilisation simulation advance by a full year per real second
while the planet runs a smooth weather time-lapse (see *Year speed* below). **+1 mo** and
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
farming and fishing (see *Resources, farming and mining* below). Placement is weighted by terrain
so the distribution also looks like Earth: wood in temperate, boreal and rainforest biomes; coal,
peat, oil shale, tar sands, oil and natural gas in lowlands and warm drylands; iron, copper, tin,
gold, silver, platinum, gems, zinc, cobalt, tungsten, titanium, chromium, manganese and rare
earths mostly in uplands and alpine country; aluminium in savanna and rainforest; salt, gypsum,
potash and sulfur in deserts and dry uplands; limestone, clay, phosphate and marble on sedimentary
ground; nickel, uranium and thorium in cold or upland regions; quarry stone and granite anywhere
on ice-free land. No deposits are placed on ocean, sea ice or the polar ice sheets. The seeded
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
a save from before seeded resources — or from before the catalogue grew to 48 types — receives
its seed's regenerated distribution when it is loaded, with hand-placed deposits kept alongside.

## Nations and civilisation

The civilisation layer starts at **3000 BC** (civil day 0) and shares the weather grid: every
0.5° × 0.5° cell has a terrain, biome, farm rating and weather-driven soil moisture, and every
civilisation update reads the live rain, temperature, cloud and season at each cell.

![A nation sheet in the Classical Age](docs/screenshot-nation.png)

![The 560-technology research tree](docs/screenshot-research.png)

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
homeland around it, places the population, grants the ten Stone Age starting technologies (tier 0 of each category), switches the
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
underneath (condition, cloud, sun elevation, local clock, temperature). The details column beside
it lists population and settlement level (with birth/death rate), crime rate (with tier), wealth
per person, city GDP, happiness, food supply, defence and founding date; **Era & architecture**
(era progress bar, live counts of older/current/already-restyled parcels, and the lighting note);
**Waterfront & transport** (sea-coast or riverside fishing harbour, or inland; whether the railway
site and airfield site are reserved or open, with the age they open in); **People & movement**
(discipline, orderliness and the walker/car note); **Population & origins** (current owner's share
versus the original founder's share); and **Food, buildings & history** (crop basket, food mix,
buildings, capture count, last capture and date, and the saved map seed/size/founding era).

How the city is built and updated:
- **Saved layout.** The first time a city is opened, `CivilizationSimulation.ensureCityMap` assigns
  its saved `mapSeed` (a stable hash of name + id for old saves), `mapSize` (a size class from the
  population then) and `mapFoundingEra`. The layout is regenerated deterministically from those
  values (and the terrain for the water side), so streets, parcels and waterfront never move
  between visits; only surfaces and building styles change with the ages.
- **Organic street plan.** `CityMapLayout.make` grows a central square ring, irregular ring roads
  that hug the land (clipped along the shore when there is water), wiggly radial lanes, a
  waterfront road and crooked side alleys from a SplitMix64 stream. Parcels are rejection-sampled
  along those lanes with random rotation, size and spacing; markets, plazas, civic buildings,
  temples, parks, workshop sites, the landmark at the heart, a railway station edge parcel and an
  outlying airfield (towns of class 3+) are placed deterministically. Each parcel stores its own
  `variant` used both for the staggered era/street transitions and for shape variation.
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
  walkers keep to sidewalk lanes and how much they wander or change pace; loiterers (in dark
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
Advanced, Mastery), for **560 technologies**. A technology's prerequisites are the previous tier
of the same category, and across eras the top (Mastery) tier of the previous era plus one related
discipline of the previous era.

The dialog lays the whole tree out as a horizontal graph: **time runs left to right** — 56 columns
(4 tiers per era × 14 eras, grouped under era headers with alternating bands) — and **each row is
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

**Clicking** a node once selects it to be researched first (the current research); **double-clicking** a node gifts that research to the selected nation for free. Right-clicking any node opens a context menu: **Set as Current Research** redirects research to it, and **Gift Research to <Nation>** gives that technology to the nation for free (it activates at once if its prerequisites are known, otherwise it waits as a granted technology and activates when they are complete). Clicking an available node redirects research to it (the current research strip at the top shows
the project, progress in RP and output per day); clicking a locked node explains the missing
prerequisite in the footer. **Grant Technology…** (the free-technology picker) keeps its searchable
era-filtered card list. When a project completes, all its bonuses apply immediately (farm,
expansion, military, economy, research, happiness, health, stability, administration, irrigation,
assimilation, communication) and the cheapest available technology is picked automatically, so
research never stalls. Progress invested in an abandoned project is kept.

**Granting a free technology.** The nation sheet's `Grant Technology…` button opens a searchable,
era-filtered picker with all 560 technologies. Clicking one gives it to that nation for free. If
every prerequisite is already known (including earlier grants) it takes effect at once. If the
chain is incomplete, the nation *receives* it but cannot use it — the card is marked `GRANTED`
(and the research tree card purple with a gift icon), and it waits: the instant the prerequisite
chain is complete — through research or further grants, cascading through several granted
technologies in one step — it activates automatically with all its bonuses. For example, gifting
Computer Science to a Stone Age people does nothing until its whole prerequisite chain is known,
then works immediately. Granted technologies are saved with the nation and listed in the nation
sheet and Markdown save.

**Education: schools, universities and literacy.** Every nation establishes **schools** and
**universities**; their numbers follow population, era and knowledge (administration and research
bonuses):

- **Schools** = `max(1, round(population / max(120, 1200 / (1 + 0.40·era + 0.18·admin + 0.12·research))))`
  — one tribal school for a founding band, about one per ~1,200 people in the Stone Age (a
  27,200-person people has around 23 schools instead of 73), falling toward one per 120–300
  people in later eras.
- **Universities** = `round(population / max(3000, 9000 / (1 + 0.35·era + 0.18·research + 0.12·admin)))`
  — **none before the Iron Age** (era < 2), then a handful and later more.
- **Literacy** (0–100 %, shown on the nation sheet):
  `schooledLiteracy + knowledge × intelligence factor × coverageF`, where
  `schooledLiteracy = 0.45 × coverage × intelligence factor`,
  `coverage = clamp((schools × pupilsPerSchool + universities × studentsPerUniversity) / population, 0, 1)`,
  `pupilsPerSchool = 20 + 3·min(communication, 60)` (20 pupils per school in the Stone Age),
  `studentsPerUniversity = 80 + 4·min(communication, 60)`,
  `coverageF = 0.45 + 0.55 × coverage`,
  `knowledge = 1 − exp(−(max(communication, 1) / 30)^1.3)` and the intelligence factor is
  `0.70 + 0.60·intelligence` (0.70–1.30). Schools therefore teach literacy directly even when
  formal communication bonuses are still tiny — with 73 schools a 27,200-person Stone Age people
  would have ~5 % of its people in school and a literacy rate of several percent, never 0 %;
  with balanced school numbers (~23 schools) it is about 1–2 %. Writing, printing, public schools,
  media and the internet raise communication and multiply what schools achieve, while
  intelligence scales the result.

**Research model.** Output in research points per day is

`0.00155 × (population / 300)^0.45 × growth × communication^0.30 × education × universities × creativity × intelligence × government × contentment × research techs × war penalty`

(The base rate is 0.00155: 5× faster than the earlier divide-by-10 rate of 0.00031, and half
the original 0.0031, so research points remain harder to earn than at first.)

- **Population size** — science is done by people; a 3,000-strong nation produces about three
  times as much as a founding band of 300 (diminishing returns, exponent 0.45).
- **Growth** — a growing people has more young minds and more exchange: the growth factor runs from
  0.78 for a stagnant population to 1.0 at about 0.8 % a year and up to 1.13 for faster growth.
- **Literacy** — the main engine: `education = 0.85 + 0.55 × literacy` (0.85 at 0 % literacy, 1.40
  at 100 %). Writing, printing, schools, universities, media and the internet all reach research
  through literacy rather than only through a raw communication multiplier. Rising literacy also
  determines the birth rate (demographic transition): `birth × max(0.35, 1 − 0.65 × literacy)` —
  births fall by up to 65 % at full literacy. Medical research separately lowers the death rate
  (`death × max(0.12, 1 / (1 + 0.12 × health bonus))`).
- **Universities** — `1 + 0.35 × (1 − exp(−universities / 5))`: no universities = ×1.0, a handful
  ≈ ×1.2, a dozen ≈ ×1.3, many ≈ ×1.35. Each university also contributes to literacy coverage.
- **Creativity** — `0.55 + 0.80 × creativity` (0.55–1.35): fuels research directly **even where
  literacy is low** — an illiterate but highly creative people still produces RP.
- **Intelligence** — `0.85 + 0.30 × intelligence` directly on research, and more importantly
  through literacy (`0.70 + 0.60 × intelligence`): intelligence assists education, so clever
  peoples turn the same schools into far higher literacy, which compounds into research.
- **Communication** (`1 + Σ communication` from researched technologies, raised to 0.30) — every
  technology adds a little by spreading people and trade (Writing & Science 0.022·k, Trade
  0.020·k, Transport 0.018·k, Governance 0.012·k, …), and milestone technologies add a step
  change spread over their four tiers: Early Writing +1.2, Alphabetic Script +1.2, Libraries +1.5,
  Monastic Schools +1.5, Universities +2.5, Printing +4.0, Scientific Journals +3.0, Encyclopedias
  +2.5, Public Schools +4.0, Electric Media +7.0, Computer Science +7.0, Internet +12.0, Digital
  Governance +6.0, Artificial Intelligence +10.0. Communication raises literacy and knowledge,
  and keeps a modest direct multiplier.
- **Government** (republic, technocracy and merchant republics ahead; theocracies and feudal
  realms behind), **contentment**, Research technologies (up to +144 %) and war (−20 %) scale the
  total. The nation sheet shows Literacy, Schools and Universities tiles and the research line
  ("Output +x RP/day · literacy X% · N schools · M universities · communication ×C") plus the
  creativity/intelligence contribution; Markdown saves record them too, and the AI rulers are told
  about education in their rules and state.

The practical effect: with the base rate at 0.00155 (5× faster than the divide-by-10 rate and
half the original 0.0031), research points are still scarce — a typical people earns its first
new Stone Age technology only after a decade or two, and leaving the Stone Age takes a couple of
centuries, shortening gradually as writing, printing, schools and universities lift literacy and
as population grows. Relative comparisons still hold: in an attribute comparison, a highly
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
- **Site score** — within that border, workable rings 1–3 around the candidate are scored for food
  (`landFood`) and production (forest, hills, mountain), nearby resource deposits within 3 cells
  (richer, more concentrated deposits are worth more), fresh water (on or next to a river),
  coastal access and hills, with penalties for overlapping the workable land of existing cities
  and a small outward bonus for settling the frontier. The highest-scoring site wins, with a little
  random jitter.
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
available, seafaring nations mix both (sea-colony chance 35 % at level 1, 45 % at level 2 and
55 % at level 3+), with a scoring bonus for coastal sites and extra preference for a different
landmass; if only one kind of site exists, that kind is used.

Settlers are not created from nothing: the mother city (the largest city) must hold at least
`settlers + 260` people (settlers ≈ 85–190 depending on fertility and hard work), and that
founding group is deducted and becomes the population of the new town. The founding budget stops
growing at the interval while waiting for a mother city with people to spare or the gold; if no
legal border or sea site is available the search retries after 30 days, and the budget resets
after a founding.

**City maintenance and infrastructure.** Every city costs gold every day, paid out of the
nation's treasury. Each city's base upkeep is
`24 × (1 + 0.04 × (cities − 1)) × (1 + 0.04 × era²) + 0.015 × cityGDP/365.2425` gold/day. The
fixed overhead rises with the **number of cities** the nation runs (more cities means higher
maintenance for every city) and with the **era** (modern infrastructure costs far more than a
Stone Age settlement, up to ~7.8× in the Information Age), plus a small 1.5 % share of the city's
own daily GDP. Because the overhead is fixed, a **new small city costs more to maintain than it
brings in taxes and production**; its maintenance stays high while its tax base is tiny, and only
once its population and production grow enough to pay taxes and cover its upkeep does it stop
being a drain on the treasury.

On top of that, each city pays daily **infrastructure upkeep** for the technologies the nation
has researched (scaled by the city's population):
- **Footpaths** — Trails: `1.5 + 0.004 × population` gold/day.
- **Roads & transport** — Road Networks (1), Paved Highways (2), Automobiles (3), High-Speed Rail
  (4), Maglev Networks (5): `level × (2.5 + 0.008 × population)` gold/day.
- **Water supply** — Aqueducts (1), Public Health (2), Reinforced Concrete (3):
  `level × (1.5 + 0.010 × population)` gold/day.
- **Power plants & grid** — Coal Power (1), Power Grids (2), Nuclear Fission (3), Solar Power (4),
  Fusion Power (5): `level × (3.0 + 0.022 × population)` gold/day.
- **City walls & defences** — Mudbrick Walls (1), Stone Masonry (2, Stone Walls), Castles (3, Castle
  Walls), Star Forts (4), Reinforced Concrete (5, Reinforced Concrete Walls):
  `level × (1.5 + 0.006 × population)` gold/day. Each wall tier adds `+120` city defense strength
  and slows a siege by `+0.85` pressure steps, so walled cities hold out longer before falling.

**Government spending by era.** The state also pays daily expenses out of the treasury that mirror
what real governments had to fund in each age, all as shares of daily GDP (`GDP/365.2425`) so
they grow with the economy and become more modern with the era:
- **Standing army & defence:** every nation keeps its own standing army of professional soldiers
  (`max(2, population × (1.2% + 0.22% × era + 0.15% × strength + 0.0006% × technologies))`).
  The daily cost per soldier rises with **era and research level**:
  `0.18 + 0.09 × era + 0.05 × min(military tech bonus, 6) + 0.0008 × technologies` gold/day,
  multiplied by the government's military multiplier and by **1.5 while at war**. The army count
  and its total gold/day are shown in the nation sheet's Military tile and budget; soldiers also
  contribute to city defense.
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
The actual expense is `dailyGDP × share`; the AI may run a deficit if the nation needs investment
(the treasury floor is 0). Missing categories receive the AI's need-based balancing proposal
(literacy gap → more education; life expectancy lagging the era → more health; war → more
military; high crime → more law & order; low happiness → more culture and welfare; research
behind → more science). Spending policy is linked to real outcomes:
- **Education → schools & literacy:** school count is multiplied by the education funding ratio
  (clamped 0.25×–4×); more spending opens new schools and raises literacy.
- **Health / medication → life expectancy, deaths & happiness:** health spending multiplies the
  mortality factor (`clamp(1.25 − 0.25 × healthFunding, 0.70, 1.20)` beside medical research),
  raises life expectancy (`28 + 3.8·era + min(20, 1.5·medicalKnowledge) + healthSpendLift + foodLift`,
  clamped 20–92 years) and adds happiness (`+clamp((healthFunding − 1)·10, −5, +12)`).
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
- **Military → standing army & defense:** the military budget buys soldiers at the current
  per-soldier cost (`standing army = military budget / (soldier cost × government × war factor)`),
  so more military spending means a larger, better-equipped army and stronger city defense.

Non-AI nations fall back to the era baseline rates below. The nation sheet shows the chosen
percentage beside each expense line and adds a **Life expectancy** tile.

**Government budget.** The nation sheet shows a **Government Budget** panel in gold per day:
- **Income** — taxes on GDP (cities and realm production), gold mining, net resource trade and
  net manufactured-goods trade.
- **Expenses** — city maintenance, footpaths, roads & transport, water supply, power plants &
  grid, military & defence, administration & courts, education & schools, health & sanitation,
  religion/culture & arts, law & order, poor relief & welfare (when active) and science &
  research.
- **Net balance → Treasury** — income minus expenses is added to the treasury every step (the
  treasury cannot fall below zero); one-off costs such as farm building and new city expeditions
  are paid separately.

Clicking a city on the globe opens its city map and details column, which now shows a **Taxes &
City Expenses** panel immediately: taxes generated by that city's GDP, city maintenance,
footpaths, roads & transport, water supply, power plants & grid, and the city balance (gold per
day). The city sheet (when opened) has the same **City Finances** panel.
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
Military-category advances, their latest era and cumulative military bonus), military strength and
conquests. When a city is captured, it changes owner, loses
part of its population and keeps a `founderShare` for its original inhabitants that decays over
time as the conqueror's settlers and assimilation take over; a nation that loses its last city
collapses and its remaining lands pass to the conqueror. Captured cities can be retaken in later
wars.**GDP, happiness and government.** **GDP is gross domestic production per year** — the total
value of everything produced annually: city output (population, hard work, intelligence,
creativity, Economy technologies, government, happiness, peace, trade links and resource bonus)
plus the yearly value of all mining, farming, fishing and manufactured goods. City GDP is each
city's annual contribution and national GDP is their sum plus resource and manufacturing
production; **GDP per person is GDP / total population**. Taxes flow into the treasury daily at
`(annual GDP / 365.2425) × tax rate`, the treasury funds armies, expansion, farms and city
founding, and it also receives every unit of mined gold (and net trade earnings).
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

- **Engine selector** — **Off** (WorldSim's own automatic rules decide research, war and town
  founding) or **AI · Ollama** (the model decides). The provider list is an enum so more engines
  can be added later.
- **Model picker at the top** — lists every chat-capable model on the configured Ollama server
  (fetched from `GET /api/tags`; decision-only and embedding-only models are filtered out using
  the capabilities Ollama reports), with a refresh button; the chosen model is the **default**
  used for new nations and for nations without their own model. The non-secret settings live in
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
- **Decision cadence** — each living nation is asked for a decision when its research project
  changes, when it has no project, or once per interval (**Decide every 2 / 4 / 8 / 15 yr**;
  default 4). **Batched by model:** all due nations that share the same model are packaged into a
  single request (one prompt with the shared rules once and a clearly delimited brief for each
  nation; the model returns one `{"decisions":[...]}` JSON object with one decision per nation).
  Request count therefore equals the number of distinct models in use, not the number of nations —
  if all nations share a model, all their decisions arrive in one request. A model with a batch in
  flight is skipped until it returns; **Ask AI now** sends a fresh batched decision for every
  nation immediately. Requests run asynchronously so the simulation never blocks.
- **Rules and objectives in the prompt** — before deciding, every nation's ruler is given the
  rules of the world in the system prompt: how population grows and dies (food security, famine
  below 30 %, crowding, war), where food comes from (crops by river, rainfall, climate and
  altitude; herding limited by frost; fishing on coasts), how research points are produced
  (population × growth × communication, talent, government, contentment, research bonuses), the
  560-technology tree with its prerequisites and bonuses, when towns may be founded near the
  mother city and how they are later absorbed, how territory follows population, how trade links
  raise GDP and happiness and discourage war, and the war rules (borders, truce, standing armies,
  front line, sieges, battle deaths subtracted from population, automatic peace treaties,
  collapse when the last city falls). It also states the nation's **objectives**: keep people fed,
  growing and content; advance knowledge and communication; allow towns and territory to grow;
  prefer trade and peace and fight only when war is clearly winnable and advantageous, seeking
  peace when a war turns against the nation. The user prompt then describes the nation
  (government, era, population, growth, happiness, stability, food security, treasury, GDP,
  attributes, regions, cities, military strength, technologies known, active wars, land
  neighbours with their strength and trade relations, current research, and the up-to-12 cheapest
  available technologies with costs and effects, its cities with population, capacity, crowding,
  happiness, crime and current city tax, and its government budget) and asks for one JSON object:
  `{"research": "<available technology name>", "attack": "<neighbour name or none>", "peace": true|false, "found_city": true|false, "tax_rate": 15, "city_taxes": {"City name": 18}, "spending": {"military": 2.0, "administration": 1.0, "education": 2.0, "health": 1.5, "culture": 0.5, "law_order": 0.8, "welfare": 0.5, "science": 1.0}, "reason": "<short sentence>"}`.
  - **Taxes** — `tax_rate` sets the national rate; optional `city_taxes` maps exact city names to
    that city's own tax percentage (city rates are clamped to 2–45 %). The prompt explains that
    taxation strongly moves population: higher city taxes push people out and lower births, lower
    taxes pull immigrants in and raise births. Cities omitted from `city_taxes` are assigned the
    AI's balancing rate based on crowding and happiness, so every AI-managed city has its own
    proper tax rate after each decision.
  - **Spending** — `spending` sets the government's daily policy shares of GDP (percent, 0–25)
    for military, administration, education, health, culture, law_order, welfare and science.
    These are paid from the treasury and may run a deficit; omitted categories get the AI's
    need-based proposal. Each category is linked to outcomes (schools/literacy, life expectancy
    and deaths, crime, happiness, research, tax collection, army size).
  - **Research** redirects the nation's current project to the chosen available technology.
  - **Attack** declares war on that land neighbour (same setup as an automatic war: standing
    armies, front line and crossed-swords marker, broken trade link); invalid targets (not a
    neighbour, already at war, truce or war limit) are reported in the log. The prompt stresses
    that aggression is the main driver of war: rulers above 60 aggression are told to readily
    attack a weaker neighbour when a dispute exists, while rulers below 40 prefer peace and trade.
  - **Near-war crises** — while AI is on, an aggressive ruler (aggression ≥ 34) periodically
    threatens a land neighbour with war over a border dispute, resource deposit, failed trade or
    expansion pressure (at most one crisis at a time, about once a year per aggressor). The
    target's own AI model is asked for one short line starting with **ARGUE**, **DEAL** or
    **DEFY**. An argument defuses the crisis when the aggressor's aggression is low, the target
    is militarily strong, or trade ties are good; a deal creates or strengthens a trade link (or
    pays 15 % of the target's treasury in tribute if no trade route is possible); defiance
    usually means war unless the aggressor is weak or backs down. Defused crises and crises that
    turn into war are both recorded in the **War Like** tab.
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

**Year speed (1 yr/s).** Integrating 365 days of five-minute weather substeps every real second is
far beyond the CPU, so 1 yr/s runs the calendar and the civilisation layer at the full rate
(`realDt × 365.2425 days` per real second: population, research, treasury, expansion, city founding,
wars and captures all advance by years per second, with research points carrying through as many
projects as they can pay for and spatial updates widened to at most eight chunks per frame) while
the planet keeps a smooth time-lapse. The sun sweeps once around the globe per real second, the
axial tilt follows the racing calendar (a full seasonal swing each second), local clocks show
solar time consistent with that animated sun on the true calendar day, and the weather fields take
one ordinary five-minute step per frame through the annual-mean climate: the day/night swing and
the seasonal push are zeroed because they average out at this timescale, while winds, clouds,
rain, soil moisture and cyclones keep evolving gently and stay finite and stable. Leaving the mode
simply re-synchronises the sun with the real clock; the temperature field relaxes back to the
current season within a fraction of a day.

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
   (half-width ≈ 2.6–4.4 texels on the 4096 × 2048 albedo, the same physical width), so rivers trace the real flow path smoothly:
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
  Technology.swift             560-technology tree: eras, categories, tiers, prerequisites, costs, effects
  Civilization.swift           Nations, cities, wars, government/attribute models and the civilisation simulation
  CivilizationIcons.swift      Procedural CoreGraphics atlas for city markers (capital, city, town)
  CivilizationUI.swift         Nations tab, nation founding dialog, research tree, nation sheet
  CityMap.swift                Deterministic organic city layout: winding streets, parcels, agents, waterfront, transport sites
  CityScene.swift              City 3D shaders, geometry (buildings, terrain, waterfront, people, vehicles, boats, trains, planes)
  CitySceneRenderer.swift      City Metal renderer, sun/weather lighting, shadow map, orbit/zoom view, window drag handle
  CityMapUI.swift              3D city window content: live header, city view, era/waterfront/people/origin/history details
  SaveFile.swift               Markdown save files: readable game record + compressed worldsim-state block
  Resources.swift              Resource types, categories, colours, glow and deposit model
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
