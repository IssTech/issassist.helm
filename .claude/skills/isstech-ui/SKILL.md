---
name: isstech-ui
version: 2.0.0
description: The shared IssTech product UI — tokens, shell layout, and components used identically by IssDev, IssControl, IssAssist and IssCRM. Only the product accent colour differs. Use when building or reviewing any screen in an IssTech product frontend, adding a new product surface, or deciding a colour, spacing or typography question.
---

# IssTech product UI

One layout, one token set, four (and counting) products. A person who learns
one IssTech screen has learned all of them.

**Exactly one thing changes per product: the accent on the second half of the
wordmark.** Everything below is identical everywhere. If you find yourself
wanting a second difference, that is a signal the design is wrong, not that
this skill needs an exception.

**This is isstech-ui 2.0** (frontmatter `version: 2.0.0`). The design has its own
version numbers, separate from the library's and from each product's; every product
declares which one it implements. Definitions, what a product must have to claim each,
and the current table: **§9**. The library owns this skill; a product copies it
byte-identically into `.claude/skills/isstech-ui/` (`tools/check-drift.sh` reports a
deviation) — owner's decision 2026/12/01.

---

## 0. The organising rule — read this before choosing any colour

IssControl's `app.css` states it, and it governs every product:

> **Green is a verb. Hue is a noun.**

- **Brand green means _the system, or you acting on it_** — primary actions,
  focus rings, links, active navigation, live/ok/success. It is **never** an
  identity.
- **A hue means _which thing you are looking at_** — a product, a domain, an
  agent. It is **never** an interactive fill.

Two orthogonal channels, so they cannot compete for meaning. The product
accent introduced by this skill is a **noun**. It appears in the wordmark and
nowhere else. It must not become a button, a focus ring, or an active-tab
underline — those stay green in every product.

**Consequence worth stating plainly:** `IssDev` renders `Dev` in brand green,
so its wordmark and its action colour coincide. That is a historical accident,
not the pattern. Do not reason from it.

---

## 1. The product accent

```css
/* The ONE line that differs between products. */
:root { --product: #4ADE5B; }   /* IssDev */
```

Used in exactly one place:

```svelte
<!-- The spans are on ONE line with no whitespace between them.
     A line break collapses to a space and renders "Iss Dev". -->
<b><span class="w-iss">Iss</span><span class="w-product">Dev</span></b>
```

```css
.w-iss     { color: var(--text-primary); }
.w-product { color: var(--product); }
```

IssDev currently ships this class as `.w-dev`. Rename it to `.w-product` when
touching that file — a per-product class name in a shared shell is the same
mistake as a per-product token name.

| Product | Second word | Accent | Status |
|---|---|---|---|
| IssDev | `Dev` | `#4ADE5B` | **shipped** — brand green, see §0 |
| IssAssist | `Assist` | `#FFB454` | proposed |
| IssControl | `Control` | `#7FD4FF` | **shipped** (ROADMAP.md Phase 382) — set on the shell root, `[data-product='isscontrol']`, because `:root --product` in the shared `app.css` is IssCRM's |
| IssCRM | `CRM` | `#FF8FC7` | proposed |
| IssProtect | `Protect` | `#C9A8FF` | proposed |

Rules for choosing or confirming an accent:

1. **Never inside the green wedge** (OKLCH hue 130–160). That band is reserved
   for the action/state channel in every product. A product accent in it will
   be read as "active".
2. **≥ 7:1 against `--surface-0` (`#0D1712`)**, because it is set as text.
3. **Inside IssControl, check it against the seven domain hues** — `--dev` 203,
   `--orch` 185, `--dev`/`--time` 255, `--finance` 285, `--content` 310,
   `--sales` 352, `--infra` 64. The wordmark is chrome rather than data, so a
   neighbouring hue is tolerable; the *same* hue is not, or the wordmark reads
   as a domain label.
4. The values above marked *proposed* are starting points, not brand
   decisions. Confirm against the 2026 brandbook before shipping.

---

## 2. Tokens — paste this block, change nothing but `--product`

**The names below are canonical.** IssDev already uses them; IssControl uses
different names for the same values and needs the rename in §2b. Pick one set
or the skill is useless the first time somebody pastes a token that does not
exist in the file they are editing.

