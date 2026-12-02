---
repositories:
  - IssTech/issassist-webgui
  - IssTech/issassist-api
  - IssTech/issassist.helm
  - IssTech/issassist-tsm-agent
  - IssTech/issassist-utils
  - IssTech/issassist-docs
name: isstech-issassist-core
description: IssAssist (IssTechs kundprodukt, körs hos kunder) — de fem repona och hur de hänger ihop, stack och exakta kommandon per repo (pnpm för webgui, uv för Python-repona), Helm-chartets riktiga toppnycklar, migrationer, den genererade API-klienten och reglerna som aldrig bryts.
version: 2.2.0
---

# IssAssist Core – Extern Produktarkitektur

## Mål-repositories (GitHub)
Denna skill är auktoritativ för följande kodbaser:
- `IssTech/issassist-webgui`
- `IssTech/issassist-api`
- `IssTech/issassist.helm`
- `IssTech/issassist-tsm-agent`
- `IssTech/issassist-utils`
- `IssTech/issassist-docs`
_IssAssist extern plattformsarkitektur, databas och API. Verifierat 2026/12/01 mot `review`._

IssAssist är IssTechs kundprodukt för backupanalys, återställningsvalidering (restore
tests), kapacitets- och licensrapportering och SLA-efterlevnad (DORA/NIS2) över IBM
Storage Protect, Veeam Kasten och AvePoint. **Standardgrenen (`main`/`master`) körs hos
kunder** — se merge-regeln i `core/isstech-core`. Varje repo har en egen `CLAUDE.md`;
läs den först.

Relaterade skills: [`../tsm-commands`](../tsm-commands/SKILL.md) (varje kommando mot en
Storage Protect-server), [`../licence-pages`](../licence-pages/SKILL.md) (licenssidorna),
[`../build-versioning`](../build-versioning/SKILL.md) (`<release>-<build>`),
[`../create-resource-type`](../create-resource-type/SKILL.md) (nya API-resurstyper),
funktionerna i [`../funktion/SKILL.md`](../funktion/SKILL.md).

## 1. Repona och hur de hänger ihop

| Repo | Vad | Standardgren |
|---|---|---|
| `issassist-webgui` | SvelteKit 2 + Svelte 5 + TypeScript + Tailwind CSS 4 + daisyUI 5 | — |
| `issassist-api` | FastAPI-backend, Python `>=3.14`; ingång `src/issassist/app.py` | `main` |
| `issassist-tsm-agent` | Säkerhetsisolerad gRPC-brygga till IBM Storage Protect | `master` |
| `issassist-utils` | Delat Python-bibliotek: asynkron databasmotor och Alembic-hjälpare, gRPC-generatorn, konfiguration | `master` |
| `issassist.helm` | Helm 3-chartet som **är** produkten: pinnar image-taggarna för api, webGUI och tsmAgent | `master` |

`issassist-api` har `issassist-tsm-agent` och `issassist-utils` som editable
path-beroenden; `issassist-tsm-agent` har `issassist-utils` som git-submodul. Ordning vid
release: komponenterna först, chartet sist (`release-cut`).

## 2. Kommandon

### `issassist-webgui` — **pnpm**, aldrig npm/npx (`packageManager: pnpm@…`)

```bash
pnpm install --frozen-lockfile
pnpm run lint              # prettier --check . && eslint . --max-warnings 260
pnpm run format            # prettier --write .
pnpm run check             # svelte-kit sync && svelte-check --fail-on-warnings
pnpm run test:unit         # vitest run
pnpm run test:integration  # playwright test
pnpm run openapi-sync      # openapi-ts → src/lib/api/*.gen.ts
pnpm run build
```

- **API-klienten är genererad** av `@hey-api/openapi-ts` (`openapi-ts.config.ts`) från
  API:ts `openapi.json`. Kör `pnpm run openapi-sync` efter varje API-ändring; utdata i
  `src/lib/api/` (`client.gen.ts`, `sdk.gen.ts`, `schemas.gen.ts`, `types.gen.ts`,
  `transformers.gen.ts`, `core/*.gen.ts`). **Redigera aldrig `*.gen.ts` för hand.**
- Prettier: tabbar, enkla citattecken, inget avslutande kommatecken, `printWidth: 100`.
- CI (`.github/workflows/checks.yml`) kör lint, check, test:unit och build.
- Rättigheter i UI: `hasPermissions()` i `src/lib/permissions.ts`; grafer med Chart.js
  (`src/lib/chart/Chart.svelte`); listor pagineras med `src/lib/ui/Paginator.svelte`.
- **Runes-migreringen pågår:** matcha filen du redigerar; konvertera inte i förbigående.
- Tema: daisyUI-temana `isstech`/`isstech-light` på `data-theme` (isstech-ui §2c).

### `issassist-api` — **uv**

```bash
uv sync
uv run pytest                 # testerna ligger i src/issassist/tests/
uv run ruff check             # [tool.ruff.lint] select = E4, E7, E9, F, I; CI fäller på fynd
uv run pyright
```

