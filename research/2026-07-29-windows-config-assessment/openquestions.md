# Open vragen — wat ik niet heb kunnen vaststellen, en waarom

Drie soorten: dingen die mijn omgeving blokkeerde (te verifiëren door iemand met
een Windows-machine), dingen die alleen de auteur weet (intentie), en één
methodische fout van mijzelf die het waard is te noemen.

---

## Wat de branch al beantwoord heeft

Twee vragen uit mijn eerste ronde zijn vervallen toen `track-b-office-vm` in
beeld kwam. Ik noem ze omdat het antwoord informatief is:

- **Is `SharedComputerLicensing=1` opzet?** Ja, en het is netjes onderbouwd.
  `Settings/OfficeConfig-VM.xml` documenteert het ("activation is per-session,
  does NOT count as an install", voor Azure-VM's), en
  `Settings/OfficeConfig-Full.xml` laat de property expliciet weg met de reden
  erbij. Zie bevinding G. Wat blijft staan is dat de interactieve standaardroute
  nog op de oude `OfficeConfig.xml` mét SCL uitkomt (risico 8) — dat lijkt
  onbedoeld, maar dat is mijn interpretatie.
- **Is er ooit iets buiten `main` getest?** Ja. `track-b-office-vm` bestaat sinds
  2026-07-03, en `Invoke-VMConfig.ps1` heeft een `-DryRun` (`:26`, `:67-76`).
  Er wordt dus wél gestructureerd getest; het probleem is uitsluitend dat het
  resultaat niet naar `main` komt.

---

## Geblokkeerd door de omgeving

Mijn sessie draait op Linux met een proxy-allowlist. Dat begrenst dit rapport
concreet:

**1. Geen enkele WinGet-package-ID is geverifieerd.**
Waarom niet: de winget-bron-API
(`storeedgefd.dsx.mp.microsoft.com/v9.0/manifestSearch`) gaf
`CONNECT tunnel failed, response 403` op alle 12 probes, en
`github.com/microsoft/winget-pkgs/...` gaf 403 op alle 9 probes. Alleen
`raw.githubusercontent.com` is toegestaan, en dat kan geen directory listing doen.
Te checken met één `winget show <id>` per ID op een Windows-machine:

- `TechSmith.Snagit.2024` — bestaat die ID nog, of is hij vervangen door een
  nieuwer jaartal? (risico 9)
- `ArminOsaj.AutoDarkMode` (`personal.dsc.yaml:10`) — ik meen dat AutoDarkMode
  onder een andere publisher-prefix in winget staat, maar ik heb dat **niet**
  kunnen bevestigen en gok er niet op. Wel de moeite om te checken.
- `Microsoft.Office` (`officesuite.dsc.yaml:8`) — deze ID installeert voor zover
  ik weet de consumer/retail click-to-run-stub, niet een E3-configuratie. Niet
  verifieerbaar; academisch zolang het bestand dood is (E), maar relevant als
  iemand het weer aansluit.
- `Citrix.Workspace.LTSR`, `Google.Chrome.EXE`, `Zen-Team.Zen-Browser`,
  `Akiflow.Akiflow`, `Python.Python.3.14`, `Ghisler.TotalCommander`,
  `Microsoft.VisualStudio.Community`.

**2. Is de ODT-URL nu al dood?**
`curl` naar `download.microsoft.com/.../officedeploymenttool_17328-20162.exe` →
proxy `403`. De proxy-status bevestigt de weigering
(`recentRelayFailures: connect_rejected, download.microsoft.com:443`). Dat de URL
een build-nummer bevat is bewijs voor het *soort* risico; of hij vandaag nog 200
geeft is niet vastgesteld. Eén `Invoke-WebRequest` op een echte machine beslist
dit. Zelfde vraag voor het alternatief dat ik zou voorstellen: bestaat er een
winget-ID voor de Office Deployment Tool (zoals `Microsoft.OfficeDeploymentTool`)?
Kon ik niet opzoeken.

**3. Geen van de scripts is gedraaid, en zelfs niet geparseerd.**
`which pwsh powershell` → leeg; `apt-cache policy powershell` → geen kandidaat;
geen installatiebron binnen de allowlist. Er kan dus een PowerShell-syntaxfout in
zitten die ik niet zie, en ik heb geen PSScriptAnalyzer kunnen draaien. Vooral
onbeslist:

- Het exacte gedrag van `Invoke-RestMethod ... | PowerShell -ExecutionPolicy Bypass`
  (`main:88`, branch `:167`). Dat het beleid-argument zinloos is bij stdin-invoer
  is redeneerbaar; of het meerregelige script via stdin volledig en in de juiste
  orde wordt uitgevoerd, heb ik niet getest. Dit is de fragielste regel van de
  repo en verdient één echte test.
- Of `Set-WinUserLanguageList -Force` in stap 2 de lijst uit stap 1 werkelijk
  volledig overschrijft (bevinding D). De aanroeporde is zeker, het eindresultaat
  is inferentie.
- Of `[string]$Profile` (branch `:35`) daadwerkelijk problemen geeft door de
  automatische variabele `$PROFILE` te schaduwen (risico 14), of alleen een
  lint-waarschuwing oplevert.
- De echte faalmodi van `winget configure`: exitcodes, gedrag bij een 404-URL,
  gedrag bij een ontbrekende `configurationVersion`.
- Of `Expand-Archive` + `Get-ChildItem ... -like 'windows-config*'`
  (`Invoke-VMConfig.ps1:50-51`) betrouwbaar de juiste map vindt onder SYSTEM.

**4. Idempotentie bij een tweede run.**
De DSC-recepten zijn declaratief en zouden herhaalbaar moeten zijn, maar stap 0
(`winget install`) en `winget source reset --force` zijn dat niet. Wat er precies
gebeurt bij twee keer draaien op dezelfde machine — en of de niet-gecheckte
exitcodes van al-geïnstalleerde pakketten iets stukmaken — heb ik niet kunnen
observeren.

**5. Het VM-pad is niet te valideren zonder Azure.**
`Invoke-VMConfig.ps1` vereist Azure CLI en een bestaande VM
(`NL-TM-JVBT01` / `NL-NONPRODUCTION-JVB-RG1`, `:15-16`). Ik heb geen `az`, geen
tenant en geen VM. Risico 2 (de `-Branch`-default) leid ik af uit de
scriptinhoud, niet uit een mislukte run; een `-DryRun` op de machine van de auteur
bevestigt of ontkracht het in tien seconden — de dry-run print de exacte ZIP-URL
(`:63`, `:72`).

---

## Alleen de auteur weet dit

**6. Waarom is `track-b-office-vm` niet gemerged?**
Dit is de vraag waar de belangrijkste aanbeveling op hangt en ik heb er geen
bewijs voor. Mogelijkheden die ik niet kan onderscheiden: nog niet af, wachtend op
een test die niet lukte, bewust apart gehouden omdat het VM-pad iets anders is dan
het laptop-pad, of simpelweg vergeten. De naam ("Track B", "slice 2") suggereert
een groter plan met meerdere sporen, waarvan ik alleen dit spoor zie.
Bestaat er een Track A?

**7. Wat stond er in `image_25622b.png`?**
`main:105` motiveert het weglaten van `--accept-source-agreements` bij
`winget configure` met een screenshot die niet in de repo zit. De keuze is
waarschijnlijk juist (het onderscheid tussen `winget install` op `:68` en
`winget configure` op `:106` is te specifiek om toeval te zijn), maar de reden is
niet reproduceerbaar — en op de branch is het comment verdwenen terwijl het gedrag
hetzelfde bleef (`:186`). Als die fout nog bestaat hoort hij als comment of
testcase vastgelegd; als een winget-update hem heeft opgelost, hoort de
uitzondering weg.

**8. Voor hoeveel machines en hoeveel mensen is dit bedoeld?**
De profielen (`office-vm`, `office-full`) wijzen op minstens twee doelen: een
Azure-VM en een daily driver. Of er ook andere mensen dan de auteur mee moeten
werken kan ik niet vaststellen. De opdracht ("iemand neemt hem morgen over")
suggereert van wel, en daar ben ik van uitgegaan bij het wegen van risico 1.

**9. Waarom Chrome en Citrix imperatief en de rest declaratief?**
`main:65` behandelt vier apps als "moeilijke apps" buiten de DSC-recepten om. Er
zit vermoedelijk een concrete winget/DSC-beperking achter (net als bij vraag 7),
en `60dca0c "Test met LTSR versie en Chrome verwijderd"` → `9581475 "Improve
chrome and citrix"` laat zien dat er mee geworsteld is. v3.0 maakt de lijst
profiel-gestuurd maar houdt de splitsing intact, dus de reden geldt vermoedelijk
nog. Welke reden precies, staat nergens.

---

## Eén methodische fout van mijzelf

Mijn eerste ronde concludeerde dat `main` en de assessment-branch de enige
branches waren, en ik had dat bijna zo opgeleverd. Dat was fout: `git branch -a`
in deze kloon toont `track-b-office-vm` niet, en ik had het bestaan van die branch
uit `git branch -a` afgeleid in plaats van bij de bron te checken. De GitHub-API
(`list_branches`) toonde hem direct.

Ik noem het niet als excuus maar omdat het dezelfde valkuil is als bevinding I1:
**een verse kloon laat niet zien waar het werk zit.** Als een assessment daar met
volledige toegang in trapt, trapt een overnemer er morgen zeker in.

Nagetrokken na die correctie, en wél vastgesteld:

- `list_tags` → `[]`. Er is **geen enkele tag**. "Productie" is dus letterlijk
  een branchtip, en er bestaat geen enkel punt om naar terug te rollen.
- `list_pull_requests` (state=all) → `[]`. Er is **nooit een PR geopend** in deze
  repo. `track-b-office-vm` is dus niet "in review" of "wachtend op merge" — hij
  is nooit voorgedragen. Dat maakt vraag 6 hieronder scherper, niet minder open.

Wat ik nog niet heb kunnen uitsluiten: werk dat alleen lokaal op de machine van de
auteur bestaat, of in een fork buiten deze repo. Dat is per definitie onzichtbaar
van hieruit.
