---
repositories:
  - IssTech/issassist-webgui
  - IssTech/issassist-api
  - IssTech/issassist.helm
  - IssTech/issassist-tsm-agent
  - IssTech/issassist-utils
name: isstech-issassist-funktion
description: IssAssists funktioner per produktområde — IBM Storage Protect (servrar, klienter, licens, band, restore tests via tsm-agent), Veeam Kasten (översikt, policies, workload-inventering, blueprints, restore tests), AvePoint (backupstatus, licens), Översikt, AI-analys och rapportering till IssTech — med var koden ligger i webgui och api.
version: 2.1.0
---

# IssAssist Funktionsriktlinjer

## Mål-repositories (GitHub)
Denna skill är auktoritativ för följande kodbaser:
- `IssTech/issassist-webgui`
- `IssTech/issassist-api`
- `IssTech/issassist.helm`
- `IssTech/issassist-tsm-agent`
- `IssTech/issassist-utils`
_IssAssists funktioner. Verifierat 2026/12/01 mot `review` (webgui `src/routes/`, api `src/issassist/api/v1/`)._

Regler, kommandon och repo-layout: [`../core/SKILL.md`](../core/SKILL.md). Vad varje
funktion gör för operatören står i respektive repos `RELEASE.md` — läs posten innan du
ändrar en funktion.

## 1. IBM Storage Protect

| Yta | webgui | api |
|---|---|---|
| Operations Center, servrar, klienter/noder | `operations-centers/`, `tsm-servers/`, `clients/[oc_uuid]/[server_name]/[node_id]/` | `tsm.py`, `tsm_agents.py`, paketet `tsm/` |
| Licens (SUR, audit) | `storage-protect/licence/` | `storage_protect_licence.py` |
| Band (Tapes) | `storage-protect/tapes/` | `storage_protect_tapes.py`, `storage_protect_tape_volumes.py` |
| Konfiguration | `config/storage-protect/` | `config.py` |

- **Varje kommando mot en kunds server** och var licenssiffrorna kommer från:
  [`../tsm-commands/SKILL.md`](../tsm-commands/SKILL.md). Fråga-en-gång-regeln: återanvänd
  insamlad data genom ett internt jobb i stället för att köra samma kommando igen.
- Kommandona körs av `issassist-tsm-agent` (gRPC-brygga; Operations Center-klienten i
  `src/tsm_agent/oc/`), aldrig direkt från api eller webgui.
- **Replikerade servrar (ägarens beslut #260, 2026/11/16):** IssAssist summerar varje
  servers egen SUR-siffra och lägger inte till någon replikeringslogik.
- Licenssidornas gemensamma design: [`../licence-pages/SKILL.md`](../licence-pages/SKILL.md).

## 2. Restore tests (återställningsvalidering)

- Gemensamma sidor: `restore-tests/[rt_uuid]/` med `schedules`, `sessions`,
  `subscriptions`; api `restore_tests.py`.
- Storage Protect-restore tests körs av tsm-agent (`src/tsm_agent/restore_testing/`:
  `manager.py`, `session.py`, `run.py`); sessionen läser klientens `dsmerror.log` för att
  förklara ett fel.
- Kasten-restore tests: `kasten/restore-tests/[rt_uuid]/sessions/`; api
  `kasten_restore_tests.py`, paketet `kasten/restore_tests`.

## 3. Veeam Kasten (IssProtect for DevOps)

| Yta | webgui `kasten/…` | api |
|---|---|---|
| Översikt, backupstatus | `overview/`, `backup-status/` | `kasten.py` |
| Policies | `policies/` | `kasten.py`, `kasten/policies.py` |
| Misslyckade åtgärder | `failed-actions/` | `kasten_failed_actions.py` |
| Workload-inventering och blueprints | `workloads/[cluster]/`, `…/blueprint/[draft]`, `…/library/…` | `kasten_inventory.py`, `kasten_blueprints.py` |
| Licens (poäng) | `licence/` | `kasten/points.py` |
| Konfiguration | `configuration/`, `config/kasten/` | `config.py` |

- `kastenConnector` i `values.yaml` (standard `enabled: false`) är en ServiceAccount
  (`issassist-kasten-connector`) som installeras på varje övervakat kluster; workload-
  inventeringen (IA-0031) är read-only och läser aldrig Secrets eller ConfigMaps. Själva
  Kasten-integrationen i API:t har ingen brytare i chartet idag.
- **Licensen räknas i poäng, inte platser** (`kasten/points.py`); poäng och AvePoint-
  platser adderas aldrig, delar aldrig sida och aldrig rad på tråden.

## 4. AvePoint (IssProtect for Cloud)

- webgui `avepoint/overview`, `avepoint/backup-status/[customer_id]`, `avepoint/licence`,
  `config/avepoint`; api `avepoint.py`, `avepoint_backup.py`, paketet `avepoint/`.
- **Spegelprodukter räknas för sig:** Entra ID speglar Microsoft 365 i *antal* men är en
  egen licens; båda rapporteras. En spegel tar sin siffra från källans *effektiva* siffra
  och får aldrig avvika (issassist-api `CLAUDE.md`, "Fleet reporting").

## 5. Översikt, larm och processer

- `overview/` (en översikt per backupprodukt, kvittera problem), `home/`, `alerts/`,
  `processes/` (Stoppa, en lista över allt som kört), `logs/`, `health-check/`;
  api `home.py`, `overview_products.py`, `alert_groups.py`, `acknowledgements.py`,
  `processes.py`, `process_runs.py`, `process_activity.py`.
- Datalagring (retention): `config/retention/`, api `retention.py`.

## 6. AI-analys och IssAssist LLM (bakom Preview)

- `ai-readings/`, `scanner/` (ad hoc-skanner), `knowledge/`, `issassist-llm/`,
  `config/ai-analysis/`; api `ai_analysis.py`, `ai_debug.py`, `issassist_llm.py`,
  `training.py`, paketen `ai_analysis/`, `training/`, `anonymise/`.
- **IssAssist Preview** (`preview.py`, IA-0018) grindar 2.0-funktionerna inklusive den nya
  layouten. Kunder kan slå på den med en varning.
- Det som delas med IssTech för träning är pseudonymiserat; anonymisering utan salt
  skickar ingenting.

## 7. Rapportering till IssTech och support

- `config/reporting/`; api `reporting.py`, `dashboard/licences.py` (`build_licence_payload`
  — samma funktion för förhandsvisningen som för pollningen, så sidan är bevis och inte
  ett påstående). Reglerna: [`../core/SKILL.md`](../core/SKILL.md) §3.5.
- **Rapportering kan vara på och ändå inte skicka något** (ingen dashboard konfigurerad,
  inget salt, inte registrerad) — `/reporting/status/` rapporterar det separat.
- Support: api `support.py` (skicka ett problem till IssTech support).

## 8. Användare, roller och inloggning

`users/`, `roles/`, `groups/`, `config/users`, `config/roles`, `config/saml-sp/…`; api
`auth.py`, `users.py`, `roles.py`, paketet `auth/` (SAML, MFA). **Varje ändring här går till
säkerhetsagenten före push.** Rättigheter i UI med `hasPermissions()`.
