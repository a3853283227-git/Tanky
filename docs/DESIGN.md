# Trade-off — Levend Ontwerpdocument

> **Kernidee:** Een Roblox First-Person Shooter waarin je niet alleen kracht *koopt*, maar bewust je eigen basisbesturing, zicht, movement en wapenregels *verkoopt* voor extra **Points** — en daarmee compleet unieke, zelfgemaakte builds bouwt.

---

## 1. De Basisspeler (Level 1 / Default)
Iedereen start schoon, overzichtelijk en direct competitief:
- **Camera**: Pure 1P FPS met zichtbare torso & benen als je omlaag kijkt (R6 viewmodel-armen).
- **Default controls**: Alleen **WASD + Jump + Reload + Shoot**.
- **Geen gratis extra's**: Crouch, Slide, Wallrun, Air-Slam en door muren schieten zitten *niet* standaard op je character — alles is een bewuste **Trade-off**.
- **Sloopbare voxel-arena**: Dekking en muren breken dynamisch weg; de vloer blijft heel (tenzij anders ingesteld in custom servers).

---

## 2. Eén Points-Economie & Leveling (Nul Power-Creep)
- **Unified Points**: Alle spelers hebben hetzelfde basis-budget aan **Points** (bijv. `12`), vrij herverdeelbaar tussen potjes/rondes.
- **Drie soorten keuzes**:
  - **Kost Points (`-X`)**: sterke abilities, extra slots, speciale lopen of krachtige stats.
  - **Neutraal (`0`)**: gebalanceerde basisopties of directe `+X / -Y` ruil.
  - **Geeft Points (`+X`)**: handicaps die je besturing, miktactiek of vuurregels echt op de proef stellen.
- **Permanente progressie (Leveling)**:
  - Hoger level = **niet automatisch sterker**.
  - Hogere levels spelen steeds **gekkere, riskantere Trade-offs** vrij (`Sweep`, `Blink`, `No Movement`, `Wallrun`, `Air-Slam`, `Cluster/Sticky Granaten`, `No Reload`, `Giga Rail`, etc.).
  - Voordeel: beginners worden niet overweldigd en verliezen nooit door oneerlijke stat-grind, terwijl veteranen een gigantische gereedschapskist krijgen.

---

## 3. Losse Wapenslots (`1`, `2`, `3`...)
Geen vaste "1 gun + 1 grenade"-mal: spelers vullen **losse wapenslots** uit dezelfde Points-pot.
- **Voorbeelden van builds**:
  - *1 Monster-Gun*: al je Points in Slot 1.
  - *Pure Bommenwerper*: geen gun, maar 2–3 granaat-slots (`Sticky` + `Cluster` + `Instabiel`).
  - *Melee-Ninja*: `Air-Slam` + `Wallrun` + `Slide` + nood-granaat.
  - *Combo-Swapper*: `Giga Rail` op `1` + `Sawed-Off` op `2`.
- **Slot-trade-offs**: extra wapenslots kosten Points; *Trage Wapenwissel* geeft extra Points.

---

## 4. Modular Gun Builder
In plaats van vaste preset-wapens stel je elk wapen modulair samen:

### Fire Modes & Reload
- **Fire Modes**: `Auto (0)`, `Rapid (0)`, `Heavy (0)`, `Scatter (-2)`, `Single-Shot (+3)`.
- **Reload = default**: elk wapen heeft een magazijn en herlaadtijd.
- **Reload Trade-offs**:
  - **No Reload**: oneindig schieten zonder te herladen, maar merkbaar **tragere firerate**.
  - **Reload-Freeze (`+Points`)**: niet kunnen bewegen tijdens herladen.
  - **Micro-Mag (`+Points`)**: piepklein magazijn (2–3 kogels), dus vaker herladen.

### Barrels & Wall-Interaction
- **Door muren schieten is altijd een Trade-off** (nooit gratis):
  - `Standard (0)`
  - `Piercer (-3)` — door dekking schieten (optioneel nadeel: eigen silhouet licht kort op).
  - `Explosive (-4)` — hoge voxel-muursloop & AoE.
  - `Sawed-Off (+3)` — korte afstand & grote spread.
  - `Giga Rail (+2)` — one-shot dwars door elke muur, maar lanceert jezelf keihard weg.

