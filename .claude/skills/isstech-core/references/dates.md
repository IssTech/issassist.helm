# Datum: `YYYY/MM/DD`

Källa: arbetsytans `CLAUDE.md`, "DATES: ALWAYS `YYYY/MM/DD`", och isstech-ui
"Dates". Ägaren 2026/10/06: *"Del av vårt IssCRM och IssControl Skills standard datum är
Svensk YYYY/MM/DD."*

**Varje datum som visas för en människa, i varje repo, skrivs `2026/09/29`.** Med tid:
`2026/09/29 14:02`. År först, snedstreck, nollutfyllt. Det är entydigt i varje locale och
sorterar rätt som text — `09/01/2026` är 1 september för halva världen och 9 januari för
andra halvan, och siffrorna hamnar på fakturor.

## Tre regler

1. **Aldrig `toLocaleDateString()` med webbläsarens locale, aldrig
   `<input type="date">` eller `type="datetime-local"`.** Båda renderar i
   *webbläsarens* locale och inget attribut ändrar det. Använd ett textfält och tolka det.
2. **Lagra och skicka ISO 8601** (`2026-09-01`, eller en hel RFC 3339-tidsstämpel). Varje
   API-payload, databaskolumn, loggrad, URL-parameter och `as_of`-fält har bindestreck.
   Konvertera i kanten.
3. **Avvisa ett omöjligt datum, rulla aldrig över.** `2026/02/30` är ett fel, inte 2 mars.

## Referensimplementationer

| Repo | Fil | Funktioner |
|---|---|---|
| issassist-dashboard | `frontend/src/lib/dates.ts` | `swedishDate`, `parseSwedishDate` |
| IssControl, IssCRM | `frontend/src/lib/datetime.ts` | `toDisplay`, `fromDisplay` |
| IssControl, IssCRM (backend) | `src/core/swedishdate.py` | `swedish()` |
| IssControl, IssCRM | `frontend/src/lib/components/DateField.svelte` | textinmatning + kalenderknapp, ISO in och ut |

## Två fällor som redan kostat

- **`sv-SE` med `{ month, day }` ger `25/08` — dag först.** Be `Intl.DateTimeFormat` om
  *delar* och sätt ihop dem i vår ordning.
- **Ett naket `yyyy-mm-dd` får aldrig gå genom `new Date()`.** Det tolkas som UTC-midnatt
  och visas väster om Greenwich som dagen innan.

> **Känd inkonsekvens, inte åtgärdad:** `issassist-webgui` `src/lib/utils.ts` använder
> `toLocaleDateString('sv-SE')` (`2026-09-29` med bindestreck). Ny kod följer regeln
> ovan; de gamla anropen är en separat ändring.
