# ThermoMac

<img src="Resources/ThermoMac.iconset/icon_256x256.png" width="128" align="right" alt="Icona ThermoMac">

App open source per macOS che mostra le temperature di CPU e GPU nella barra dei menu e regola la
velocità delle ventole con una curva in base alla temperatura.

*Open source menu bar app for macOS: CPU and GPU temperatures, and a temperature-based fan curve on
Intel Macs. The app is available in English and Italian.*

![ThermoMac con dati di prova: temperature nella barra dei menu e curva delle ventole](docs/schermata.jpg)

## Funzioni

- **Barra dei menu**: temperatura di CPU e GPU, e se vuoi la velocità delle ventole. Sopra 90° il valore diventa rosso.
- **Tre modalità** per le ventole:
  - *Automatico*: decide macOS. È l'impostazione iniziale.
  - *Curva*: la velocità segue la temperatura di CPU, GPU o della più calda delle due. I punti si trascinano
    con il mouse e ci sono tre curve pronte (silenziosa, bilanciata, fresca).
    Con due ventole ognuna può avere la sua curva: all'inizio la sinistra segue la CPU e la destra la GPU.
  - *Velocità fissa*, uguale per tutte le ventole.
- **Elenco di tutti i sensori** di temperatura del Mac, con la possibilità di scegliere quale usare per CPU e GPU.
- Apertura al login.
- Scheda **Informazioni** con autore, versione e [novità](CHANGELOG.md).

La curva segue le salite di temperatura in pochi secondi e le discese lentamente, così le ventole non
cambiano velocità di continuo.

## Compatibilità

| Mac | Temperature | Ventole |
|---|---|---|
| Intel, macOS 13 o successivo | sì | sì |
| Apple Silicon, macOS 13 o successivo | sì, valori medi | no |

Provata su MacBook Pro 16" 2019 (MacBookPro16,1) con macOS 26.

Su Apple Silicon il comando delle ventole funziona in modo diverso e non è ancora stato scritto né provato.
Se un sensore manca o sembra sbagliato, apri una segnalazione con il risultato di:

```bash
/Applications/ThermoMac.app/Contents/MacOS/ThermoMac --probe
```

## Protezioni

Solo root può comandare le ventole, quindi il pacchetto installa un piccolo servizio di sistema.
Le regole stanno nel servizio e valgono qualunque cosa chieda l'app:

- la velocità resta tra il minimo e il massimo dichiarati dal Mac;
- sopra 97° le ventole vanno al massimo, finché la temperatura non scende sotto 90°;
- le ventole tornano a macOS se chiudi l'app, se l'app si blocca per più di 10 secondi, se il Mac va in stop
  o se le temperature non sono leggibili;
- se il servizio si interrompe, al riavvio restituisce le ventole a macOS;
- risponde solo all'utente che sta usando il Mac. Qualunque programma avviato da quell'utente può chiedere
  una velocità, ma sempre entro queste regole.

Se è aperta un'altra app che comanda le ventole (per esempio Macs Fan Control), ThermoMac mostra solo le temperature.

Il software è fornito senza garanzie: tenere le ventole troppo lente scalda il Mac e ne riduce le prestazioni.

## Installazione

1. Scarica `ThermoMac-<versione>.pkg` dalla pagina [Releases](https://github.com/SeppanG/ThermoMac/releases) e aprilo. Il pacchetto non è autenticato da Apple, quindi la prima volta macOS lo
   blocca: vai in **Impostazioni di Sistema › Privacy e sicurezza** e premi **Apri comunque**.
2. Chiudi Macs Fan Control, se lo usi.
3. Apri **ThermoMac** da Applicazioni: le temperature compaiono nella barra dei menu.

Per rimuoverlo:

```bash
sudo /Applications/ThermoMac.app/Contents/Resources/uninstall.sh
```

## Compilare dai sorgenti

Serve Xcode (o i Command Line Tools; per i test serve Xcode).

```bash
swift test        # prove su lettura sensori, curva e protezioni
./make_pkg.sh     # crea dist/ThermoMac-<versione>-b<build>.pkg
```

Per vedere l'app con dati finti, senza toccare le ventole:
`build/ThermoMac.app/Contents/MacOS/ThermoMac --demo`.

## Struttura

- `Sources/ThermoCore`: accesso all'SMC, sensori, curva e protezioni.
- `Sources/ThermoMac`: l'app nella barra dei menu. Gira come utente normale e legge soltanto.
- `Sources/ThermoMacHelper`: il servizio di sistema che comanda le ventole.
- `packaging`: file launchd e script di installazione e rimozione.

## Licenza

MIT, vedi [LICENSE](LICENSE). Creata da SeppanG con Claude.

ThermoMac non è affiliata ad Anthropic. Claude e il suo simbolo sono marchi di Anthropic e non sono coperti dalla licenza MIT.