### Skill-Based Aim Styles (Handicaps die Points opleveren!)
- `Center (0)` — normale crosshair in het midden.
- `Right-Offset (+3)` — crosshair zit op de rechterhelft van je scherm (schuin aimen).
- `Focus (+4)` — crosshair vernauwt alleen als je stilstaat of traag beweegt.
- `Sweep (+5)` — crosshair glijdt continu van links naar rechts (timing!).
- `Blink (+6)` — crosshair teleporteert na **elk schot** naar een nieuwe schermpositie met een flash-trail.

### `+X / -Y` Stats (Elke stat is een ruil)
Elke stat verhoogt één eigenschap én verlaagt een andere (`Power`, `Rapid Fire`, `Plating`, `Agility`, `Impact`, `Caliber`).

---

## 5. Granaten (Volledige Granaatbuilds)
- **Basis Granaat (`-3 pts`)**: los wapenslot op cooldown; blaast grote gaten in voxel-muren.
- **Granaat Trade-offs / Mods**:
  - **Lange Lont (`+2`)**: trage 4s-timer — vijanden kunnen wegrennen of de granaat wegschieten.
  - **Sticky (`-2`)**: plakt aan muren en tegenstanders.
  - **Cluster (`-3`)**: splitst in 3 kleinere explosies.
  - **Instabiel (`+3`)**: grotere knal, maar hoge zelfschade (synergie met grenade-jumping / `No Movement`).

---

## 6. Movement Trade-offs
### Movement kopen (kost Points of ingebouwd nadeel)
- **Crouch**: kleinere hitbox (kost Points).
- **Slide**: snelle grond-slide (kost Points of geen reload tijdens sliden).
- **Wallrun**: rennen over verticale muren & wall-jump (kost Points of trager op vlakke grond).
- **Air-Slam (`F`)**: vanuit de lucht direct naar de grond teleporteren met AoE-schokgolf & muursloop (kost Points; kwetsbaar bij missen).

### Binaire Movement Handicaps (geven Points!)
- **Geen Sprong (`+4`)**: springen uitgeschakeld.
- **Geen Achteruit (`+3`)**: `S` uitgeschakeld — je moet omdraaien of committen.
- **Geen Strafe (`+5`)**: `A`/`D` uitgeschakeld — alleen vooruit/achteruit, sturen met de muis.
- **No Movement (`+8–10`)**: normale movement (`WASD` + Jump) volledig uitgeschakeld; je beweegt **uitsluitend via sterk verhoogde gun/granaat-knockback**! (Bizarre synergie met `Air-Slam` als noodrem in de lucht en `No Reload`).

---

## 7. Anti-Cheat & Server-Authoritative Principes
Omdat handicaps op Roblox anders door exploiters omzeild kunnen worden:
1. **Aim Styles (`Right-Offset`, `Sweep`, `Blink`, `Focus`)**: client stuurt alleen zijn kijkrichting (`camLook`); de **server** berekent de exacte schothoek met server-tijd / shot-seed.
2. **Movement Handicaps (`No Jump`, `No Backpedal`, `No Strafe`, `No Movement`)**: de **server** valideert verplaatsingsdelta's tegen kijkrichting en recente server-bevestigde knockback-impulsen.
3. **Reload, Ammo, Granaten, FireRate, 1-HP, Vertraagde Trekker**: 100% server-authoritative.
4. **Pure camera/HUD-handicaps** (zoals *Wild Camera Recoil* of *Blind HUD*): minder goed af te dwingen tegen cheat-overlays → spaarzaam inzetten (lage Points) of vervangen door server-side **schot-spread**.

---

## 8. Gamemodes, Flow & Custom Servers
- **Geen dode wachttijden**: de **Team vs Team**-arena (kill-score, 5-minuten map-reset) fungeert direct als **live wachtrij** voor **1v1 / 2v2 / 3v3**.
- **Blijvende mapschade in duels**: muren blijven tussen rondes door kapot, waardoor je tussen rondes je build wilt aanpassen.
- **Escalatie-mode**: hoe verder de rondes komen, hoe meer Points / trade-off tiers beschikbaar worden.
- **Leaver-fix (team-matches starten altijd)**: nooit een 3v3/4v4 afblazen als iemand niet laadt — het kleinere team krijgt gedeeltelijke Points-compensatie en/of een **underdog-regeling** (nauwelijks rank-verlies bij nederlaag, extra winst/XP bij zege).
- **Custom Servers & Map-Editor**: gratis in-game Server Browser (Roblox `ReservedServer`) met eigen regel-sliders, deelcodes en een veilige **prefab grid map-editor met verplichte spiegel-modus** + report-knop.
