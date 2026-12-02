# Kubernetes-först

Källa: arbetsytans `CLAUDE.md`, "KUBERNETES-FIRST DESIGN RULE", och "Helm Section".

Varje värde som skiljer mellan installationer flödar genom chartet, i den här ordningen:

> **`values.yaml`-nyckel → ConfigMap (eller Secret) → container-env → applikationens
> konfiguration**

- **Hårdkoda aldrig** en URL, ett värdnamn, en port eller en credential i
  applikationskod, en Helm-mall eller en image.
- **En ny integration eller modul får sin på/av-brytare som `values.yaml`-nyckel**,
  exponerad som env-variabel — inte som en konstant i koden. En ny funktion levereras
  avslagen.
- Gäller lika för Python-tjänsterna och webbgränssnitten: skiljer något mellan en
  kundinstallation och en utvecklardator hör det hemma i `values.yaml`.
- **Secrets:** cert-manager utfärdar intern TLS och kubernetes-secret-generator skapar
  lösenord. Referera alltid via `secretKeyRef`, aldrig ett hårdkodat värde i en mall.
- **IssAssist-chartet (`issassist.helm`)** grindar per komponent under riktiga toppnycklar
  (`global`, `api`, `webGUI`, `tsmAgent`, `pgAdmin`, `clusterScoped`, `imageCredentials`,
  `kubernetes-secret-generator`, `superset`), t.ex. `{{ if .Values.tsmAgent.enabled }}`.
  Det finns **ingen `modules:`-nyckel** — använd den inte ur minnet.
- **Cilium och cert-manager ägs av leverantörens kontroller** på leverantörsklustret:
  konfigurera aldrig om dem och patcha aldrig deras flaggor. Kryptering mellan kluster
  görs med TLS i applikationen.

## Varför ordningen spelar roll vid release

Ett värde som någon patchat direkt i en live-ConfigMap finns inte i repot. Nästa
`helm upgrade` skriver tillbaka repots värde utan varning. Se
[`release-process.md`](release-process.md) — diffa live mot repo före varje release.
