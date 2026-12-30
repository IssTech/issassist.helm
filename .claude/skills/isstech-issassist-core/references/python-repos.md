# IssAssist: Python-repona (api, tsm-agent, utils)

Källa: arbetsytans `CLAUDE.md`, "Python Section", **kontrollerad 2026/12/01 mot varje
repos `pyproject.toml` på `review`** (`gh api "repos/IssTech/<repo>/contents/pyproject.toml?ref=review"`).
Där `CLAUDE.md` och `pyproject.toml` skiljer sig gäller `pyproject.toml`; skillnaderna
står sist.

## Gemensamt

- **Python 3.14.** `uv` och inget annat — aldrig `pip`, aldrig `poetry`. `uv sync` för
  att installera, `uv run <cmd>` för att köra.
- **Ruff-reglerna skiljer per repo — läs repots egen konfiguration.** Anta ingen
  husradlängd eller regeluppsättning.
- **Migrationer:** varje schemaändring får en Alembic-migration i repots egen
  migrationsmapp. Ändra aldrig en databas för hand.
- **Genererad kod redigeras aldrig för hand.** gRPC-stubbar genereras från
  Pydantic-scheman av generatorerna i `issassist-utils` (`src/issassist_utils/grpc/`,
  `code_gen.py`). Ändra schemat, kör generatorn igen.
- Webb- och Svelte-skills laddas inte för tsm-agent och utils (de serverar ingen
  HTTP-API); `shared/fastapi` gäller `issassist-api`.

## Per repo

| | `issassist-api` | `issassist-tsm-agent` | `issassist-utils` |
|---|---|---|---|
| Standardgren | — | `master` | `master` |
| `requires-python` | `>=3.14` | `>=3.14,<3.15` | `>=3.14` |
| Tester | `uv run pytest` | `uv run pytest` (`testpaths = src/tsm_agent/tests`, kör inte utils svit) | `uv run pytest` |
| Lint | `uv run ruff check` — `ruff` pinnad i dev, `[tool.ruff.lint]` väljer `E4, E7, E9, F, I`; CI fäller på varje fynd (IA-0016) | `uv run ruff check` — `ruff==0.15.*`; `ruff.toml` är en **tom fil** (0 byte) = rena Ruff-standarder | ingen `[tool.ruff]`, ingen ruff i dev-gruppen |
| Typer | `uv run pyright` (`[tool.pyright] pythonVersion = "3.14"`) | `uv run pyright` **och** `uv run ty check` (`ty==0.0.*`, `pyright>=1.1.411`) | `[tool.pyrefly]` (`pyrefly` i beroendena); pyright finns inte i dev-gruppen |
| utils som beroende | editable path (`[tool.uv.sources]`) | git-submodul `issassist-utils/`, editable path i `[tool.uv.sources]` | — |

## `issassist-utils` har två konsumenter

`issassist-utils` används av **både `issassist-api` och `issassist-tsm-agent`** som
editable path-beroende. En ändring där har två konsumenters sprängradie: **säg det i
planen och testa båda** (kör båda reposens sviter mot den ändrade utils-commiten), och
merga utils först så att konsumenternas submodul-pin pekar på en commit som finns i
utils `review`.

## Skillnader mot arbetsytans `CLAUDE.md` (att rätta där, inte här)

- `issassist-tsm-agent/CLAUDE.md` säger Python `>=3.14,<3.16`; `pyproject.toml` säger
  `<3.15` (arbetsytans `CLAUDE.md` säger också `<3.15`).
- Arbetsytans `CLAUDE.md` säger att utils körs med `uv run pyright` och att utils
  konsumeras som editable path-beroende "av de andra två". I utils `pyproject.toml` på
  `review` finns ingen pyright i dev-gruppen; typkontrollen som är konfigurerad är
  `pyrefly`. Se `DECISIONS-NEEDED.md`.