```css
:root {
  /* Surfaces — near-black with a green cast. Never pure black. */
  --bg-base:       #050806;   /* page ground */
  --surface-0:     #0D1712;   /* panels, the top bar */
  --surface-1:     #13201A;   /* cards, table headers, inputs */
  --surface-2:     #1A2D24;   /* hover, raised */
  --surface-3:     #263B30;   /* pressed, meter tracks */

  /* Borders */
  --border-subtle:  #213029;  /* hairlines, dividers */
  --border-default: #394C42;  /* card and panel outlines */
  --border-strong:  #6B7A72;  /* form controls — WCAG 1.4.11 needs 3:1 */

  /* Text. Use these instead of `opacity` on text: an opacity that looked
     fine on a lighter ground silently drops below 4.5:1 on this one. */
  --text-primary:   #F5F7F6;
  --text-secondary: #A8B5AE;
  --text-muted:     #8A9A90;
  --text-faint:     #6B7A72;  /* NON-TEXT ONLY — 3.22:1, never carries text */

  /* Action and state. Green is a verb (§0). */
  --green:       #4ADE5B;
  --green-accent:#8AFF9A;
  --green-dim:   #2E8B3B;     /* large fills where bright green is loud */
  --on-green:    #050806;     /* the ONLY legal text colour on a green fill */

  --warning: #F5B544;
  --error:   #F87171;
  --info:    #A78BFA;         /* violet, not cyan: cyan/green is the pair
                                 most confused under deuteranopia */
  --tint-success: rgb(74 222 91 / .14);
  --tint-warning: rgb(245 181 68 / .14);
  --tint-error:   rgb(248 113 113 / .14);
  --tint-info:    rgb(167 139 250 / .14);

  --radius-sm: 5px; --radius-md: 8px; --radius-lg: 10px; --radius-pill: 999px;
  --sp-1: .25rem; --sp-2: .5rem; --sp-3: .75rem; --sp-4: 1rem;
  --sp-5: 1.25rem; --sp-6: 1.5rem; --sp-8: 2rem;

  --fs-3xs: .6875rem; --fs-2xs: .75rem; --fs-xs: .8125rem;
  --fs-sm: .875rem;   --fs-md: 1rem;    --fs-lg: 1.25rem;

  --dur-fast: 120ms; --dur-base: 200ms;
  --ease: cubic-bezier(.2, 0, .2, 1);

  /* NO @font-face AND NO WEBFONT FILES. See §6. */
  --font-mono: ui-monospace, "SFMono-Regular", "SF Mono", Menlo, Consolas, monospace;
  --font-sans: system-ui, -apple-system, "Segoe UI", Roboto, sans-serif;

  --product: #4ADE5B;   /* ← the only per-product line */
}
```

---

## 2b. The old names — a rename, not a repaint

**Status 2026/12/01, read from each product's `frontend/src/app.css` on `review`:**
IssDev and IssControl use the canonical names (IssControl renamed in IC-0007 S4).
**IssCRM still uses the old names below** — it was split out of IssControl before the
rename. In IssCRM, write the name its `app.css` defines until IssCRM does the rename
(a `var()` naming a token the file does not define renders the browser default, and
nothing warns). The rename itself is an open decision in the library's
`DECISIONS-NEEDED.md`.

The old and the canonical sets agree on every **value** and disagree on half the
**names**. That is the single thing most likely to waste an afternoon, so it is
written down rather than discovered:

| Canonical | Old name (IssCRM today; IssControl before S4) | Note |
|---|---|---|
| `--bg-base` | `--bg` | same value |
| `--surface-0` | `--panel` | same value |
| `--surface-1` | `--panel-raised` | IssControl is `#14211A`, canonical `#13201A` |
| `--surface-2` / `--surface-3` | *(absent)* | add |
| `--text-primary` | `--text` | same value |
| `--text-secondary` | `--text-muted` | **collides** — IssControl's `--text-muted` is the *second* stop, canonical's is the *third* |
| `--text-muted` | `--text-dim` | |
| `--text-faint` | `--text-faint` | same name, same floor |
| `--border-subtle` | `--border` | |
| `--border-default` | *(absent)* | add |
| `--border-strong` | `--border-strong` | IssControl `#4A7360`, canonical `#6B7A72` |
| `--green` | `--primary` | same value — rename clarifies that it is a state, not a brand slot |
| `--green-accent` | `--primary-hover` / `--focus` | same value |
| `--on-green` | `--primary-ink` | same value |
| `--warning` | `--warn` | |
| `--error` | `--critical` | |

