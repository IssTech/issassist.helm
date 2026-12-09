# issassist.helm — chartet är produkten

Källor: arbetsytans `CLAUDE.md` ("Helm Section", "KUBERNETES-FIRST DESIGN RULE") och
`issassist.helm` själv, **kontrollerat 2026/12/01 mot `review`** (`values.yaml`,
`Chart.yaml`, `CLAUDE.md`). Standardgren `master`; arbete sker på grenar från `review`.

## Chartet är produktens monteringspunkt

Helm 3-chart (`apiVersion: v2`, namn `issassist`, `version`/`appVersion` `1.5.0` på
`review`) som driftsätter hela stacken. Det pinnar produktens images i `values.yaml`:
`api.image` (issassist-api), `webGUI.image` (issassist-webgui), `tsmAgent.image`
(issassist-tsm-agent), och paketerar stödimages (postgres, valkey, kubernetes-secret-
generator, `superset`-subchartet). Produktversionen *är* chartet med varje komponent
pinnad exakt (se `release-cut`).

## Grindning per komponent — under riktiga toppnycklar

Toppnycklarna i `values.yaml` på `review`:

| Nyckel | `enabled` | Not |
|---|---|---|
| `global` | — | gemensamt |
| `aiAnalysis` | — | AI-analys (IssAssist 2.0) |
| `logging` | — | |
| `support` | — | |
| `api` | `true` | inkl. `api.issTechConnect` (anslutning till IssTechs Dashboard; `url` default `https://dashboard.int.isstech.io`; `""` eller Dark Site = ingenting renderas, helpern `issassist.issTechConnectUrl`) |
| `webGUI` | `true` | |
| `tsmAgent` | `true` | av = även dess Postgres/Valkey (`templates/dependencies/tsm-agent-*`) |
| `pgAdmin` | `false` | `templates/tools/pgadmin/` |
| `clusterScoped` | — | |
| `kastenConnector` | `false` | |
| `imageCredentials` | — | föredra `existingSecret` (användarnamn/lösenord hamnar i klartext i release-hemligheten) |
| `kubernetes-secret-generator` | — | alltid installerad, ingen condition |
| `superset` | `false` | subchart med `condition: superset.enabled` |

- Mönstret är `{{ if .Values.tsmAgent.enabled }}`
  (`templates/issassist/tsm-agent/deployment.yaml`).
- **Det finns ingen `modules:`-nyckel** och inget `.Values.modules.<name>.enabled` — använd
  det inte ur minnet.
- **Villkorliga subcharts** använder `condition: <name>.enabled` i `Chart.yaml` (som
  `superset`). Subcharts är vendrade under `charts/`; `helm dependency build` hämtar
  ingenting.
- Kasten- och AvePoint-integrationerna i api har ingen egen chart-brytare idag; en ny
  brytare följer Kubernetes-först nedan.

## Secrets

- **cert-manager utfärdar intern TLS** (`templates/certificates/`), **kubernetes-secret-
  generator skapar lösenord och nycklar** (`templates/accounts/`).
- **Alltid `secretKeyRef`**, aldrig ett hemligt värde i en mall eller i ConfigMap.
  `api.issTechConnect.activationCode` är en credential och hör hemma i en Secret.
- `IA_DASHBOARD_SECRET_KEY` (genererad) **måste överleva uppgraderingar** — den krypterar
  anslutningens credential; en ny nyckel tvingar fram ny registrering.
- På leverantörsklustret ägs cert-manager och Cilium av leverantörens kontroller:
  patcha aldrig deras flaggor.

## Kubernetes-först

Varje värde som skiljer mellan installationer flödar **`values.yaml`-nyckel →
ConfigMap (eller Secret) → container-env → applikationens konfiguration**. Ingen URL, värd,
port eller credential hårdkodas i kod, mall eller image. En ny integration eller modul får
sin på/av-brytare som `values.yaml`-nyckel och levereras avslagen. Mer:
`core/isstech-core/references/kubernetes-first.md`.

## Releaseflödet

1. Funktionsgrenar testade och mergade i komponentrepona (till `review`).
2. Höj image-taggarna i `values.yaml` (exakta byggversioner, aldrig flytande taggar —
   se skillen [`build-versioning`](../build-versioning/SKILL.md)).
3. Höj `Chart.yaml` `version` (`X.Y.Z`, aldrig `-<build>`; byggnumret i annotationen `isstech.io/build`) och tagga chartet. Chartet höjer patch för varje levererad komponentfix; en release sätter alla komponenter och chartet till samma version (`versioning.md` §1a).
4. Publicera chartet + offline-paketet för air-gappade **Dark Site**-kunder.

Steg 3–4 sker efter att ägaren mergat `review` → `main`; skillen `release-cut`
(`internal-products/isstech-dev/release-cut`) förbereder och stannar där. Diffa live-
värden (`helm get values`) mot `values.yaml` före varje release
(`core/isstech-core/references/release-process.md`).
