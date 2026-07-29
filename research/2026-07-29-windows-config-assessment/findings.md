# windows-config — assessment

Datum: 2026-07-29 · `main` @ `e7d9917` (2026-03-27) · `track-b-office-vm` @ `6c82f81` (2026-07-03)
Randvoorwaarden aangehouden: Windows-first, verse machine, geen handmatige stappen.

---

## Conclusie eerst

**Wat waar is.** Deze repo is niet één ding dat opgeruimd moet worden — het zijn
**twee versies die uit elkaar gelopen zijn**. `main` is wat elke verse machine
krijgt en staat stil sinds 2026-03-27 (v2.6). De branch `track-b-office-vm`
(2026-07-03, v3.0, ongemerged) bevat het werk waarin de belangrijkste structurele
fout al is opgelost: profiel = data in `profiles/*.json`, een `-Silent`-modus, en
een `-Profile` parameter. Die branch is bovendien niet zichtbaar in een verse
kloon van `main`, en de bootstrap-one-liner wijst naar `main`.

Dus: de diagnose "configuratie zit in de code" is juist, maar de aanbeveling
"maak er profielen van" zou ongepast zijn — dat is al gedaan. Het echte probleem
is dat **de fix bestaat en niet uitgeleverd is**, en dat de launcher op die branch
standaard de verkeerde versie van de repo ophaalt (bevinding I2), waardoor hij
in de default-configuratie niet kan werken.

**De twee dingen die tellen:**

1. **Wat je installeert is niet wat je onderhoudt.** De gedocumenteerde start is
   `iex (DownloadString('.../main/start-here.ps1'))`
   (`PS command in Terminal as Admin.txt:1`) — dus een verse machine krijgt
   morgen v2.6 met de vlaggen-in-code, niet de v3.0 waar vier maanden denkwerk
   in zit. Er is geen tag, geen CI, geen release; `main` is tegelijk productie én
   de plek waar geëxperimenteerd wordt (de laatste drie commits op `main` zijn
   niets anders dan booleans omzetten: `e7d9917`, `db8507d`, `c355124`). En op de
   branch zelf zorgt `-Branch "main"` als default (`Invoke-VMConfig.ps1:24`,
   `start-here.ps1:38`) ervoor dat het VM-pad een ZIP van `main` uitpakt en daar
   `-Profile` aan meegeeft — een script dat helemaal geen `param()`-blok heeft
   (`grep '^param(' start-here.ps1` op `main` → geen hits). Dat faalt hard, in de
   default-aanroep.

2. **Falen is onzichtbaar, in beide versies.** Nul foutafhandeling in de hele
   repo: geen `try`/`catch` rond een stap, geen `$ErrorActionPreference`, geen
   `$LASTEXITCODE`-check, geen logging. Beide versies printen onvoorwaardelijk
   `INSTALLATIE VOLTOOID!` in het groen (`main:110`, branch `:189`). Dit is de
   enige grote bevinding die v3.0 *niet* aanpakt — opvallend, want
   `Invoke-VMConfig.ps1` (dezelfde commit) doet het juist wél goed:
   `$ErrorActionPreference = "Stop"` op `:29` en `$LASTEXITCODE`-checks op
   `:81`/`:92`. De discipline is er; hij is alleen niet in het script terechtgekomen
   dat op de doelmachine draait.

