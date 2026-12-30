# Tema: isstech-ui-tokens i Dark & Light Mode

Den auktoritativa texten är [`core/isstech-ui/SKILL.md`](../../isstech-ui/SKILL.md)
§2 (mörkt), §2b (gamla namn) och §2c (ljust). Den här filen är ett kort utdrag för den
som bara behöver namnen och mönstret. Vid skillnad gäller isstech-ui.

> **Rättat i v1.2.0 (2026/12/01).** v1.1 angav egna tokennamn med slate-färger i ljust
> läge (v1.1-namn, förbjudna: `--bg-card`, `--text-main`, `--accent-green` m.fl.). Inga sådana
> tokens finns i någon IssTech-produkt; `tools/check-manifest.py` underkänner dem i
> laddade filer.

## Namnen

| Token | Mörkt (referens) | Ljust | Används till |
|---|---|---|---|
| `--bg-base` | `#050806` | `#F4F7F5` | sidans botten |
| `--surface-0` | `#0D1712` | `#FFFFFF` | paneler, toppraden |
| `--surface-1` | `#13201A` | `#EEF3F0` | kort, tabellhuvuden, inputs |
| `--surface-2` | `#1A2D24` | `#E3EAE5` | hover, upphöjt |
| `--surface-3` | `#263B30` | `#D3DDD6` | nedtryckt, mätarspår |
| `--border-subtle` | `#213029` | `#DCE4DF` | hårlinjer, avdelare |
| `--border-default` | `#394C42` | `#C2CEC7` | kort- och panelkanter |
| `--border-strong` | `#6B7A72` | `#7A8A81` | formulärkontroller (3:1) |
| `--text-primary` | `#F5F7F6` | `#0D1712` | rubriker, brödtext |
| `--text-secondary` | `#A8B5AE` | `#3D4B44` | sekundära etiketter |
| `--text-muted` | `#8A9A90` | `#56655D` | textgolvet (4.5:1) |
| `--text-faint` | `#6B7A72` | `#7F8F86` | **aldrig text** — prickar, linjer |
| `--green` | `#4ADE5B` | `#11713A` | handling, fokus, aktiv nav, ok |
| `--green-accent` | `#8AFF9A` | `#0B5A2C` | hover, fokusring |
| `--green-dim` | `#2E8B3B` | `#137333` | stora ytor |
| `--on-green` | `#050806` | `#FFFFFF` | enda tillåtna textfärgen på grönt |
| `--warning` | `#F5B544` | `#8F5300` | varning |
| `--error` | `#F87171` | `#B42318` | fel |
| `--info` | `#A78BFA` | `#6D28D9` | information (violett, inte cyan) |
| `--tint-success/warning/error/info` | 14 % av state-färgen | följer temat | statusbakgrund |
| `--product` | per produkt (§1) | per produkt (§2c) | **bara ordmärket** |

Grönt är ett verb, kulör är ett substantiv (isstech-ui §0).

## Mönstret i en SvelteKit-app

`src/app.html` laddar skriptet blockerande i `<head>`:

```html
<script src="/theme-init.js"></script>
```

`static/theme-init.js` (samma som IssControl och IssCRM kör):

```js
(function () {
	var pref = 'system';
	try {
		var stored = window.localStorage.getItem('isstech-theme');
		if (stored === 'light' || stored === 'dark' || stored === 'system') pref = stored;
	} catch (_e) {
		// Lagring blockerad (privat fönster, policy): följ systemet.
	}
	var light = false;
	if (pref === 'light') light = true;
	else if (pref === 'system') {
		try {
			light = window.matchMedia('(prefers-color-scheme: light)').matches;
		} catch (_e) {
			light = false;
		}
	}
	var root = document.documentElement;
	root.setAttribute('data-theme', light ? 'light' : 'dark');
	root.setAttribute('data-theme-pref', pref);
})();
```

`src/app.css` — mörka tokens på `:root`, ett enda ljust block direkt efter:

```css
:root {
	color-scheme: dark;
	--bg-base: #050806;
	--surface-0: #0D1712;
	/* … hela §2-blocket ur isstech-ui … */
}

:root[data-theme='light'] {
	color-scheme: light;
	--bg-base: #F4F7F5;
	--surface-0: #FFFFFF;
	/* … hela §2c-blocket ur isstech-ui … */
}

body {
	background: var(--bg-base);
	color: var(--text-primary);
}
```

Regler:

- Komponenter namnger bara tokens. Ingen hex/rgb i en komponent; ljus-specifika
  justeringar som tokens inte kan uttrycka skrivs `:global([data-theme='light']) .x`.
- Nyckeln är **`isstech-theme`**, värdena `light | dark | system`. Den skrivs bara vid ett
  klick, så "inget val än" skiljs från "valde ljust".
- Ett test parsar båda blocken: samma namn, varje färgtoken har ett ljust värde, text
  ≥ 4.5:1 och kontroller/fokus ≥ 3:1 mot `--bg-base`, `--surface-0` och `--surface-1`.
- **IssCRM** använder fortfarande de gamla namnen (`--bg`, `--panel`, `--primary` …);
  se isstech-ui §2b. **IssAssist WebGUI** sätter `data-theme="isstech"` /
  `"isstech-light"` eftersom daisyUI använder samma attribut för sina teman.
