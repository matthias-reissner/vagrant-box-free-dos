# FreeDOS Vagrant Box (VirtualBox)

Dieses Projekt erstellt eine lokale Vagrant-Box mit vorinstalliertem FreeDOS 1.4 auf Basis des offiziellen FullUSB-Abbilds. Der Build installiert FreeDOS automatisch auf einer 4-GiB-Festplatte, konfiguriert deutsches Tastaturlayout und CuteMouse und prueft den ersten Start von der installierten Festplatte. Anders als bei Alpine wird FreeDOS nicht per SSH provisioniert: Die VM wird ueber ihre VirtualBox-Konsole bedient.

## Voraussetzungen

- Windows 10/11 (64 Bit)
- Oracle VirtualBox unter `%ProgramFiles%\Oracle\VirtualBox`
- HashiCorp Vagrant auf `PATH`
- Vagrant-Plugin `vagrant-none-communicator` (FreeDOS hat keinen SSH- oder WinRM-Zugang)
- `curl.exe` auf `PATH` (unter Windows 10/11 normalerweise bereits enthalten)
- Internetverbindung zum Herunterladen des offiziellen FreeDOS-Abbilds

## Box bauen

Im Projektverzeichnis ausfuehren:

```bat
create-box.bat
```

Das Skript laedt `FD14-FullUSB.zip` von `download.freedos.org` und prueft die offizielle SHA-256-Pruefsumme. Es installiert alle FreeDOS-Pakete automatisiert auf einer 4-GiB-Zielfestplatte, richtet `KEYB GR` und `CTMOUSE /P` fuer jeden Start ein, entfernt das Installationsmedium und prueft den Boot von der Zielfestplatte. Nur das installierte System wird mit `vagrant package` in die Box gepackt. Die fertige Box liegt unter `output\freedos-virtualbox.box` und wird lokal als `freedos-virtualbox` registriert.

## Box starten

Das Plugin fuer den Vagrant-Kommunikator einmalig installieren:

```bat
vagrant plugin install vagrant-none-communicator
```

Danach die VM starten:

```bat
vagrant up --provider virtualbox
```

Die VM startet ohne lokales VirtualBox-Fenster direkt in die installierte FreeDOS-Kommandozeile. Die Installations-ISO wird nicht mit der fertigen Box ausgeliefert.

Verbinde dich mit einem RDP-Client (unter Windows z. B. Remotedesktopverbindung) mit `127.0.0.2:3390`, um die VirtualBox-Konsole inklusive Tastaturzugriff zu verwenden. VirtualBox VRDP stellt dabei nur die VM-Konsole bereit; FreeDOS selbst bietet keinen RDP- oder SSH-Dienst. Die VRDP-Verfuegbarkeit haengt von der installierten VirtualBox-Version ab. Auf dem fuer diese Box verwendeten VirtualBox 7.2.22 wurde der RDP-Handshake auf Port 3390 erfolgreich getestet.

Der VRDP-Server lauscht nur auf der lokalen Loopback-Adresse und ist nicht direkt aus dem Netzwerk erreichbar. Der Standardport ist `3390`; falls er bereits belegt ist, aendere `--vrde-port` in der [Vagrantfile](./Vagrantfile) und verwende denselben Port im RDP-Client. Falls die installierte VirtualBox-Version keinen VRDP-Server enthaelt, installiere das passende Oracle VirtualBox Extension Pack.

FreeDOS unterstuetzt hier weder SSH noch Vagrants uebliche synchronisierte `/vagrant`-Freigabe. Zum Beenden:

```bat
vagrant halt
```

## Build-Konfiguration

- [`Vagrantfile`](./Vagrantfile): DOS-VM ohne SSH, mit VRDP-Konsole und ohne synchronisierten Ordner.
- [`build-box.ps1`](./build-box.ps1): Download, Pruefsummenvalidierung, automatisierte Installation, deutsche Tastatur-/Mauskonfiguration und Paketierung der Systemfestplatte.
- [`create-box.bat`](./create-box.bat): Prueft Voraussetzungen und registriert die gebaute Box lokal.

Die VM verwendet 1 CPU und 128 MB RAM. Als Grafikcontroller ist `VBoxVGA` (legacy/Standard-VGA-kompatibel) und als Zeigegeraet PS/2 eingestellt. VirtualBox 7.x bietet keinen Cirrus-Controller; `VBoxVGA` ist die passende DOS-kompatible Alternative, falls andere Grafikcontroller flackern.

`KEYB GR` aktiviert das deutsche Tastaturlayout; `CTMOUSE /P` laedt CuteMouse am PS/2-Mausport. Beide Befehle werden bereits beim Start aus `FDAUTO.BAT` ausgefuehrt.

Das FreeDOS-Installationsmedium und die enthaltenen Programme stammen aus der offiziellen [FreeDOS-1.4-Distribution](https://www.freedos.org/download/).