- Routes i `src/issassist/api/v1/`, laddas automatiskt av `api/v1/__init__.py:load_api()`.
- Integrationspaket med egna routes, jobb och modeller: `kasten/`, `avepoint/`, `tsm/`.
- **Migrationer:** en Alembic-migration i `src/issassist/models/migrations/` för varje
  schemaändring (inte i utils). Aldrig för hand.
- `uv sync` bygger `lxml` och `xmlsec` från källkod (`no-binary-package`) och behöver
  `libxml2-dev`, `libxslt1-dev`, `libxmlsec1-dev`, `pkg-config`.
- CI (`.github/workflows/tests.yml`) kontrollerar också att API-beskrivningen
  (`openapi.json`) matchar koden (IA-0016).

### `issassist-tsm-agent` och `issassist-utils` — **uv**

Kommandon, lint- och typverktyg per repo, och vad som skiljer mot arbetsytans
`CLAUDE.md`: [`references/python-repos.md`](references/python-repos.md).

### `issassist.helm`

- **Gating per komponent under riktiga toppnycklar** i `values.yaml`: `global`,
  `aiAnalysis`, `logging`, `support`, `api`, `webGUI`, `tsmAgent`, `pgAdmin`,
  `clusterScoped`, `kastenConnector`, `imageCredentials`,
  `kubernetes-secret-generator`, `superset`. T.ex. `{{ if .Values.tsmAgent.enabled }}`.
  **Det finns ingen `modules:`-nyckel** och inget `.Values.modules.<name>.enabled`.
- Villkorliga subcharts: `condition: <name>.enabled` i `Chart.yaml` (som `superset`).
- Secrets via `secretKeyRef`; cert-manager för intern TLS, kubernetes-secret-generator för
  lösenord. Föredra `imageCredentials.existingSecret` framför användarnamn/lösenord i
  values (som hamnar i klartext i release-secreten).
- Kasten och AvePoint har idag ingen brytare på chart-nivå; de slås på via API:ts egen
  konfiguration. En ny brytare följer Kubernetes-först.

## 3. Regler som aldrig bryts

1. **Migrationer:** varje schemaändring är en Alembic-migration i rätt repos egen
   `models/migrations/`. Aldrig en databas för hand.
2. **Genererad kod redigeras aldrig:** `src/lib/api/*.gen.ts` (webgui) och gRPC-stubbar
   (genereras från Pydantic-scheman av `issassist-utils` `grpc/`). Ändra källan, kör
   generatorn.
3. **API-svar och fel:** varje endpoint har en svarsmodell; fel är strukturerad JSON utan
   traceback; en 422 ekar aldrig det avvisade värdet; avvisningar är fasta meningar
   (t.ex. kontoåterställning avslöjar inte vilka adresser som har konto).
4. **Auth, SAML, MFA och token** (`src/issassist/auth/`) går till säkerhetsagenten före
   push.
5. **Det som lämnar kundens installation** (`dashboard/licences.py`, rapportering till
   IssTech): bara produkter med känd köpt siffra; namn bara om operatören tillåter det
   (`anonymise` är på som standard, HMAC under `IA_REPORTING_SALT`); **utan salt skickas
   ingenting** — aldrig en fallback till namn.
6. **Kubernetes-först:** allt som skiljer mellan installationer går
   `values.yaml` → ConfigMap/Secret → env → konfiguration. API:ts integrationer startas
   idag ovillkorligt i `init_static_config_dep_state`; det finns ingen
   `IA_ENABLED_MODULES` än — anta inte att den finns.
7. **Python-repona:** Python 3.14, bara `uv`, en ändring i `issassist-utils` testas i
   båda konsumenterna ([`references/python-repos.md`](references/python-repos.md)).
8. **Datum** `YYYY/MM/DD` på skärmen. `src/lib/utils.ts` använder ännu
   `toLocaleDateString('sv-SE')` (känd inkonsekvens); ny kod följer regeln.
9. **Release-noter:** en PR lägger till `release.d/<branch>.md` (finns i api, webgui,
   tsm-agent och helm); `issassist-utils` har bara `RELEASE.md` än. Grupperat per
   release (`## 1.6.0`), aldrig per byggnummer.
10. **Helm-chartet (`issassist.helm`) är produktens monteringspunkt:** grindning per komponent under riktiga toppnycklar (ingen `modules:`), `condition: <name>.enabled` för subcharts, `secretKeyRef` alltid, och releaseflödet till Dark Site-paketet. Detaljer: [`../references/helm.md`](../references/helm.md).
11. **Dokumentationen uppdateras alltid före en release.** Före PR:erna `review` → `main` för api, webgui, tsm-agent, utils och helm blir varje komponents `release.d`/`RELEASE.md`-poster (grind ④) `issassist-docs/release-notes/<version>.md`, och berörda sidor i `user-guide/`, `getting-started/` och `integrations/` uppdateras — i en PR i `issassist-docs` som mergas före (eller tillsammans med) releasen. **En release utan sin dokumentations-PR är inte klar.** Detaljer: [`../references/documentation.md`](../references/documentation.md).

