# issassist-docs — dokumentationen uppdateras alltid före en release

Källa: `IssTech/issassist-docs` (`CLAUDE.md`, `mkdocs.yml`, `Dockerfile`,
`.github/workflows/deploy.yml`), kontrollerat 2026/12/01. Standardgren `main`; arbete på
grenar från `review`.

## Vad repot är

IssAssists dokumentation för operatörer och utvecklare. **Bara Markdown — ingen
produktkod och ingen produktkonfiguration.** Publiceringsfilerna (`mkdocs.yml`,
`Dockerfile`, `deploy/`, `k8s/`, `.github/`) är det enda undantaget.

- Byggs med **MkDocs Material**. En push till `main` bygger sajten och driftsätter
  **https://docs.int.isstech.io** (`.github/workflows/deploy.yml`). Därför: `main` nås bara
  genom en PR `review` → `main` som ägaren mergar — en merge till `main` *är* en publicering.

```
README.md          index över alla sidor (blir docs/index.md), "About IssAssist", snabblänkar
release-notes/     operatörens release-noter, en sida per release (t.ex. 1.5.0.md)
getting-started/   förutsättningar, docker-compose, Helm-installation, konfigurationsreferens
user-guide/        översikt, webbgränssnittet, användare, restore-grupper, övervakning
integrations/      IBM Storage Protect, AvePoint, Kasten K10
api/               REST API-referens
development/       systemarkitektur, AI-agentpipeline
```

## Regler

1. **Håll tre ställen i takt.** När en sida läggs till, byter namn eller tas bort: uppdatera
   både `README.md`:s *Contents* **och** `nav` i `mkdocs.yml`. En ny toppmapp behöver
   dessutom en `COPY <mapp>/ docs/<mapp>/`-rad i `Dockerfile` — annars finns den i repot
   men inte på sajten.
2. **Agentskrivet, människoverifierat.** Varje fakta-påstående bär en
   `[TODO: verify]`-markör tills en människa har kontrollerat det mot den aktuella koden i
   rätt modul. Ta bort en markör bara när du faktiskt har kontrollerat påståendet —
   **en sida i taget, aldrig i klump**.
3. **Länka hellre än att upprepa.** Fakta som ändras ofta (beroendepinnar, entry points,
   env-variabler, portar, Python-version) länkas till modulens egen `CLAUDE.md` i stället
   för att skrivas av. Sidor driver isär från produkten eftersom de skrivs från en diff.
4. **Datum** `YYYY/MM/DD`; release-noter grupperas per release, aldrig per byggnummer.
5. **Inga kundnamn**, inga hemligheter, inga interna adresser utöver de publicerade.

## Releaseregeln: dokumentationen före releasen

Före en IssAssist-release (PR:erna `review` → `main` för `issassist-api`,
`issassist-webgui`, `issassist-tsm-agent`, `issassist-utils` och `issassist.helm`):

1. **Indata är grind ④:** varje komponents `release.d/`-fragment (ihopsatta till
   `RELEASE.md`) för releasen.
2. De blir **`issassist-docs/release-notes/<version>.md`** — skrivna för operatören, med det
   operatören måste *göra* i fetstil — och raden läggs till i `README.md` och `mkdocs.yml`.
3. **Berörda sidor uppdateras** i `user-guide/`, `getting-started/` och `integrations/`
   (nya `values.yaml`-nycklar, ändrade standardvärden, nya sidor i gränssnittet).
4. Allt i **en PR i `issassist-docs`, mergad före (eller tillsammans med) releasen.**
   **En release utan sin dokumentations-PR är inte klar.**

Se även `core/isstech-core/references/release-process.md`.

## Kända avvikelser i repots egen `CLAUDE.md` (2026/12/01)

- Den hänvisar till repot som `IssTech/IssAssist-Docs` och till Documentation Agents
  regler i `../../IssAssist-Agents/docs/CLAUDE.md`; repot heter `IssTech/issassist-docs`.
- Den anger Python `>=3.13,<3.14` för tsm-agent; `pyproject.toml` säger `>=3.14,<3.15`.
