# Versioner — en regel för alla produkter

**Ägarens beslut 2026/12/01. Gäller från och med nu** för IssControl (även IssMarketings
kod, som ligger där), IssCRM, IssDev, IssMarketing, Dashboard, IssAssists komponenter och
chart, och webbplatsens repon där de versioneras. Ingen produkt har en egen variant av
regeln; en produkt-skill som säger något annat är fel och rättas.

## 1. Formatet: `x.y.z-<build>`

Varje bygge av en produkt rapporterar **`x.y.z-<build>`**, t.ex. `1.1.0-58`.

- **`x.y.z`** är releasen — den version som släpps (eller senast släpptes) till `main`.
- **`<build>`** är produktens **eget byggnummer**: exakt **+1 per bygge av den
  produkten**. Det är en räknare som hör till produkten, **inte** `github.run_number`.
  `run_number` räknar också körningar som inte bygger något (överhoppade jobb, avbrutna
  körningar, andra triggers), så numren hoppar och säger inte hur många byggen som finns.
- Bygger ett bygge flera images (t.ex. backend och frontend) bär de samma nummer.
  IssAssists komponenter (`issassist-api`, `issassist-webgui`, `issassist-tsm-agent`,
  `issassist-utils`) och chartet `issassist.helm` följer regeln i §1a.

## 1a. IssAssist: chartet är produktversionen (ägarens beslut 2026/12/01)

- **Chartet `issassist.helm` är IssAssists version.** Det publiceras som `X.Y.Z`, utan
  `-<build>`: i SemVer är `1.6.0-42` en förhandsversion som Helm döljer utan `--devel`.
  Chartets byggnummer står i en annotation i `Chart.yaml`
  (`isstech.io/build: "<n>"`) och i offline-paketets filnamn. Komponenternas images
  behåller `x.y.z-<build>`, och chartet pinnar dem exakt.
- **En minor- eller major-release** (t.ex. `1.6.0`) sätter **alla** `issassist-*`-komponenter
  och chartet till samma version.
- **En buggfix** höjer bara de komponenter som ändrats, och **chartet höjer patch varje
  gång någon komponent levereras**. Komponenternas patchnummer är alltså oberoende;
  chartets patchnummer räknar varje levererad fix.

| Steg | api | webgui | tsm-agent | chart |
|---|---|---|---|---|
| Release 1.6.0 | 1.6.0 | 1.6.0 | 1.6.0 | **1.6.0** |
| Buggfix i api | **1.6.1** | 1.6.0 | 1.6.0 | **1.6.1** |
| Senare buggfix i webgui | 1.6.1 | **1.6.1** | 1.6.0 | **1.6.2** |
| Nästa release med rfe | 1.7.0 | 1.7.0 | 1.7.0 | **1.7.0** |

## 2. Räknarens krav

**Beslutat 2026/12/01; byggs i IssDev-uppdraget <länk läggs till>.** Räknaren och
taggningen av uppdrag finns inte än. Var räknaren ligger bestäms i uppdraget, inte här.
Det som krävs av den:

| Krav | Betyder |
|---|---|
| **Per produkt** | Varje produkt har sin egen räknare; två produkter delar aldrig nummer. |
| **Exakt +1** | Nästa bygge får föregående nummer + 1. Inga luckor av andra skäl än det öppna beslutet nedan. |
| **Monoton** | Numret går bara uppåt — aldrig återställt, aldrig sänkt, inte heller när `x.y.z` höjs. |
| **Aldrig återanvänt** | Två olika images har aldrig samma `x.y.z-<build>`. Ett nummer redigeras aldrig för hand. |

**Öppet:** förbrukar ett misslyckat bygge sitt nummer? Se `DECISIONS-NEEDED.md` D16
(förslag: ett nummer förbrukas först när en image pushas).

Ett handbyggt eller lokalt bygge har inget nummer och rapporterar bara `x.y.z`. Hitta
aldrig på ett: `1.1.0-0` läses som ett riktigt bygge.

Byggnumret står aldrig i `pyproject.toml` eller `package.json` (`1.5.0-42` är ingen
PEP 440-version och paketversionen ska inte ändras per bygge); det sätts av bygget.

## 3. Varje uppdrag taggas med sin version

**Varje mission/issue taggas med den `x.y.z-<build>` den levererades i.** Det är så man
svarar på "finns fixen i den här installationen?" utan att läsa git-historik. Taggningen
byggs i samma IssDev-uppdrag som räknaren. Exakt vilket bygge som räknas som
"levererad i" är öppet: `DECISIONS-NEEDED.md` D17.

## 4. Varje release till `main` höjer versionen

Versionen höjs **vid varje release `review` → `main`**, beräknad ur innehållet sedan
förra taggen:

| Releasen innehåller | Höjning | Exempel |
|---|---|---|
| bara `bug`/`fix` | **patch** | `1.1.0` → `1.1.1` |
| minst en `rfe`/funktion | **minor** | `1.1.1` → `1.2.0` |
| något ägaren kallar brytande | **major — bara ägaren** sätter den, aldrig beräknad | `1.2.0` → `2.0.0` |

Ägaren mergar release-PR:en och **taggar `vX.Y.Z` på `main`** i samma steg. Ingen annan
taggar. Hur releasen skärs: `internal-products/isstech-dev/release-cut`; hur den går till:
[`release-process.md`](release-process.md).

## 5. De interna systemen: `1.0.0` räknas som släppt

IssControl, IssCRM, IssDev, IssMarketing och Dashboard står på `1.0.0`. **Den versionen
räknas som släppt nu**, och nästa release till `main` höjer därifrån enligt §4 (en
release med en `rfe` blir `1.1.0`). **Den tidigare planen att släppa 1.0.0 den
2027/01/01 är ersatt** av detta beslut.

## 6. Var detaljerna finns

- IssAssist (byggarg, `/info/`, staging): `external-products/isstech-issassist/build-versioning`.
- Release-noter grupperas per release (`## 1.2.0`), aldrig per byggnummer.
- Biblioteket självt versioneras separat (`vX.Y.Z`, README), och `isstech-ui` har egna
  designversioner (`core/isstech-ui` §9) — ingen av dem är en produktversion.