**Wat ik zou doen** (geen van de vier breekt Windows-first of "geen handmatige
stappen"):

1. **Lever v3.0 uit, en maak productie een release.** Merge
   `track-b-office-vm` naar `main` en verplaats de bootstrap-URL naar een tag
   (`.../v3.0/start-here.ps1`), met `$Branch`/`$Username` daarvan afgeleid.
   De one-liner blijft één regel; `main` wordt weer een plek waar je iets kunt
   proberen zonder het te publiceren. Fix daarbij eerst I2 — anders lever je een
   VM-pad uit dat in zijn default-aanroep faalt.
2. **Maak falen zichtbaar; kopieer het patroon dat al in de repo staat.**
   Neem `$ErrorActionPreference` + `$LASTEXITCODE`-checks uit
   `Invoke-VMConfig.ps1` over in `start-here.ps1`, wikkel elke stap in een
   `try`/`catch` die het resultaat in een tabel zet, `Start-Transcript` naar
   `C:\Temp\windows-config-<datum>.log`, en print `VOLTOOID` alleen als de tally
   schoon is — met een non-zero exitcode als er iets faalde. Dit is
   randvoorwaardelijk voor `-Silent`: onbeheerd draaien zonder log betekent dat
   niemand ooit weet wat er niet gebeurd is.
3. **Maak de taal-instelling één bron van waarheid — helemaal.** v3.0 loste dit
   op voor Office (het snoeit `nl-nl` uit de XML, branch `:114-127`) maar liet
   dezelfde fout staan voor Windows zelf: `Scripts/set-preferences.ps1` is op de
   branch ongewijzigd en declareert nog steeds zijn eigen
   `$InstallDutch = $true` (`:6`), die later in de run wint. Zie D.
4. **Twee kleine dingen met een slechte prijs/kwaliteitverhouding:** de op een
   build-nummer gepinde ODT-download staat er ook in v3.0 nog
   (branch `:103`), en `Recipes/officesuite.dsc.yaml` is dood én ongeldig (E).
   Een minimale GitHub Action op PR (PSScriptAnalyzer + YAML-schemacheck) had E
   gratis gevonden en zou I2 waarschijnlijk ook hebben gezien.

**Hoe zeker.** A, B, D, E, I zijn hard: aanwijsbaar in de tree en in `git log`,
en niet afhankelijk van Windows om te kloppen. F, H zijn onderbouwd maar deels
inferentie. G is inmiddels **beantwoord** door de branch (het was opzet). Ik heb
de scripts niet kunnen uitvoeren of parseren — zie hieronder en
`open-questions.md`.

---

## Uitvoerbaarheid van deze assessment (zelf een bevinding)

Ik heb het script **niet kunnen draaien of zelfs door een PowerShell-parser kunnen
halen**. Dat is een eigenschap van mijn omgeving, niet van de repo, en het begrenst
alles wat hieronder als "inference" gemarkeerd staat.

- Geen PowerShell beschikbaar: `which pwsh powershell` → leeg;
  `apt-cache policy powershell` → geen kandidaat. Dus geen syntaxcheck,
  geen dry-run, geen PSScriptAnalyzer.
- Uitgaand netwerk is op een allowlist. `raw.githubusercontent.com` mag
  (`curl -w %{http_code}` op de bootstrap-URL → **200**, de bootstrap-keten
  bestaat dus echt), maar:
  - `download.microsoft.com` → `CONNECT tunnel failed, response 403`
  - `github.com` (winget-pkgs manifests) → 403 op alle 9 probes
  - `storeedgefd.dsx.mp.microsoft.com` (de echte winget-bron-API) → 403 op alle
    12 package-ID-probes
  - `aka.ms/configuration-dsc-schema/0.2` → 403

**Gevolg:** geen enkele WinGet-package-ID is geverifieerd en de ODT-URL is niet
getest. Waar ik daarover iets zeg, zeg ik het op grond van de *vorm* van de ID
(een jaartal, een gepind minor-nummer), niet op grond van een lookup.

**Een tweede methodische les, en een echte:** mijn eerste ronde miste de branch
`track-b-office-vm` volledig. `git branch -a` in deze kloon toonde alleen `main`
(plus de assessment-branch); de branch kwam pas boven via de GitHub-API
(`list_branches` → `main`, `track-b-office-vm`). Een verse kloon toont dus niet
waar het werk zit — en dat is precies de ervaring die een overnemer morgen ook
heeft.

---

## Bevindingen

### I. De belangrijkste bevinding: v3.0 bestaat, is niet uitgeleverd, en faalt in zijn default-aanroep

**Hard.**

#### I1 — De fix ligt op een branch die niemand tegenkomt

`git diff --stat origin/main origin/track-b-office-vm`:

```
 Invoke-VMConfig.ps1            |  98 ++++++++++
 Settings/OfficeConfig-Full.xml |  16 ++++
 Settings/OfficeConfig-VM.xml   |  26 ++++++
 profiles/office-full.json      |   9 ++
 profiles/office-vm.json        |   9 ++
 start-here.ps1                 | 183 +++++++++++++++++++-------------
 6 files changed, 289 insertions(+), 52 deletions(-)
```

Wat v3.0 aantoonbaar oplost — dit is goed werk en het hoort niet op een branch te
staan:

- **Profiel als data**: `param([string]$Profile, [switch]$Silent, ...)`
  (branch `start-here.ps1:34-39`), `profiles/office-vm.json`,
  `profiles/office-full.json`. Booleans blijven bestaan als interactieve modus
  (`:47-52`), maar een profiel overschrijft ze (`:67-85`). Vlaggen omzetten hoeft
  dus geen commit meer te zijn.
- **`-Silent`**: `if (-not $Silent) { Read-Host ... }` (`:190`) — lost de
  blokkerende afsluiting op voor onbeheerd draaien.
- **Overslaan wat niet kan werken**: `$usesWinget` (`:89`) en de
  `applyPreferences`-guard (`:164-170`), met de reden erbij: WinGet en HKCU-tweaks
  werken niet zinvol onder SYSTEM (`:87-88`, `:163`).
- **Lokaal bestand krijgt voorrang op GitHub** (`:70-77`, `:106-112`) — de repo
  kan als ZIP op de machine staan en werkt dan zonder netwerk per bestand.
- **Nette JSON-verwerking**: `@()`-guards zodat een lege array geen `$null`-element
  oplevert (`:82-84`).
- **De taalfout voor Office echt opgelost**, inclusief uitleg in het comment:
  "vroeger zat nl-nl hardcoded in de XML -> Office kreeg altijd de NL-taalpack
  bovenop het Engelse pakket, ook als InstallDutch $false was" (`:114-116`),
  en de implementatie snoeit `nl-nl` uit de XML (`:117-127`).

Maar: de bootstrap wijst naar `main` (`PS command in Terminal as Admin.txt:1`),
`main` staat stil sinds 2026-03-27, en de branch is niet gemerged. Sterker nog,
hij is nooit *voorgedragen*: `list_pull_requests` (state=all) → `[]`, er is nooit
een PR geopend in deze repo, en `list_tags` → `[]`, er bestaat geen enkele tag.
Er is dus geen release, geen review-moment en geen rollback-punt. *inference:*
een overnemer die morgen de gedocumenteerde one-liner draait krijgt v2.6 en zal
nooit vermoeden dat v3.0 bestaat — de branch is in een verse kloon niet zichtbaar
(zie de methodische noot hierboven).

#### I2 — `Invoke-VMConfig.ps1` haalt standaard een repo-versie op die zijn eigen argumenten niet kent

Dit is een concrete bug, geen stijlkwestie.

- `Invoke-VMConfig.ps1:24` → `[string]$Branch = "main"` (default).
- `:40` → `$zipUrl = "https://github.com/$Username/windows-config/archive/refs/heads/$Branch.zip"`
- `:53` → het bootstrap-script op de VM roept aan:
  `& (Join-Path $root 'start-here.ps1') -Profile '$Profile' -Silent -Username '$Username' -Branch '$Branch'`
- Maar `start-here.ps1` op `main` heeft **geen `param()`-blok**:
  `grep -n '^param(' start-here.ps1` op `main` → geen hits (exit 1).

*inference (PowerShell-semantiek, hoge zekerheid):* een `.ps1` zonder `param()`
die met `-Profile` wordt aangeroepen faalt met "A parameter cannot be found that
matches parameter name 'Profile'". De launcher werkt dus alleen als je expliciet
`-Branch track-b-office-vm` meegeeft — precies wat de voorbeelden in de header
(`:15-16`) **niet** doen. Zodra de branch gemerged is verdwijnt dit probleem van
zelf; tot die tijd is het VM-pad in zijn gedocumenteerde vorm kapot.

Bijkomend: `[string]$Profile` als parameternaam schaduwt de automatische
PowerShell-variabele `$PROFILE` (branch `start-here.ps1:35`,
`Invoke-VMConfig.ps1:22`). Werkt in de praktijk, maar het is precies het soort
ding dat PSScriptAnalyzer aanmerkt. Niet geverifieerd — geen PowerShell
beschikbaar. Een naam als `-ProfileName` kost niets.

### A. `main` is productie; configuratie en code zitten in hetzelfde bestand

**Hard.** (Geldt voor `main` = wat uitgeleverd wordt; op de branch grotendeels
opgelost, zie I1.)

- Bootstrap: `PS command in Terminal as Admin.txt:1` —
  `iex ((New-Object System.Net.WebClient).DownloadString('https://raw.githubusercontent.com/JoostvanBerkum/windows-config/main/start-here.ps1'))`.
  Geen tag, geen commit-pin, geen integriteitscheck.
- Alle vervolg-resources komen van dezelfde branch: `start-here.ps1:36`
  (`$branch = "main"`), gebruikt op `:47`, `:87`, `:103`.
- Profielkeuzes staan in de engine: `start-here.ps1:28-33` en `:35` (`$username`).
- De laatste drie commits op `main` zijn uitsluitend vlaggen omzetten:

  ```
  e7d9917 Change Personal recipe flag to false
  -$Personal     = $true      +$Personal     = $false
  db8507d Enable Personal and update configuration options
  c355124 Enable Dutch language and additional features
  ```

- Geen CI, geen releases, geen review: `ls -a .github` →
  `No such file or directory`; `list_tags` → `[]`; `list_pull_requests`
  (state=all) → `[]`. Elke commit in de geschiedenis is direct op een branch
  geland, en `main` is de enige branch waar de bootstrap naar kijkt.
- Fix-forward-patroon: 19 van de 38 commits raken `start-here.ps1`, waarvan zes
  achter elkaar met de titel `Update start-here.ps1` (`37491cc`, `bb320ae`,
  `3764fa6`, `e22b56d`, `db8003f`, `298fc4d`), plus
  `252af1b "Adjusted StartHere further bulletprofing"` en `82466a9 "Bugfixes"`.
  38 commits over 6 kalenderdagen (2026-01-01, 01-14, 01-15, 02-09, 02-10, 03-27).

**Voor een overnemer:** `$username = "JoostvanBerkum"` (`:35`) betekent dat een
fork op twee plekken aangepast moet worden — de variabele én de URL in het
`.txt`-bestand (`:1`), die de variabele niet gebruikt. Vergeet je de tweede, dan
haalt je verse machine stil de configuratie van de oorspronkelijke eigenaar op.
v3.0 maakt `$Username` een parameter (`:37`) maar de `.txt` blijft ongewijzigd,
dus dit blijft staan.

### B. Geen foutafhandeling, geen logging, altijd "VOLTOOID"

**Hard. Geldt voor beide versies — de enige grote bevinding die v3.0 niet raakt.**

- `grep -rniE 'try|catch|ErrorAction|LASTEXITCODE|\$\?|Requires|IsInRole|Administrator|exit '`
  over de `.ps1`-bestanden op `main` geeft **één** hit, en dat is een
  commentaarregel (`start-here.ps1:12`).
- `grep -rniE 'Start-Transcript|Out-File|Tee-Object'` → **geen hits**. Geen log,
  in geen van beide versies.
- `main:110-111` en branch `:189-190` printen `INSTALLATIE VOLTOOID!` (groen)
  onvoorwaardelijk. Op de branch is de `Read-Host` wel achter `-not $Silent`
  gezet, maar de onvoorwaardelijke succesmelding niet aangepast.
- Exitcodes van winget worden nooit gelezen: `main:68`, `:106`;
  branch `:143`, `:186`.
- `main:88` / branch `:167`:
  `Invoke-RestMethod -Uri $prefScript | PowerShell -ExecutionPolicy Bypass`
  zonder `try`. Bij default `$ErrorActionPreference = 'Continue'` schrijft een
  mislukte download een rode error en gaat het script **door**.
- De branch bevat wél de goede reflexen — maar alleen in het script dat op de
  *operator*-machine draait: `Invoke-VMConfig.ps1:29`
  (`$ErrorActionPreference = "Stop"`), `:37` (`throw` als `az` ontbreekt),
  `:81` en `:92` (`if ($LASTEXITCODE -ne 0) { throw ... }`). De twee helften van
  dezelfde commit hebben tegengestelde standaarden.

*inference:* het concrete faalscenario is een branch- of bestandsrename. Dan geven
`:87` (preferences), `:47` (Office-XML) en `:103` (recepten) alle drie een 404 —
drie van de vier stappen doen niets, en de gebruiker ziet een groene "VOLTOOID"
op een machine met alleen de vier apps uit stap 0. Zonder transcript is achteraf
niet vast te stellen wát er niet gebeurd is. Onder `-Silent` op een VM (v3.0) is
dat scenario erger: er is dan niet eens iemand die het scherm ziet.

### C. Vereist Administrator, controleert het nergens

**Hard. Geldt voor beide versies.**

- Het script zegt zelf dat het admin nodig heeft: `main:12-13`, branch `:17-18`.
- En het heeft het echt nodig: `main:60-61` / branch `:136,139`
  (`Set-WinHomeLocation -GeoId 176`, `winget configure --enable`) zijn
  machine-scope operaties.
- Er is geen `#Requires -RunAsAdministrator` en geen
  `WindowsPrincipal`/`IsInRole`-check (zelfde grep als B).
- De gedocumenteerde bootstrap elevate ook niet:
  `PS command in Terminal as Admin.txt:1` zet alleen
  `Set-ExecutionPolicy Bypass -Scope Process` en TLS 1.2; de admin-eis zit
  uitsluitend in de bestandsnaam.

*inference:* zonder elevatie faalt `Set-WinHomeLocation`, gaat het script door (B),
en eindigt het alsnog groen. Op de branch staat `Set-WinHomeLocation` zelfs
buiten de `$usesWinget`-guard (`:136`), dus het VM-profiel dat expliciet
"geen WinGet" wil raakt die machine-scope call nog steeds.

### D. `$InstallDutch` is twee keer gedeclareerd; de vlag verliest van een hard-coded `$true`

**Hard dat er twee declaraties zijn; inference over de netto eindtoestand.
Nog steeds waar op de branch.**

Twee onafhankelijke declaraties van dezelfde instelling:

- `start-here.ps1:28` (`main`) / branch `:47` → `$InstallDutch = $true`
- `Scripts/set-preferences.ps1:6` → `$InstallDutch = $true` (hard-coded)

En het taal/keyboard-blok staat twee keer, bijna letterlijk identiek:

- `main:74-83` / branch `:150-161` (stap 1) — `New-WinUserLanguageList`,
  `InputMethodTips` op `0409:00020409`, optioneel `nl-NL` met `0413:00020409`,
  `Set-WinUserLanguageList -Force`
- `Scripts/set-preferences.ps1:26-43` (stap 2) — hetzelfde, maar met zijn eigen
  vlag van `:6`

Stap 2 loopt ná stap 1 (`main:88` / branch `:167`) en past de lijst opnieuw
geforceerd toe. *inference:* daarmee wint de hard-coded `$true` uit
`set-preferences.ps1:6`, en heeft `$InstallDutch = $false` zetten **geen netto
effect op taal en toetsenbord** — Nederlands komt er alsnog bij. De vlag lijkt te
werken en doet niets.

**Wat dit scherp maakt:** v3.0 herkent exact deze fout, maar alleen in zijn
Office-variant. Het comment op branch `:114-116` beschrijft hem woordelijk
("ook als InstallDutch $false was") en `:117-127` lost hem op door `nl-nl` uit de
XML te snoeien. `Scripts/set-preferences.ps1` is op die branch echter
**ongewijzigd** (`git diff --stat origin/main FETCH_HEAD -- Scripts/set-preferences.ps1`
→ leeg). Het symptoom is dus op één plek verholpen en de oorzaak — twee bronnen
van waarheid waarvan de tweede wint — staat op de andere plek nog. En juist in
`profiles/office-vm.json` is `"installDutch": false` de bedoeling, dus dit pad
wordt in v3.0 actief gebruikt.

Bijkomend: `main:88` / branch `:167` pipet een gedownloade string naar
`PowerShell` (Windows PowerShell 5.1 via stdin), niet naar een bestand.
`-ExecutionPolicy Bypass` doet daar niets — er is geen script-bestand om beleid op
toe te passen — en de flag suggereert een bescherming die er niet is. Dit is
tevens een tweede PowerShell-host binnen dezelfde run, waardoor de variabelen van
de parent per definitie niet meereizen: de directe oorzaak van de dubbele
declaratie hierboven.

### E. `Recipes/officesuite.dsc.yaml` is dood én ongeldig

**Hard. Ongewijzigd op beide branches.**

- Niet gerefereerd: `grep -rn 'officesuite' . --exclude-dir=.git` → alleen het
  bestand zelf. De recepten-map in `main:94-99` bevat `business`, `dev-tools`,
  `personal`, `spotify`; op de branch komen recepten uit het profiel (`:182-187`)
  en `officesuite` staat in geen enkel profiel.
- Ongeldig als WinGet-configuratie: `configurationVersion` **ontbreekt**
  (`yaml.safe_load` over alle recepten: business `0.2.3`, dev-tools `0.2.1`,
  personal `0.2.6`, spotify `0.1.0`, officesuite `MISSING`). Het veld is verplicht
  in schema 0.2; dit bestand zou dus falen als iemand het weer aansluit.
- Achterhaald door code, niet opgeruimd: `main:41-55` (`Install-OfficeCustom`,
  ODT) verving het, zichtbaar in de eigen versiegeschiedenis — `:17` "2.5:
  Toegevoegd AOfficeSuite recept optie" en `:16` "2.6: Toegevoegd functie voor
  aangepaste Office installatie". Beide op dezelfde dag toegevoegd (`81afd0a`,
  2026-01-14) en sindsdien niet meer aangeraakt.

