# Testfällor

Varje punkt har redan kostat oss något. Gäller utöver grind ② (test per funktion,
sett fallera, körs i CI).

## CI

- **Draft-PR:er kör inga tester.** Sedan CI-kostnadssänkningen 2026/11/12 kör en draft
  inga jobb, och på en PR in i `review` körs bara jobb vars filer ändrats
  (`.github/ci-paths.json`). Öppna som draft medan du pushar, **markera som ready för att
  testerna ska köras**, och läs resultatet innan merge. En grön bock på en draft betyder
  ingenting.
- **Läs siffran CI skriver.** En steg-flagga `continue-on-error: true` fick pyright och
  ruff att "passera" utan att någonsin köras.

## Datum och tid

- **Datumberoende tester går sönder vid månadsskifte.** Ett test som räknar "denna
  månad" eller "senaste 30 dagarna" från `today()` byter fönster den 1:a och fallerar
  utan att koden ändrats. **Skicka in explicita datumfönster** (`start`, `end`, eller
  `now=`) till funktionen under test; anropa aldrig klockan inifrån testet.
- `business_today()` (Europe/Stockholm), inte `date.today()` — podden kör UTC och får
  gårdagens datum i två timmar efter midnatt.

## Postgres

- **`ON CONFLICT … index_where` måste vara literal SQL-text, aldrig ett bundet värde.**
  Med ett bundet värde matchar predikatet det partiella indexet bara så länge Postgres
  planerar specifikt. **Från sjätte körningen** byter asyncpg/Postgres till en generisk
  plan, predikatet matchar inte längre indexet, och insert:en fallerar med
  "no unique or exclusion constraint matching the ON CONFLICT specification". Det syns
  alltså inte i ett test som kör satsen en gång.

  ```python
  stmt.on_conflict_do_update(
      index_elements=["source_table", "source_id"],
      index_where=sql_text("source_table = 'approval_queue'"),  # literal
      set_=...,
  )
  ```

  Testa med minst sju körningar av samma sats (IssControl:
  `test_on_conflict_literal_predicates`).

## Lokala testmiljöer

- **vitest 5 kräver Node 26** (IssControl: `vitest ^5.1.0`, CI och `node:26`-imagen).
  Med en äldre Node fallerar sviten innan första testet; det är inte ett kodfel.
  `issassist-webgui` är på vitest 4 och kör Node 24 i CI — kontrollera repots
  `package.json` innan du byter Node.
- **Lokal testdatabas behöver Alembic för alla tre backends i IssControl:** `backend`,
  `backend-content` och `backend-billing`. Kör `uv run alembic upgrade head` i var och en;
  saknas en saknas dess tabeller och testerna fallerar på något som ser ut som en bugg.
- Kör stora backend-sviter i omgångar med inget annat igång (vitest räknas) — annars
  dödas de för minne och det ser ut som testfel.

## Beroenden

- **`pnpm audit`-undantag gäller högst 31 dagar.** Varje undantag har ett slutdatum
  (`YYYY/MM/DD`) och en anledning; efter 31 dagar ska sårbarheten vara åtgärdad eller
  undantaget förnyat med ny motivering. Ett undantag utan slutdatum är en permanent
  avstängning av grinden.

## Fixturer

- **Skriv fixturer från tråden, inte från normaliseraren.** En fixtur härledd ur koden
  den testar kan bara bekräfta vad koden redan gör.
- **Testfixturer bygger token-former vid körning** (`"gh" + "p_" + secrets.token_hex(18)`),
  aldrig som literal — GitGuardian flaggar formen oavsett kommentar.
- **Mutationskontrollera skydd mot dubbletter:** ta bort skyddet; förblir sviten grön var
  testet dekoration.
