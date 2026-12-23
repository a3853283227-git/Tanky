# Trade-off — Levend Ontwerpdocument

> **Regel voor dit doc:** Bevat uitsluitend **eigen ideeën van de maker** en **ideeën die expliciet goedgekeurd zijn**. Wordt alleen bijgewerkt na expliciete `"go"`.

## 0. Naam-shortlist
- **Trade-off** *(huidige werknaam & repo-naam)*
- **Zero Sum**
- **Give & Take**

---

## 1. Kernvisie & Basisspeler
- **Genre & stijl**: Roblox **First-Person Only Shooter** (geëvolueerd uit het oorspronkelijke 3D arcade tank-idee), **niet realistisch**, strak en kleurrijk (arcade).
- **50/50 Aim & Build/Tactiek**: Weg van saaie Roblox 1v1-shooters waar je snel de aim-skillcap bereikt en elk potje hetzelfde speelt.
- **Zichtbaar lichaam in 1P**: Wanneer je naar beneden kijkt zie je je eigen torso en benen (R6 viewmodel-armen).
- **Kale basisspeler (default)**: Alleen standaard lopen (`WASD`), springen, **Reload** (magazijn + herladen) en schieten.
- **Geen gratis extra's**: Crouch, Slide, Wallrun, Air-Slam en door muren schieten zitten *niet* standaard op de speler — deze moeten allemaal eigen **Trade-offs** worden.
- **Sloopbare dekking/muren**: Muren en dekking zijn sloopbaar (vloer blijft heel voor nu).

---

## 2. Unified Points & Leveling (Nul Power-Creep)
- **Eén Points-budget**: Geen aparte statpoints meer, maar één algemene **Points**-pot om vrij te herverdelen (voor potjes en tussen duelrondes).
- **Kosten & opbrengsten**:
  - Sterke items/abilities **kosten Points** (`-X`).
  - Basisopties kosten **`0` Points**.
  - Handicaps en risicovolle keuzes **geven juist Points** (`+X`).
- **Elke stat is een `+X / -Y` Trade-off**: Elk punt dat je uitgeeft verhoogt X én verlaagt Y (`Power`, `Rapid Fire`, `Plating`, `Agility`, `Impact`, `Caliber`).
- **Permanente progressie (Leveling)**: Door te levelen unlock je nieuwe **Trade-offs** — maar een hoger level geeft **niet automatisch een sterkere build** (eerlijke PvP, bredere gereedschapskist).

---

## 3. Losse Wapenslots (`1`, `2`, `3`...)
- Wapens zitten niet vast in één vaste indeling; je koopt **losse wapenslots** uit dezelfde Points-pot.
- **Geen Gun (`+6 pts`)**: maakt een volledige granaatbuild of melee-build mogelijk.
- **Reload Trade-offs**:
  - **Reload** is de default.
  - **No Reload**: optie om niet te hoeven herladen, in ruil voor een **tragere firerate**.

---

## 4. Modular Gun Builder & Aim Styles
Je stelt je eigen gun modulair samen i.p.v. vooraf gekozen guns:
- **Fire Modes**: `Auto (0)`, `Rapid (0)`, `Heavy (0)`, `Scatter (-2)`, `Single-Shot (+3)`.
- **Barrels** (door muren schieten is altijd een trade-off): `Standard (0)`, `Piercer (-3)`, `Explosive (-4)`, `Sawed-Off (+3)`, `Giga Rail (+2)`.
- **Skill-based Aim Styles (geven Points!)**:
  - `Center (0)` — normale crosshair in het midden.
  - `Right-Offset (+3)` — crosshair op het rechterdeel van je scherm (schuin aimen).
  - `Focus (+4)` — stilstaan of langzaam bewegen maakt crosshair kleiner en nauwkeuriger.
  - `Sweep (+5)` — crosshair beweegt continu van links naar rechts (timen!).
  - `Blink (+6)` — crosshair verspringt na **elk schot** naar een nieuwe schermpositie.
- **Hoog Recoil-optie**: extra recoil als mogelijke trade-off (let op anti-cheat / server-side afdwingbaarheid, zie §8).

---

## 5. Granaten (Volledige Granaatbuilds)
Alle onderstaande granaat-ideeën zijn goedgekeurd voor losse wapenslots:
- **Granaat (`-3 pts`)**: basis explosief op cooldown, blaast gaten in sloopbare muren.
- **Lange Lont (`+2 pts`)**: 4s-timer — vijanden kunnen wegrennen of de granaat wegschieten.
- **Sticky (`-2 pts`)**: plakt aan muren en spelers.
- **Cluster (`-3 pts`)**: splitst in drie kleinere explosies.
- **Instabiel (`+3 pts`)**: extra grote knal, maar volle zelfschade (ook te gebruiken voor grenade-jumps met *No Movement*).

---