**`--text-muted` is the dangerous row.** It exists in both with *different*
meanings, so a careless find-and-replace silently lightens or darkens every
secondary label instead of failing. Rename it last, and check contrast after.

IssControl's seven domain hues (`--dev`, `--infra`, `--sales`, `--content`,
`--orch`, `--time`, `--finance`) are **not** part of this skill and must not be
copied into other products. They are IssControl's own noun channel.

---

## 2c. Light mode — the same names, a second set of values

**One section, replacing two.** Until 2026/12/01 this skill carried two light-mode
texts: §2c in the library (IA-0019, isstech-issues#478, agreed 2026/11/02, first shipped
in IssAssist 2.0) and §6b in the product copies (ROADMAP.md Phase 394, 2026/10/13,
IssControl and IssCRM). They are merged here. Where they disagreed, the stricter rule
is kept, and the library's `HISTORY.md` (v1.2.0) lists each point.

**Dark stays the reference design.** Light is the same layout, the same components and
the same colour meanings on a light ground: green is still a verb, `--product` is still
only the wordmark. **Same token names, same rules; only the values change.** A component
that names tokens gets light mode for free; one that hard-codes a colour is broken in it.

### Switching

- **`data-theme` on `<html>`, always the *resolved* theme**, never "system":
  `light` or `dark` (IssControl, IssCRM). The IssAssist WebGUI uses its daisyUI theme
  names, `isstech` and `isstech-light`, on the same attribute (`src/routes/styles.css`).
  No attribute means dark.
- **The person chooses System (default), Light or Dark.** System follows
  `prefers-color-scheme`, live. The choice is stored in `localStorage` under
  **`isstech-theme`** with the values `light | dark | system` (IssControl's and IssCRM's
  `STORAGE_KEY` in `src/lib/theme.svelte.ts`), and on the person's own account where
  the product has one. A stored value is only ever written by a click, so "no choice
  yet" stays distinguishable from "chose light". Storage blocked (private window,
  policy) means System.
- **Before first paint:** a blocking `static/theme-init.js` loaded from `<head>` sets
  the attribute, so a person who chose Light never sees a dark frame. **A file, not an
  inline `<script>`**: the CSP is `script-src 'self'`, and a hand-kept hash would drift
  the first time somebody edited a comment. Keep it in step with the theme module
  (same key, same three values, same resolution); `theme.test.ts` runs the file
  against the module.
- **`color-scheme`** is `dark` on `:root` and `light` in the light block, so native
  controls, scrollbars and the date picker follow. Never set it per component.
- **The toggle** is an icon button in the top bar's right-hand group, before
  notifications. It names what it will do (`aria-label="Switch to light mode"`), not
  what is on.

### The values

