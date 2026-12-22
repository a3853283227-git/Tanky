# Tanky (Roblox Arcade Tank Game)

3D arcade tank PvP met een zichtbare avatar uit het luik, sloopbare blok-muren, rompen met unieke beweegstijlen (zoals Wallclimber & Zweef-romp) en vrij herverdeelbare statpoints.

## Snel starten in Roblox Studio (Rojo)

1. Installeer [Rojo](https://rojo.space/) CLI + de Rojo Roblox Studio plugin.
2. Clone deze repo en start Rojo in de projectmap:
   ```bash
   rojo serve
   ```
3. Open een lege Baseplate in **Roblox Studio**, klik in de Rojo plugin op **Connect** en druk op **Play** (of **Test → Local Server** voor multiplayer).

## Besturing (MVP v1)

- **W / A / S / D**: Rijden (Zweef-romp strafet opzij; Wallclimber klimt automatisch tegen muren op)
- **Muis**: 3D-camera & turret mikken (rechtermuisknop of `Alt` wisselt muis-lock voor menu's)
- **Linkermuisknop**: Schieten (met recoil & sloopbare muren)
- **Spatie**: Springen (met Spring-romp)
- **B**: Open/sluit **Loadout & Statpoints** menu (turret-vorm, romp, turret-type en 15 statpunten live aanpassen)