Goedkoopste bevinding van het rapport, en precies het type dat een
YAML-schemacheck in CI automatisch had gevonden.

### F. Pins die gaan roesten

**Vorm is hard; of ze vandaag al gebroken zijn kon ik niet testen (403's).**

- **ODT-download op een build-nummer**: `main:46` en — nog steeds — branch `:103`,
  `.../officedeploymenttool_17328-20162.exe`. Microsoft rouleert deze
  download-URL's per release. *inference:* dit is de meest waarschijnlijke eerste
  breuk, en door B faalt hij stil: `Invoke-WebRequest` gooit, het script gaat
  door, er wordt een niet-bestaande `odt.exe`/`setup.exe` gestart, en
  `main:54` / branch `:132` print alsnog "Office installatie voltooid!" in het
  groen. Getest: `curl` → `403` van de proxy, dus **niet** vastgesteld.
- **Jaartal in een package-ID**: `Recipes/business.dsc.yaml:24` →
  `TechSmith.Snagit.2024`. Zulke ID's verdwijnen uit de winget-index bij een
  nieuwe jaarversie. Op een verse machine in 2027 een failing recept.
- **Gepinde minor**: `Recipes/personal.dsc.yaml:19` → `Python.Python.3.14`.
  Zelfde mechaniek, langzamer.
- **Visual Studio zonder workloads**: `Recipes/dev-tools.dsc.yaml:11` →
  `Microsoft.VisualStudio.Community`, geen `--add`/workload-override.
  *inference:* installeert een vrijwel leeg VS van vele GB's — de langzaamste stap
  van de run zonder er iets bruikbaars voor terug te geven.
- **Twee mechanismen voor dezelfde taak**: vier apps via `winget install`
  (`main:65-69`), de rest via DSC-recepten (`main:101-108`). Verschillende
  semantiek (imperatief vs declaratief/idempotent), los te onderhouden. De history
  laat zien dat dit onrustig is: `60dca0c "Test met LTSR versie en Chrome
  verwijderd"` gevolgd door `9581475 "Improve chrome and citrix"`;
  `git log -S'Chrome' -- start-here.ps1` geeft drie commits die deze lijst heen en
  weer bewegen (`37491cc`, `9581475`, `298fc4d`). v3.0 maakt de lijst
  profiel-gestuurd (`:55`, `:83`) en haalt daarmee de scherpte eraf, maar de twee
  mechanismen blijven bestaan.

### G. `SharedComputerLicensing` — opgelost, en het was opzet

**Was mijn openstaande vraag; de branch geeft het antwoord. Geen bevinding meer.**

Op `main` staat `SharedComputerLicensing=1` in de enige Office-config
(`Settings/OfficeConfig.xml:17-18`), wat op een persoonlijke laptop
activatiepijn oplevert. De branch splitst dit correct en documenteert het:

- `Settings/OfficeConfig-VM.xml` — SCL=1, met comment: "activation is per-session,
  does NOT count as an install", bedoeld voor Azure-VM's/shared machines.
  Snoeit ook PowerPoint weg (Word+Excel only).
- `Settings/OfficeConfig-Full.xml` — expliciet **géén** SCL-property, met comment:
  "this activates and counts as a normal install. Use on real desktops".
- `profiles/office-vm.json` en `profiles/office-full.json` kiezen ertussen via
  `"office": "vm-minimal"` / `"full"`, uitgevoerd door de `switch` op branch
  `:174-180`.

Dit is goed gedaan, en het versterkt bevinding I1: de kwaliteit van v3.0 is de
reden dat het niet uitleveren ervan de kern van het probleem is. Wat blijft: de
oude `OfficeConfig.xml` overleeft als `full-legacy` (`:177`) met SCL=1 nog steeds
aan, en dat is de modus die de interactieve standaard kiest (`:61`,
`$OfficeSuite = $true` → `"full-legacy"`). De default-route op een echte desktop
komt dus nog steeds op de verkeerde licentiemodus uit.

### H. `winget source reset --force` bij elke run

**Hard dat het er staat; effect is inference.**

`main:62` / branch `:140` draait onvoorwaardelijk (op de branch: binnen de
`$usesWinget`-guard) `winget source reset --force`. Op een verse machine
harmloos. *inference:* op een bestaande machine gooit dit door de gebruiker
toegevoegde of private winget-bronnen weg. Destructieve stap in een verder
declaratief geheel.

Vergelijkbaar: `Read-Host` op `main:111` blokkeert het einde van de run op input —
in een image-pipeline hangt de run tot timeout. Dit is op de branch wél opgelost
(`:190`, achter `-not $Silent`).

---

## Ongebruikelijk, maar niet fout

Bewust apart gehouden — stijl, geen risico, en het hoort niet te concurreren met
I, A en B:

- **Trailing whitespace in YAML-ID's**: `business.dsc.yaml:6`
  (`Microsoft.PowerToys `), `personal.dsc.yaml:13` (`Zen-Team.Zen-Browser `),
  `dev-tools.dsc.yaml:17` (`GitHub.GitHubDesktop    `). Ziet er fout uit, is het
  niet: YAML strippt trailing whitespace bij plain scalars — bevestigd met
  `yaml.safe_load`, dat `'Microsoft.PowerToys'` zonder spatie teruggeeft.
- **Nederlands en Engels door elkaar** in comments en output; op de branch komen
  Engelse JSON-descriptions erbij. Consistent inconsistent, geen effect.
- **Versiegeschiedenis in een commentaarblok** (`main:15-23`, branch `:20-32`).
  De header op `main` zegt "Versie 2.6 2026-01-14", maar de drie commits daarna
  wijzigden gedrag zonder bump (`c355124`, `db8507d`, `e7d9917`). Het handmatige
  changelog is dus al onwaar — een argument voor tags, niet voor beter
  comment-onderhoud.
- **README is twee regels** (`README.md:1-2`) terwijl de echte ingang een
  `.txt`-bestand met spaties in de naam is, en de v3.0-workflow
  (`Invoke-VMConfig.ps1`, profielen) nergens buiten scriptheaders gedocumenteerd
  staat. Het `.txt`-bestand is wél correct voor v2.6.
- **Verwijzing naar een screenshot die niet bestaat**: `main:105` — "GEEN
  --accept-source-agreements hier (veroorzaakt fout in image_25622b.png)". Hier
  zit echte kennis in, maar het bewijs is onvindbaar. Voor een overnemer een regel
  die je niet durft aan te raken en niet kunt verifiëren. Op de branch is het
  comment verdwenen terwijl het gedrag hetzelfde bleef (`:186`) — de kennis is nu
  helemaal weg.
- **`configurationVersion` verschilt per bestand** (0.2.3 / 0.2.1 / 0.2.6 /
  0.1.0) zonder aanwijsbare reden.
- **`spotify.yaml` → `spotify.dsc.yaml`** en een commit
  `8c69c36 "New file for spotify and recovered personal file"`. "Recovered"
  suggereert dat er een keer werk kwijt was; geen actueel probleem.
- **Concrete VM- en resource-groepnamen in scriptheaders**
  (`Invoke-VMConfig.ps1:15-16`: `NL-TM-JVBT01`, `NL-NONPRODUCTION-JVB-RG1`).
  Alleen voorbeelden in comments, geen credentials — maar het zijn interne namen
  in een publieke repo. Geen risico; bewust melden.
