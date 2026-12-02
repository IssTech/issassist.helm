# Releaseprocessen

Lärdomar t.o.m. 2026/12/01. Gäller varje repo; produkternas egen `CLAUDE.md` och
`release.d/README.md` har detaljerna (IssCRM:s är referensen).

```
 PR → review  (med release.d/<branch>.md)
      │  ...fler PR:er, var och en med sitt fragment...
      ▼
 1. diffa live-ConfigMaps mot repot           ← före allt annat
 2. sätt ihop release.d → RELEASE.md, per repo (en PR in i review)
 3. EN pull request review → main per repo
    (IssAssist: dokumentations-PR:en i issassist-docs först)
 4. ägaren kör release-skriptet och mergar
```

## 1. Diffa live-konfigurationen mot repot — före varje release

Ett värde som någon patchat direkt i klustret (`kubectl edit`/`patch` på en ConfigMap
eller Secret) finns inte i repot. Nästa `helm upgrade` eller `kubectl apply` från repot
skriver tillbaka repots värde **utan varning**.

Det hände nästan 2026/11/30–12/01: `ISSMARKETING_MAIL_ENABLED` var live-patchad till
på; releasen hade återställt den till repots värde och stängt av utskicken.

```bash
# per namespace och ConfigMap som releasen rör
kubectl --context <ctx> -n <ns> get configmap <name> -o yaml > /tmp/live.yaml
diff <(yq '.data' /tmp/live.yaml) <(yq '.data' k8s/<path>/configmap.yaml)
# Helm: helm get values <release> -n <ns>  mot  values.yaml
```

Varje skillnad är antingen ett värde som ska in i repot (gör det i en PR **före**
releasen) eller en avsiktlig avvikelse som ska skrivas ner. Aldrig "det löser sig".
Läs Secrets bara som nycklar, aldrig värden.

## 2. Sätt ihop release.d — per repo

- Varje PR in i `review` har lagt till **`release.d/<branch-eller-slug>.md`** och inte
  rört `RELEASE.md`. Två PR:er krockar då aldrig om release-noten.
- Vid release, på en gren från `review`:

  ```bash
  git checkout -b release/assemble-$(date +%Y%m%d) origin/review
  python3 .github/scripts/assemble_release.py --dry-run   # titta först
  python3 .github/scripts/assemble_release.py             # skriver RELEASE.md, tar bort fragmenten
  ```

  Öppna en PR in i `review` med resultatet och merga den.
- CI validerar fragmenten på varje PR och fäller en PR in i `main` så länge ett
  fragment väntar.
- Repon med skriptet idag: IssCRM, IssControl, IssDev. Ett repo utan `release.d/` skriver
  i `RELEASE.md` direkt tills det har satts upp.

## 3. En pull request `review` → `main` per repo

Färdiga projekt mergas till `review` — alla (människor, Claude Code, agenter och
mission-poddar) får merga dit. Till release samlas allt i
**en** PR `review` → `main` per repo — inte en per projekt. Öppna den som ready (inte
draft) så att CI kör hela sviten; en PR in i `main` kör alltid allt.

## 3b. IssAssist: dokumentationen före releasen

Före PR:erna `review` → `main` för `issassist-api`, `issassist-webgui`,
`issassist-tsm-agent`, `issassist-utils` och `issassist.helm`: varje komponents
`release.d`/`RELEASE.md`-poster (grind ④ är indata) blir
`issassist-docs/release-notes/<version>.md`, och berörda sidor i `user-guide/`,
`getting-started/` och `integrations/` uppdateras — i en PR i `issassist-docs` som mergas
före, eller tillsammans med, releasen. **En release utan sin dokumentations-PR är inte
klar.** Detaljer: `external-products/isstech-issassist/references/documentation.md`.

## 4. Ägaren kör release-skriptet och mergar

**Ingen mergar till `main` annat än genom en PR `review` → `main` som ägaren mergar**,
och ägaren taggar `vX.Y.Z` på `main` i samma steg. Ägaren kör release-skriptet (bygger, taggar och
driftsätter i rätt ordning). Agenter och sessioner förbereder: fragment ihopsatta,
live-diff gjord och redovisad, PR:erna öppna med länkar — och stannar där.

Merga en promotions-PR med `gh pr merge <n> --merge`, aldrig `--delete-branch`
(head-grenen är `review`).

## Versionsnummer

Regeln för alla produkter står i [`versioning.md`](versioning.md) (ägarens beslut
2026/12/01): `x.y.z-<build>` där byggnumret är produktens egen räknare, exakt +1 per
bygge; **releasen höjer versionen** — minor om den innehåller någon `rfe`, patch om bara
`bug`/`fix`, major bara av ägaren — och ägaren taggar `vX.Y.Z` på `main` när PR:en i
steg 4 mergas. Ingen PR bumpar ett byggnummer; release-noter grupperas per release,
aldrig per bygge. IssAssists detaljer: skillen `build-versioning`.
