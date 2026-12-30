---
repositories:
  - IssTech/* (Samtliga repon)
name: isstech-core
description: IssTechs gemensamma grundregler för alla repon — de fyra grindarna (mockup, test, säkerhet, release-not), merge-regeln (alla får merga till review; main bara via en review → main-PR som ägaren mergar), datum YYYY/MM/DD, versionsregeln x.y.z-<build> för alla produkter, Kubernetes-först, temat via isstech-ui-tokens, secret hygiene och teknikstacken. Laddas alltid.
version: 1.2.3
---

# IssTech Core

## Mål-repositories (GitHub)
Denna skill är auktoritativ för följande kodbaser:
- `IssTech/* (Samtliga repon)`
_Gäller alla IssTechs projekt och repon._

Kärnan laddas alltid, tillsammans med [`core/isstech-ui`](../isstech-ui/SKILL.md)
(designsystemet) och [`core/secret-hygiene`](../secret-hygiene/SKILL.md). Allt annat
laddas per repo enligt `manifests/skills-manifest.json`.

---

## 1. De fyra grindarna — varje ändring passerar alla fyra

Från arbetsytans `CLAUDE.md` ("THE FOUR GATES"). Varje grind har ett stoppvillkor:
arbetet går inte vidare förrän villkoret är uppfyllt. Detaljer, exempel och varför:
[`references/four-gates.md`](references/four-gates.md).

| | Grind | Stoppvillkor |
|---|---|---|
| ① | **Mockup godkänd innan kod** | Mockupen är publicerad som **claude.ai-artefakt (URL)**, visad, och godkänd med ett svar — inte antaget. Sparas i `docs/mockups/<YYYY-MM-DD>-<slug>.<ext>`. |
| ② | **Ett test per ny funktion, sett fallera** | Testet har körts mot koden utan fixen och blivit rött. Det körs i CI, och siffran CI skriver har lästs. |
| ③ | **Säkerhetsgranskning på varje ändring** | Auth, SAML, token, credentials, RBAC och tenant-avgränsning går till säkerhetsagenten före push. Allt annat får en proportionerlig men verklig granskning. Fynd rapporteras även när de är noll. |
| ④ | **Release-not** | En fil `release.d/<branch>.md` i PR:en. Den sätts ihop till `RELEASE.md` vid release (se [`references/release-process.md`](references/release-process.md)). En funktion som saknar release-not är inte klar. |

---

## 2. Git- och merge-regeln (ägarens beslut 2026/12/01)

- **Alla — människor, Claude Code, agenter och mission-poddar — får merga till
  `review`. Ingen mergar till `main` annat än genom en PR `review` → `main` som ägaren
  mergar.**
- Merga till `review` när de fyra grindarna är uppfyllda och PR:ens obligatoriska
  kontroller är gröna. Ingen pushar, mergar eller öppnar en ändring direkt mot
  `main`/`master` — `main` körs hos kunder. Ägaren taggar `vX.Y.Z` på `main` när
  release-PR:en mergas.
- Två ställen utanför biblioteket hindrar ännu mission-poddar och IssDev-agenter i
  praktiken (IssDev `CLAUDE.md`; home-clusters `managed-settings.json` och launcherns
  `MERGERS`). De ändras i egna produkt-PR:er; tills dess gäller produktens spärr där.
- **En gren per projekt**, kapad från `origin/review` (aldrig från `main`):
  `<type>/<beskrivning>-<YYYYMMDD>`, `<type>` = `bug`, `fix` eller `rfe`. Gren från
  `main` bara för att laga en levererad version.
- **Merga med merge commit**, aldrig squash (README:n länkar till commits). Rebasea
  aldrig en pushad gren — merga in `review` i den i stället.
- **Ingen force-push och aldrig `--no-verify`.**
- Ber ägaren att få se en viss PR först, lämnas just den öppen.

---

## 3. Datum: alltid `YYYY/MM/DD` för människor

`2026/09/29`, med tid `2026/09/29 14:02`. **ISO 8601 på tråden och i databasen**
(`2026-09-29`, RFC 3339). Aldrig `toLocaleDateString()` med webbläsarens locale, aldrig
`<input type="date">`. Ett omöjligt datum (`2026/02/30`) avvisas, rullas aldrig över.
Detaljer och referensimplementationer: [`references/dates.md`](references/dates.md).

---

## 4. Kubernetes-först

Varje värde som skiljer mellan installationer flödar
**`values.yaml` → ConfigMap/Secret → env-variabel → applikationens konfiguration**.
Aldrig en hårdkodad URL, värd, port eller credential i kod, Helm-mall eller image. En ny
integration eller modul får sin på/av-brytare som `values.yaml`-nyckel.
Detaljer: [`references/kubernetes-first.md`](references/kubernetes-first.md).

---

## 5. Visuell profil och tema (Dark & Light Mode)

Designsystemet är [`core/isstech-ui`](../isstech-ui/SKILL.md) och dess tokennamn gäller
överallt: `--bg-base`, `--surface-0..3`, `--border-subtle/default/strong`,
`--text-primary/secondary/muted/faint`, `--green` (+ `--green-accent`, `--green-dim`,
`--on-green`), `--warning`, `--error`, `--info`, `--product`. Mörkt är referensdesignen;
ljust är samma namn med andra värden (isstech-ui §2c).

1. **Bara tokens i komponenter.** Ingen hårdkodad hex/rgb i Svelte- eller CSS-regler.
2. **Attributstyrning:** `data-theme` på `<html>` är alltid det *upplösta* temat
   (`light`/`dark`; IssAssist WebGUI använder daisyUI-temana `isstech`/`isstech-light`).
3. **Persistens:** valet (`light | dark | system`) sparas i `localStorage` under
   nyckeln **`isstech-theme`** — samma nyckel som IssControl och IssCRM använder — och
   skrivs bara vid ett klick. Utan sparat val följer temat `prefers-color-scheme`.
4. **Anti-FOUC:** en blockerande `static/theme-init.js` i `<head>` sätter attributet före
   första målningen. En fil, inte ett inline-skript: CSP:n är `script-src 'self'`.
5. **Mät, titta inte bara:** ett test jämför båda paletterna och kontrastkraven.

Värden och exempel: [`references/theme-tokens.md`](references/theme-tokens.md).

> **IssCRM har inte bytt namn än.** Dess `app.css` definierar fortfarande de gamla
> namnen (`--bg`, `--panel`, `--primary` …, se isstech-ui §2b). Skriv i IssCRM det namn
> filen definierar tills bytet är gjort.

---

## 6. Secret hygiene

Kör `scripts/secret-check.sh --staged` (i [`core/secret-hygiene`](../secret-hygiene/SKILL.md))
före varje commit och utan `--staged` före varje push, i varje repo. Inga secrets i kod,
testfixturer, manifests eller loggar; testfixturer bygger token-former vid körning.

---

## 7. Gemensam teknikstack

- **Backend: FastAPI på Python 3.14** (`requires-python >=3.14` i alla IssTech-repon),
  **`uv`** för allt (aldrig `pip`/`poetry`), SQLAlchemy 2.0 async, Pydantic v2, Alembic
  för varje schemaändring. Varje endpoint har en svarsmodell och strukturerade fel;
  ingen IssTech-API lindar svaren i ett `{success, data, error}`-kuvert.
  Bas: [`references/fastapi-backend-standards.md`](references/fastapi-backend-standards.md).
- **Frontend: Svelte 5 + SvelteKit + TypeScript** (Dashboard är på SvelteKit 3), vitest +
  Playwright. Pakethanteraren följer repot (`pnpm` i IssAssist-repona; IssControls CI kör
  `npm ci`). Runes i ny kod; matcha filen du redigerar.
  Bas: [`references/svelte5-frontend-standards.md`](references/svelte5-frontend-standards.md).
- Teknikskills med repo-specifika detaljer ligger i `shared/` och laddas per repo av
  manifestet (`fastapi`, `sveltekit`, `svelte-5-frontend`, `svelte5-ux`, `svelte`,
  `tailwind-v4-daisyui`).

---

## 8. Release och testfällor

- Hur en release går till (release.d, live-ConfigMap mot repo, en PR per repo, ägarens
  skript): [`references/release-process.md`](references/release-process.md).
- Fällor som redan kostat oss något (draft-PR:er kör inga tester, datumberoende tester,
  `ON CONFLICT … index_where`, Node-version för vitest, testdatabaser, pnpm audit):
  [`references/test-pitfalls.md`](references/test-pitfalls.md).

---

## 9. Versioner: `x.y.z-<build>` i alla produkter (ägarens beslut 2026/12/01)

- Varje bygge rapporterar **`x.y.z-<build>`**. Byggnumret är produktens **egen räknare,
  exakt +1 per bygge** — inte `github.run_number`, som hoppar.
- **Varje mission/issue taggas med den `x.y.z-<build>` den levererades i.**
- **Varje release till `main` höjer versionen:** minor om releasen har någon
  `rfe`/funktion, patch om den bara har `bug`/`fix`, major bara av ägaren. Ägaren taggar
  `vX.Y.Z` på `main` när release-PR:en mergas.
- De interna systemens `1.0.0` räknas som släppt; nästa release höjer därifrån (planen
  att släppa 1.0.0 2027/01/01 är ersatt).
- Räknaren och taggningen byggs i ett IssDev-uppdrag och finns inte än.
  Detaljer och krav: [`references/versioning.md`](references/versioning.md).