**One override block**, `:root[data-theme='light'] { … }`, directly after the dark
tokens in `app.css`. Every hex colour token in the dark block has a light value there.
These are the values IssControl ships (`frontend/src/app.css`, "Values are isstech-ui
§2c since IC-0007 S4"); ratios are against `--surface-0` (white).

```css
:root[data-theme='light'] {
  color-scheme: light;

  --bg-base:       #F4F7F5;   /* page ground */
  --surface-0:     #FFFFFF;   /* panels, cards, the top bar */
  --surface-1:     #EEF3F0;   /* table headers, hover, active rail */
  --surface-2:     #E3EAE5;   /* raised, pressed */
  --surface-3:     #D3DDD6;   /* meter tracks */

  --border-subtle:  #DCE4DF;
  --border-default: #C2CEC7;
  --border-strong:  #7A8A81;  /* 3.63:1 on white — form controls */

  --text-primary:   #0D1712;  /* 18.29:1 */
  --text-secondary: #3D4B44;  /*  9.18:1 */
  --text-muted:     #56655D;  /*  6.15:1 — the text floor, as in dark */
  --text-faint:     #7F8F86;  /*  3.40:1 — NON-TEXT ONLY, as in dark */

  --green:        #11713A;    /* 6.09:1 on white, 5.43 on --surface-1 */
  --green-accent: #0B5A2C;    /* hover, active tab, focus ring — 8.36:1 */
  --green-dim:    #137333;    /* large fills */
  --on-green:     #FFFFFF;    /* still the ONLY legal text colour on a green fill */

  --warning: #8F5300;  --error: #B42318;  --info: #6D28D9;   /* all >= 5.7:1 */

  --product: /* per product, see below */;
}
```

### Rules that carry over, and the ones that change

- **`--on-green` flips to white.** Dark text on `#11713A` is unreadable; the rule "one
  legal text colour per green fill" is unchanged, only its value differs per mode.
  `--green-accent` goes *darker* on hover, so it still passes as text.
- **Every product needs a light `--product`, at 7:1 as text** on `--surface-0` *and*
  `--bg-base` — the same floor §1 sets in dark, keeping the hue and dropping the
  lightness. Shipped: IssCRM `#87207B` (8.32:1), IssControl `#075A85` (7.47:1, on
  `[data-product='isscontrol']`). **Exception, by the owner's decision of 2026/11/02:
  IssAssist `#A15C00`** (5.19:1 on white, 4.62 on `--surface-1`) — the 7:1 proposal
  `#7A4300` was rejected as too dark, because on a light ground 7:1 pushes amber into
  brown. Whether that exception becomes the general rule (4.5:1) is an open decision.
  Domain hues (IssControl's noun channel) drop in lightness until they clear 4.5:1.
- **Status tints are tokens:** `--tint-success | warning | error | info`, which
  follow the theme. A component never writes an `rgb(… / 0.14)` literal. Every state
  colour that is set as text clears 4.5:1 on its own tint (measured: green 5.06, amber
  5.17, red 5.40, violet 5.82 on white).
- **Shadows** use `--shadow-color`; a glow is a dark-ground effect, so the light
  `--glow-primary` is a soft green ring instead.
- **Light-only tweaks** that tokens cannot express (an avatar whose lightness is
  computed from a hue, a modal scrim, a white PNG wordmark) go in the component as
  `:global([data-theme='light']) .x { … }` — still tokens or hue math, never a new
  literal.
- **Exempt:** surfaces that are paper in both themes (IssCRM's quote preview and
  branding editor), listed with their reason in the token test.

### Test it, do not eyeball it

A test parses both blocks and fails when their token names differ, when a hex colour
token in the dark block has no light value, when a text token is under 4.5:1, or when
a control or focus token is under 3:1 — on `--bg-base`, `--surface-0` and
`--surface-1`. IssAssist: `src/lib/ui/theme.test.ts`; IssControl:
`themeTokens.test.ts` and `contrast.test.ts`. Copy the test with the palette.

---

## 3. The shell

Two levels of navigation: sections across a sticky top bar, screens down a
196px left rail.

```
┌──────────────────────────────────────────────────────────────┐
│ ◆ IssDev │ Home  Development  IssDev Info  Settings │  ● live │  .top
├──────────┬───────────────────────────────────────────────────┤
│ SECTION  │                                                   │
│ ▸ Screen │  <h1>Screen</h1>                                  │  .shell
│   Screen │  …content, max 1240px…                            │
│   Screen │                                                   │
└──────────┴───────────────────────────────────────────────────┘
```

```svelte
<div class="page">
  <header class="top">
    <div class="wordmark">
      <img src="/branding/logo.png" alt="" class="bot-logo" aria-hidden="true" />
      <b><span class="w-iss">Iss</span><span class="w-product">Dev</span></b>
    </div>

    <nav class="mainnav" aria-label="Sections">
      {#each SECTIONS as sec}
        <button class="mtab"
                aria-current={activeSection.id === sec.id ? 'true' : undefined}
                onclick={() => openSection(sec)}>{sec.label}</button>
      {/each}
    </nav>

    <div class="topright"><!-- status, then one primary action --></div>
  </header>

  <div class="wrap">
    <div class="shell" class:single={activeSection.screens.length <= 1}>
      {#if activeSection.screens.length > 1}
        <nav class="subrail" aria-label="{activeSection.label} screens">
          <div class="sublabel">{activeSection.label}</div>
          {#each activeSection.screens as s}
            <button class="sub-i"
                    aria-current={activeTab === s.id ? 'true' : undefined}
                    onclick={() => activeTab = s.id}>
              <span class="d d-{dot(s.id)}" aria-hidden="true"></span>
              {s.label}
              {#if count(s.id)}<span class="c">{count(s.id)}</span>{/if}
            </button>
          {/each}
        </nav>
      {/if}
      <main class="screen"><!-- one screen --></main>
    </div>
  </div>
</div>
```

**State model.** `activeTab` names a *screen*; derive the section from it.
Never store both — every deep link sets a screen and knows nothing about
sections, and two pieces of state have to be kept in agreement by every future
caller, one of which will forget.

```js
const activeSection = $derived(
  SECTIONS.find((s) => s.screens.some((sc) => sc.id === activeTab)) ?? SECTIONS[0]
);
```

Key CSS:

```css
.top { position: sticky; top: 0; z-index: 20; background: var(--surface-0);
       border-bottom: 1px solid var(--border-subtle);
       display: flex; align-items: stretch; gap: var(--sp-6);
       padding: 0 var(--sp-6); }
.wordmark { display: flex; align-items: center; gap: var(--sp-2);
            padding-right: var(--sp-4);
            border-right: 1px solid var(--border-subtle); }
.wordmark b { font-family: var(--font-mono); font-size: var(--fs-md);
              font-weight: 400; letter-spacing: .02em; white-space: nowrap; }

.mtab { appearance: none; background: none; border: 0;
        border-bottom: 2px solid transparent;
        padding: var(--sp-4) var(--sp-3) calc(var(--sp-4) - 2px);
        font-family: var(--font-mono); font-size: var(--fs-xs);
        color: var(--text-secondary); cursor: pointer; }
.mtab:hover { color: var(--text-primary); }
/* Green, NOT --product: this is an action/state, see §0. */
.mtab[aria-current="true"] { color: var(--green-accent);
                             border-bottom-color: var(--green); }

.wrap  { padding: var(--sp-6) var(--sp-6) var(--sp-8); max-width: 1240px; width: 100%; }

/* `minmax(0, 1fr)` and never `1fr`: a grid track defaults to min-content,
   so one wide table stretches the grid and the page scrolls sideways. */
.shell { display: grid; grid-template-columns: 196px minmax(0, 1fr); gap: var(--sp-6); }
.shell.single { grid-template-columns: minmax(0, 1fr); }
@media (max-width: 820px) { .shell { grid-template-columns: minmax(0, 1fr); } }

.subrail  { display: flex; flex-direction: column; gap: 2px;
            align-self: start; position: sticky; top: 64px; }
.sublabel { font-family: var(--font-mono); font-size: var(--fs-3xs);
            letter-spacing: .1em; text-transform: uppercase;
            color: var(--text-faint); padding: var(--sp-3) var(--sp-3) var(--sp-2); }
.sub-i    { appearance: none; background: none; border: 0;
            border-left: 2px solid transparent; text-align: left;
            padding: var(--sp-2) var(--sp-3); cursor: pointer;
            font-family: var(--font-mono); font-size: var(--fs-xs);
            color: var(--text-secondary);
            display: flex; align-items: center; gap: var(--sp-2);
            border-radius: 0 var(--radius-sm) var(--radius-sm) 0; }
.sub-i:hover { background: var(--surface-1); color: var(--text-primary); }
.sub-i[aria-current="true"] { background: var(--surface-1);
                              border-left-color: var(--green); color: var(--text-primary); }
.sub-i .c { margin-left: auto; font-variant-numeric: tabular-nums;
            font-size: var(--fs-3xs); color: var(--text-faint); }
.sub-i .d { width: 5px; height: 5px; border-radius: 50%; flex: none; }
.d-ok { background: var(--green-dim); }
.d-warn { background: var(--warning); }
.d-err { background: var(--error); }
/* A dot on every row makes the rail a status board nobody reads. A screen
   with nothing to report keeps the slot and shows nothing in it. */
.d-none { background: transparent; }

.screen { min-width: 0; }
```

A rail with **one** item is not rendered — a control that does nothing reads
as broken.

---

## 4. Components

**Screen heading** — mono, `--fs-lg`, weight 400. Every screen's title is mono;
a sans heading makes the section look like a different application.

**Tables** always live in a `.tw` box so wide content scrolls inside itself and
the page body never scrolls sideways:

```css
.tw { overflow-x: auto; border: 1px solid var(--border-subtle);
      border-radius: var(--radius-md); }
table { width: 100%; border-collapse: collapse; font-size: var(--fs-xs); }
th { background: var(--surface-1); font-family: var(--font-mono);
     font-size: var(--fs-3xs); letter-spacing: .09em; text-transform: uppercase;
     color: var(--text-muted); text-align: left; font-weight: 500;
     padding: var(--sp-2) var(--sp-4); white-space: nowrap;
     border-bottom: 1px solid var(--border-subtle); }
td { padding: var(--sp-3) var(--sp-4); color: var(--text-secondary);
     border-bottom: 1px solid var(--border-subtle); vertical-align: middle; }
tbody tr:last-child td { border-bottom: 0; }
tbody tr:hover td { background: var(--surface-1); }
```

**Cards** — `--surface-1`, `--border-subtle`, `--radius-lg`, `--sp-4` padding.
Dim to `.62` opacity for a deliberately inactive item; never hide it. A missing
card reads as a bug, a dimmed one reads as a decision.

**Pills and chips** — mono, `--fs-3xs`, `--radius-pill`, a semantic colour on
its matching `--tint-*`.

**Numbers** — `font-variant-numeric: tabular-nums` anywhere digits line up.

**Identifiers in mono.** Agent ids, model names, endpoints, file paths, hashes,
env vars, SHAs. Prose in sans. This is the rule that makes the products feel
like one product.

---

## 5. Svelte 5

Runes only — `$state`, `$derived`, `$derived.by`, `$effect`. `onMount` is
still correct for async load on mount. No Svelte 4 `$:` anywhere.

All fetches live in `src/lib/api.js` with **relative `/api/…` paths only**.
Never hard-code a host or port; nginx proxies the prefix and a literal breaks
in every environment but the author's.

---

## 6. Hard rules

- **No webfonts, and zero external requests.** No `@font-face`, no Google
  Fonts, no CDN script, no remote image. Typography resolves to platform faces
  through `--font-mono` / `--font-sans`. These products run on customer
  clusters with no egress, where a remote asset renders a blank page that looks
  like our bug — and the property has been security-audited.
- **`--product` is a noun.** Wordmark only. Never a button, focus ring, active
  state or chart series.
- **Green means live / ok / success / acting.** Nothing else may be green.
- **Text colour comes from the ramp, never from `opacity`.**
- **`--text-faint` never carries text.** 3.22:1 — borders and dots only.
- **`--on-green` is the only legal colour on a green fill.**
- **Focus is always visible**: `outline: 2px solid var(--green); outline-offset: 2px`.
- **Respect `prefers-reduced-motion`** — every animation, every transition.
- **Status is a labelled element, never colour alone.** A colour-blind operator
  must lose aesthetics, not information.

---

## 7. Adding a product

1. Copy the §2 token block verbatim into the product's `app.css`.
2. Set `--product` to the product's accent — §1 for the rules.
3. Copy the §3 shell. Change the wordmark's second word and the section list.
4. Nothing else.

If step 4 turns out to be false, say so rather than forking the design: the
divergence is either a bug in this skill or a screen that wants rethinking, and
both are better fixed once here than four times apart.

---

## 8. Review checklist

- [ ] `--product` set; the accent appears **only** in the wordmark
- [ ] Wordmark spans on one line, no whitespace between them
- [ ] Active nav and focus are green, not `--product`
- [ ] Section derived from the screen id, not stored separately
- [ ] Rail hidden when the section has one screen
- [ ] `minmax(0, 1fr)` on the content track
- [ ] Every table inside `.tw`
- [ ] Identifiers mono, prose sans
- [ ] No webfont, no CDN, no remote asset
- [ ] Nothing styled with `opacity` that carries text
- [ ] Focus ring visible on every interactive element
- [ ] Looked at in **both** themes; no hex/rgb literal in a component, and a test measures both palettes (§2c)

---

## 9. Versions — what a product must have to claim one

The design is versioned `MAJOR.MINOR`, independently of the library (`v1.2.3`) and of
each product (`IssControl 1.0.0-<build>`). **Major** = something a product must build to
keep conforming (a new value set, a new required file or test). **Minor** = a new rule
or component a product may adopt without breaking what it has. A third digit in the
frontmatter (`2.0.1`) is wording only and never changes a product's claim.

Since 2026/12/01, **1.0 and 2.0 are two designs, not one inside the other**: 1.0 is
daisyUI's stock look (IssAssist's classic GUI), 2.0 is the IssTech design. A product
claims, per release or mode, the version whose every requirement it meets, judged from
its code on `review`, not from intent. Partial work is listed as a gap, not rounded up.
The claim is recorded per repository as `isstech_ui` in the library's
`manifests/skills-manifest.json` (`null` = the repository has no IssTech product UI), and
`tools/check-manifest.py` refuses an undefined version.

### 1.0 — IssAssist's classic GUI: daisyUI 5 stock themes (redefined 2026/12/01)

**Owner's decision 2026/12/01:** 1.0 is the interface IssAssist 1.5 and 1.6 ship — the
web GUI outside IssAssist Preview. It is daisyUI's design, not this skill's tokens: §0–§8
do not apply to a 1.0 surface, and `shared/tailwind-v4-daisyui` is its rulebook. Read
from `issassist-webgui` on `review` (`9e70c209`, 2026/12/01). To claim 1.0 a product has:

- **Tailwind CSS 4 + daisyUI 5, CSS-first**, with daisyUI's stock themes
  **`light` (default) and `dracula` (prefers-dark)** —
  `@plugin "daisyui" { themes: light --default, dracula --prefersdark; }` in
  `src/routes/styles.css`; `daisyui` `5.7.4` (exact) and `tailwindcss` `^4.3.3` in
  `package.json`;
- **Fira Mono** from the local `@fontsource/fira-mono` package (400 and 700, so the bold
  is the real face) — no remote font;
- **daisyUI semantic classes and colours** for everything (`bg-base-100`, `text-error`,
  `btn btn-primary`, `alert alert-warning`), never a hex literal in a component;
- the rules of `shared/tailwind-v4-daisyui` §1 (no `@tailwind` directives, no reliance on
  `tailwind.config.js`), §3 (semantic slots, status never by colour alone, reduced
  motion, no CDN or remote asset) and §4 (daisyUI pinned, not `latest`).

How the theme is chosen in practice: `themeFor()` in `src/lib/ui/theme.ts` gives
`dracula` when the person chose dark and `light` otherwise, and the layout sets
`data-theme` explicitly — so a person who has not chosen sees `light` ("the old
interface keeps its old default, light"); the CSS `--prefersdark` applies only before
that attribute is set.

### 2.0 — the IssTech design: dark and light under the same tokens (2026/12/01)

**Owner's decision 2026/12/01:** 2.0 is the IssTech design — §0–§8 in dark, plus light
mode as a second value set under the same names (§2c). It is used by every internal
system (IssControl with IssMarketing's code, IssCRM, IssDev, Dashboard) and by IssAssist
Preview, which carries it through the daisyUI bridge themes `isstech` / `isstech-light`
(`shared/tailwind-v4-daisyui` §2). The requirements below are unchanged by the
redefinition of 1.0.

Light mode shipped first in product copies of this skill — IssControl and IssCRM
(ROADMAP.md Phase 394, the former §6b, 2026/10/13) and IssDev's observability frontend
(#659, 2026/10/13) — and separately as the library's §2c (IA-0019, isstech-issues#478,
2026/11/02, IssAssist Preview). The two texts were merged into today's §2c in library
1.2.0 (2026/12/01); **that merged text is 2.0.**

To claim 2.0 a product has, in dark:

- the §2 dark token block — canonical names, or the old names of §2b while that rename
  is pending (IssCRM);
- `--product` set, used only in the wordmark (§1), and green for every action, focus
  and active state (§0);
- the §3 shell: sticky top bar with the sections, 196px rail with the screens;
- no webfont, CDN or remote asset; no `opacity` on text; a visible focus ring (§6);

and, in light (§2c):

- a `:root[data-theme='light']` block with a light value for **every** colour token of
  the dark block — same names (old §2b names allowed while the rename is pending), and
  a light `--product` (7:1, or the documented IssAssist exception);
- `data-theme` on `<html>` set to the **resolved** theme, `light | dark` (IssAssist
  WebGUI: `isstech | isstech-light`), never `system`;
- the person's choice **System / Light / Dark**, stored in `localStorage` under
  **`isstech-theme`** with the values `light | dark | system`, written only by a click;
- a blocking **`static/theme-init.js`** loaded from `<head>` (a file, not an inline
  script), in step with the theme module;
- `color-scheme` per mode on `:root`, the toggle in the top bar's right-hand group, and
  status tints as `--tint-*` tokens;
- **a test on both palettes** that fails on a missing light value, differing names,
  text under 4.5:1 or a control/focus token under 3:1.

**Before 2.0 — history, not a version.** Until 2026/12/01, "1.0" named the shared dark
design alone: §0–§8 without light mode, collected into the library on 2026/10/02
(library commit `a99ea8c`) from the copies IssDev (#626) and IssControl (Phase 327)
adopted on 2026/10/01, with the Dates section (2026/10/06, Phase 357) and IssControl's
accent `#7FD4FF` (2026/10/09, Phase 382) added later without a version change. Every
product that ran it has since gained or been assigned light mode, so no product claims it
now; it is the dark half of 2.0.

**No 2.x line yet.** Between 2026/11/02 and 2026/12/01 the library's §2c draft moved the
light `--product` floor from 7:1 to 4.5:1 and the merge moved it back to 7:1 with the
IssAssist exception, made `theme-init.js` a file instead of "a script" and named the
attribute values `light`/`dark` instead of `<product>-light`. Those reconciled two
drafts of 2.0; no product that ships light mode broke on them, so none is a version.

### Design version per product (2026/12/01, read from `review`)

| Repository | Product version | isstech-ui | Evidence / gap |
|---|---|---|---|
| `IssControl` (also IssMarketing's code) | 1.0.0-&lt;build&gt; | **2.0** | `frontend/src/lib/theme.svelte.ts` (`isstech-theme`, system/light/dark), `static/theme-init.js`, light block in `app.css`, `themeTokens`/`contrast`/`theme` tests, `e2e/theme.spec.ts` |
| `IssCRM` | 1.0.0-&lt;build&gt; | **2.0** | same theme module, `theme-init.js`, light block and tests; still the §2b old token names (rename open) |
| `IssDev` (observability frontend) | 1.0.0-&lt;build&gt; | **2.0** | owner decision 2026/12/01 (every internal system runs the same theme); gaps in the code, to be fixed: key `issdev-theme`, an inline script instead of `theme-init.js`, no palette test |
| `issassist-dashboard` | 1.0.0-&lt;build&gt; | **2.0** | owner decision 2026/12/01; gaps in the code, to be fixed: dark only, no light block, no toggle, no `theme-init.js` |
| `issassist-webgui` | 1.5.0-&lt;build&gt; | **1.0** (1.5, 1.6) · **2.0** (Preview) | owner decision 2026/12/01: 1.5 and 1.6 run 1.0 — stock `light`/`dracula`, Fira Mono, daisyUI semantics (`src/routes/styles.css`); Preview runs 2.0 through `isstech`/`isstech-light`; Preview's gaps: key `themeChoice`, no `theme-init.js` |
| `issassist-api`, `issassist-tsm-agent` | 1.5.0-&lt;build&gt; | — | no UI |
| `issassist-utils` | 0.1.0 | — | no UI (library) |
| `issassist.helm` | chart 1.5.0 | — | no UI |
| `issassist-docs`, `IssMarketing` | — | — | Markdown / README only |
| `homepage`, `homepage-blog`, `homepage-newsletter` | — | — | own palette in `styles.css` (`--bg`, `--green #4dc840`, a webfont), not isstech-ui tokens |

Raising a product's version is the product's project: meet every requirement above,
then change its `isstech_ui` in the manifest in the same library PR that records it.

---

## Dates (added 2026-10-06)

**Dates display as `2026/10/06`** — year, month, day, zero padded,
separated by a forward slash. Set by the owner on 2026-10-06: *"Del av
vårt IssCRM och IssControl Skills standard datum är Svensk
YYYY/MM/DD."*

**That is a display rule and only a display rule.** Every API payload,
database column, log line, URL parameter and `as_of` field stays
`yyyy-mm-dd`. The slash lives between a value and a reader's eye; the
hyphen is what crosses a wire. One function converts in each direction
at that edge — `toDisplay` / `fromDisplay` in
`frontend/src/lib/datetime.ts`, `swedish()` in each backend's
`src/core/swedishdate.py` — and nothing hand-rolls a date anywhere else.

Two traps, both already paid for:

- **`sv-SE` with `{ month, day }` returns `25/08` — day first.** Ask
  `Intl.DateTimeFormat` for *parts* and assemble them in our order. A
  locale's ordering is not ours to inherit.
- **A bare `yyyy-mm-dd` must never go through `new Date()`.** It parses
  as UTC midnight, so west of Greenwich it renders as the day before —
  a closing date one day early, which nobody reports because it looks
  like a typo.

A native `<input type="date">` cannot display this format and cannot
be made to; it also draws its picker glyph in light-mode chrome unless
the page declares `color-scheme`, which is why the icon was invisible
on every dark panel in this app. Use
`frontend/src/lib/components/DateField.svelte` — typed entry plus a
calendar button, ISO in and out.
