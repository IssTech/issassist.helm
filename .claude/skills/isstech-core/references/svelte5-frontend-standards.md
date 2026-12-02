# Svelte 5 — basstandard för alla IssTech-frontends

Den här filen var i v1.1 (2026/12/01, ägarens tillägg) en ordagrann kopia av
`skills/svelte-5-frontend`, som beskriver **IssControls** frontend (bl.a. "använd
`Modal.svelte`, inte `<dialog>`"). Eftersom kärnan laddas i varje repo krockade den med
`svelte`/`svelte5-ux` i IssAssist WebGUI. I v1.2.0 är den smalnad till reglerna som
gäller överallt; repo-specifika dokument ligger i `shared/` och laddas per repo. Se
`DECISIONS-NEEDED.md` (D3).

## Gäller i varje Svelte-frontend

- **Svelte 5 + SvelteKit + TypeScript** (SvelteKit 2; `issassist-dashboard` är på
  SvelteKit 3). Pakethanterare: följ repot — `issassist-webgui` och
  `issassist-dashboard` kör **`pnpm`**; IssControls CI och Dockerfile kör `npm ci` mot
  `package-lock.json` (en `pnpm-lock.yaml` finns också; se `DECISIONS-NEEDED.md`).
- **Runes i ny kod:** `$state` (`$state.raw` för stora objekt som bara byts ut),
  `$derived`/`$derived.by` för beräkning (aldrig `$effect`), `$props()`, `$effect` bara
  för att nå utanför komponenten. Nycklar på varje `{#each}`.
- **Matcha filen du redigerar.** En fil som fortfarande har `export let`/`<slot>`/`on:click`
  konverteras inte som bieffekt av en annan ändring (arbetsytans `CLAUDE.md`). Blanda
  aldrig `on:`-direktiv och händelseattribut på samma element.
- **Gammalt svar får inte skriva över nytt:** fånga det du frågade efter och jämför innan
  du tilldelar. **Ett avvisat promise lämnar aldrig en laddningsindikator kvar.**
- **`Decimal` kommer som sträng på tråden** (`"9.00"`). Koercera i klientens normaliserare,
  i samma ändring som fältet tillkommer.
- **Tema:** bara isstech-ui-tokens; ingen hex/rgb i en komponent
  ([`theme-tokens.md`](theme-tokens.md)).
- **Datum** visas `YYYY/MM/DD`; ingen `<input type="date">`, ingen
  `toLocaleDateString()` med webbläsarens locale ([`dates.md`](dates.md)).
- **Tillgänglighet:** hela tangentbordet, synligt fokus, `prefers-reduced-motion`,
  status aldrig bara färg, ett `aria-label` som skiljer sig från den synliga texten
  ersätter den (WCAG 2.5.3).
- **Inga externa resurser** (webbfonter, CDN, fjärrbilder) — produkterna kör i kluster
  utan utgående trafik.
- **Tester:** vitest + `@testing-library/svelte` (vitest 5 kräver Node 26; se [`test-pitfalls.md`](test-pitfalls.md)), Playwright för
  integration. Fixturer från tråden, inte från koden som testas. `bind:value` lyssnar på
  `input`, inte `change`.
- **Genererade API-klienter redigeras aldrig för hand** (WebGUI: `pnpm run openapi-sync`
  → `src/lib/api/*.gen.ts`).

## Per repo (laddas av manifestet)

| Repo | Teknikskills |
|---|---|
| `issassist-webgui` | `shared/svelte5-ux`, `shared/sveltekit`, `shared/tailwind-v4-daisyui` |
| IssControl, IssCRM | `shared/svelte-5-frontend` (bl.a. `Modal.svelte` i stället för `<dialog>`), `shared/sveltekit` |
| `issassist-dashboard` | `shared/svelte`, `shared/sveltekit` (det repot installerar idag) |
| IssDev (observability) | `shared/svelte5-ux` |
