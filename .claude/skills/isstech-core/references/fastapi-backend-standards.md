# FastAPI — basstandard för alla IssTech-backends

Den här filen var i v1.1 (2026/12/01, ägarens tillägg) en ordagrann kopia av
`skills/fastapi` (IssDevs dokument, med `issassist-api`-specifika regler som `Field2` och
FastAPI-versionen). Eftersom kärnan laddas i **varje** repo är den i v1.2.0 smalnad till
reglerna som gäller överallt; de repo-specifika detaljerna finns kvar, i nyaste version,
i [`shared/fastapi`](../../../shared/fastapi/SKILL.md) och laddas per repo av manifestet.
Se `DECISIONS-NEEDED.md` (D3) — ägaren bekräftar eller återställer.

## Gäller i varje FastAPI-tjänst

- **Python 3.14**, `uv` för allt (`uv sync`, `uv run …`). Aldrig `pip` eller `poetry`.
- **Lifespan** (`@asynccontextmanager` via `lifespan=`) för start och stopp, inte
  `@app.on_event`.
- **Pydantic v2** (`model_validate`, `model_dump`). Ett obligatoriskt fält har ingen
  default — skriv inte `Field(...)`.
- **Dependencies som `Annotated[..., Depends(...)]`.** En dependency med `yield` stänger
  resurser efter svaret.
- **Fail-closed: auth-dependencies på routern** (`APIRouter(dependencies=[…])`), inte per
  handler. Att glömma den per route gör routen publik, inte stängd.
- **Varje endpoint har en svarsmodell** — returtyp-annotering, eller `response_model=`
  när det publika schemat skiljer sig från det funktionen returnerar. Genererade klienter
  (WebGUI:s `openapi-sync`) bygger på dem. **Inget `{success, data, error}`-kuvert** —
  ingen IssTech-API har ett.
- **Strukturerade fel**, aldrig en rå traceback eller en tom 500.
- **En 422 ekar aldrig indata.** FastAPI:s standardhanterare lägger det avvisade värdet i
  `input`; ett felklistrat header-värde returnerade en gång en credential i klartext.
- **Avvisningar är fasta meningar**, byte-identiska oavsett orsak (annars är de ett
  uppräkningsorakel).
- **SQLAlchemy 2.0 async**, och **varje schemaändring är en Alembic-migration** i repots
  egen migrationsmapp.
- **SSE** kräver `sse-starlette` (`EventSourceResponse`). Det är ett beroendebeslut per
  repo — lägg inte till det tyst. JSON Lines över `StreamingResponse` behöver inget extra.
- Datum: ISO 8601 på tråden; `business_today()` (Europe/Stockholm) där en dag kan
  ifrågasättas.
- Konfiguration från env-variabler som kommer från `values.yaml` → ConfigMap/Secret
  ([`kubernetes-first.md`](kubernetes-first.md)).

## Per repo (laddas av manifestet)

| Repo | Läs |
|---|---|
| `issassist-api` | `shared/fastapi` + repots `CLAUDE.md` (FastAPI-versionen, `Field2`, httpx → aiohttp) |
| IssControl, IssCRM | repots `CLAUDE.md` och `docs/ARCHITECTURE.md`; `shared/fastapi` för allmänna mönster |
| IssDev (observability) | `shared/fastapi`, `internal-products/isstech-dev/observability` |
