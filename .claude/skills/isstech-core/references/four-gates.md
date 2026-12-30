# De fyra grindarna

Källa: arbetsytans `CLAUDE.md`, avsnittet "THE FOUR GATES" (IssAssist.main). Här
sammanfattat för agenter som inte har den filen; vid skillnad gäller `CLAUDE.md`.

```
 ①  MOCKUP          ②  TESTER          ③  SÄKERHET        ④  RELEASE-NOT
 visad och          varje ny           granskad mot       release.d/<branch>.md
 godkänd INNAN      funktion, sett     hög säkerhets-     för dokumentations-
 implementation     fallera utan fix   nivå               agenten
     └── före ──────────┴──── under ────────┴──── före merge ─────┘
```

## ① Mockup först — före implementationen

- **UI:** en klickbar sida med realistisk exempeldata (aldrig lorem, aldrig ett tomt
  skal). **Publiceras som claude.ai-artefakt och URL:en delas** (ägarens regel
  2026/11/11) — en lokal port-forward eller en fil i podden räcker inte, ägaren måste
  kunna öppna den.
- **API, jobb eller CLI:** gränssnittet plus ett genomräknat exempel — exakt request och
  response som JSON, raderna som skrivs, eller loggraderna och schemat.
- **Schema/migration:** tabellen som den blir, två–tre exempelrader, och vad downgrade
  förlorar.
- **Stoppa och visa.** Godkännande är ett svar, inte ett antagande.
- Spara mockupen i `docs/mockups/<YYYY-MM-DD>-<slug>.<ext>` i repot den hör till och länka
  den från projektets README.

Varför: notifikationscentret byggdes, granskades och driftsattes innan någon såg det —
första anblicken gav en rad ändringar och en hel funktion till, allt som omarbete på
mergad kod.

## ② Tester — varje ny funktion, och testet har fallerat en gång

1. **Se det fallera.** Bryt fixen, kör testet, se rött, återställ. Skriv det i PR:en
   ("5 av 7 fallerar mot den gamla `.values(row)`, verifierat genom att sätta tillbaka
   den").
2. **En kommentar är inget test.** Påstår en kommentar en garanti behöver garantin ett
   test.
3. **Det måste köras i CI.** Öppna körningen och läs siffran. Rapporterat-men-inte-
   tvingande är ingen svag grind utan en frånvarande. Lås verktygsversioner.

Se även [`test-pitfalls.md`](test-pitfalls.md).

## ③ Säkerhetsgranskning — på varje ändring

- **Auth, SAML, token, credentials, RBAC och tenant-avgränsning går alltid till
  säkerhetsagenten före push.** Inte förhandlingsbart.
- Allt annat får en proportionerlig men verklig granskning: vad låter detta en anropare
  göra som den inte kunde förut, och vad händer när indata är fientlig?
- Ekosystemets egna återfall, som granskningen alltid täcker:
  - **En 422 som ekar det avvisade värdet** (FastAPI:s standardhanterare lägger det i
    `input`). Fel får aldrig eka indata.
  - **Avvisningar som skiljer sig åt.** Avvisningar är fasta meningar, byte-identiska
    oavsett orsak, annars blir de ett uppräkningsorakel.
  - **Fail-closed genom konstruktion.** `Depends(...)` på routern, inte per handler.
  - **Logga eller URL-koda aldrig en secret**, och vidga aldrig en behörighet utan att
    diffen visar det.
  - **Vägra hellre än att falla tillbaka** (t.ex. anonymisering utan salt skickar
    ingenting).
- **Rapportera vad granskningen fann även när den inte fann något**, och håll befintliga
  fynd isär från införda.

## ④ Release-not — så att dokumentationsagenten kan dokumentera

- Varje PR lägger till **`release.d/<branch-eller-slug>.md`** och redigerar inte
  `RELEASE.md`. Fragmenten sätts ihop till `RELEASE.md` vid release
  ([`release-process.md`](release-process.md)).
- Grupperat per **release** (`1.6.0`), aldrig per byggnummer.
- Varje post svarar på: **vad det är** (i operatörens ord), **var det är** (sida,
  endpoint + metod, jobb, `values.yaml`-nyckel), **vad som ändrats för dem** (säg rakt ut
  om en standard ändrats), **var detaljerna finns** (länk till
  `docs/projects/<YYYY-MM-DD>-<slug>.md`).
- Allt operatören måste *göra* står i fetstil.
- Ett repo utan `release.d/` än: skriv posten direkt i `RELEASE.md` och säg i PR:en att
  repot behöver `release.d/`.