## 6. Melee, Fists, Riot Shield & Wallbreak
### Melee (Los Wapenslot)
- **Block vs. Deflect (aparte keuzes)**:
  - **Block**: stopt inkomende kogels bij goede timing.
  - **Deflect** *(hogere level unlock)*: kaatst inkomende kogels gericht terug naar waar je mikt.
  - **Timing-straf (Trade-off)**: als er tijdens je block/deflect geen kogel op je afkomt, ben je **1 seconde kwetsbaar** — lagere movement speed + geen andere movement-optie kunnen gebruiken.
- **Air-Slam Melee**: vanuit de lucht instant naar de grond teleporteren en spelers eronder beschadigen (als Trade-off).
- **Fists**: met je vuisten muren en de grond slaan om te stuiteren en een **speed-boost** te krijgen.

### Tank Build & Riot Shield
- **Riot Shield**: fysiek riot-shield als los wapenslot om een 1P tank-build mee te bouwen.

### Wallbreak (Aparte Keuze)
- **Wallbreak**: losse optie/trade-off die bepaalt of je aanvallen (zoals Fists en wapens) ook muren kapotslaan (zonder Wallbreak stuiteren Fists af zonder je eigen afzetmuur te slopen).

---

## 7. Movement Trade-offs
### Speciale Movement (als Trade-off i.p.v. gratis)
- **Crouch**, **Slide** en **Wallrun** (op zijkanten van muren lopen + wall-jump) worden allemaal eigen **Trade-offs**.

### Binaire Movement Handicaps (geven Points!)
- **Geen Sprong (`+Points`)**: niet kunnen springen.
- **Geen Achteruit (`+Points`)**: `S` uitgeschakeld.
- **Geen Strafe (`+Points`)**: `A`/`D` uitgeschakeld.
- **No Movement (`+Points`)**: geen normale movement mogelijk — je beweegt **alleen via sterk verhoogde knockback van guns/granaten**.

---

## 8. Anti-Cheat & Server-Side Afdwingen
Belangrijk aandachtspunt: pure client-side beperkingen zijn op Roblox makkelijk te exploiteren.
- **Server-side afdwingen**: Aim Styles (server berekent hoek-offset uit kijkrichting + tijd/seed), Movement Handicaps (server controleert verplaatsingsdelta's t.o.v. kijkrichting en recente schot-impulsen), Melee Block/Deflect-vensters & 1s straf, Reload/Ammo, Granaten, FireRate en HP.
- **Client-gevoelige camera-handicaps** (zoals puur visuele camera-recoil): voorzichtig zijn met Points of koppelen aan server-side effecten.

---

## 9. Gamemodes, Flow & Custom Servers
- **Team vs Team = live wachtrij (nul dode wachttijd)**:
  - **Pure chaos / Kill-score**: korte potjes, **map reset elke 5 minuten**.
  - Je spawnt direct in TvT en queued vanuit daar voor **1v1 / 2v2 / 3v3** (met direct rematch / volgende duel na afloop).
- **Escalatie-mode**: hoe verder de rondes gaan, hoe hogere tiers en hoe meer Points/upgrades beschikbaar worden.
- **Team-matches bij leavers (nooit annuleren)**: als iemand niet kan joinen in een 3v3/4v4 begint de game toch, met **Points-overdracht** en/of **minder verlies bij nederlaag en meer winst bij overwinning** voor het kleinere team.
- **Custom Servers met eigen regels**: spelers maken eigen servers met in-game regels/sliders zonder extra moderatie-gedoe.
- **Eigen maps bouwen (vooraf ingevulde prefab-grids)**: bouwen met grote prefabs + **verplichte spiegel-modus** (eerlijke PvP + minimaal misbruikrisico) + report-knop.

---

## 10. Loadout GUI (Interactieve Radar-Polygoon + Weegschaal)
- **De Radar-vorm *is* het menu** (geïnspireerd op de Storage stat-vorm uit *Dig in the Dark*):
  - Eén live vervormende polygoon met klikbare hoeken: **Damage**, **FireRate**, **Speed**, **Defense**, **Knockback**, én **Points** en **Risk/Difficulty** als eigen assen.
  - **Tik op een hoek/stat** → daaronder verschijnen **alleen** de relevante trade-offs (`GEEF +` links / `NEEM -` rechts in compacte 1-regel chips) die die stat beïnvloeden.
  - **Live visuele feedback**: elke trade-off trekt één hoek naar buiten terwijl de tegenhanger (of *Points*) naar binnen zakt, bovenop een vage basis-stippellijn.
- **Mobile-first & Level-filtering**: altijd 2 compacte kolommen naast elkaar (geen mega-lijsten); nieuwe spelers zien op Level 1 een korte lijst die meegroeit met unlocks.
- **Hotbar-preview** onderaan + losse **Admin level-balk** (voor playtesting).
