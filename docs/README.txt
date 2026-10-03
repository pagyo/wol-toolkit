WOL TOOLKIT 1.0
===============

Cel: egyszeru Wake-on-LAN parancs DietPi, Linux Mint es regi Synology DSM 5.2+ rendszerekhez.
A fo program POSIX /bin/sh script; Bash csak az opcionális TAB-kiegesziteshez kell.

1. /etc/hosts FORMATUM
----------------------
A vezetekes MAC a megjegyzes elejen legyen:

192.168.1.100  napsugar      # 00:11:32:64:14:99
192.168.1.201  piros         # 00:26:b9:0b:dc:66 , wifi: 70:1A:04:68:D2:DB
192.168.1.202  probook450g4  # wifi: 7C:B0:C2:9F:F2:4A

Szabaly:
- '# MAC' = Ethernet MAC, WOL-ra hasznalhato.
- '# wifi: MAC' = csak Wi-Fi; a script nem tekinti Ethernet WOL-cimnek.
- '# MAC , wifi: MAC' = mindketto ismert; WOL az elso, Ethernet MAC-et hasznalja.

2. TELEPITES
------------
Csomagold ki, majd:

  cd wol-toolkit-1.0
  sudo ./install.sh

DietPi / Debian / Linux Mint alatt ajanlott backend:

  sudo apt update
  sudo apt install wakeonlan

Synology DSM 5.2+ alatt a script a kovetkezok kozul az elsot hasznalja, amelyik elerheto:
  wakeonlan
  wakelan
  etherwake

A telepito nem probal csomagkezelot automatikusan futtatni, mert a DSM es Debian-alapu rendszerek csomagkezelese elter.

3. HASZNALAT
------------
Lista:

  wol

Ebredes:

  wol napsugar
  wol np900x3c

Mukodes:
1. gepnev -> IP: getent, majd /etc/hosts fallback;
2. IP -> aktualis MAC: ip neigh, majd arp -n fallback;
3. tartos MAC: /etc/hosts megjegyzes;
4. ha az aktualis es a tarolt MAC elter, a script NEM kuld WOL-t;
5. ha neighbour/ARP cache-ben nincs MAC, a tarolt Ethernet MAC-et hasznalja;
6. magic packet kuldese wakeonlan/wakelan/etherwake segitsegevel.

4. BASH COMPLETION
------------------
Ha letezik /etc/bash_completion.d, a telepito felrakja a kiegeszitest.
Uj Bash terminalban:

  wol nap<TAB>

kiegeszulhet erre:

  wol napsugar

Csak a vezetekes MAC-cimmel rendelkezo hostokat ajanlja fel.
Az aktualis shellben kezzel betoltheto:

  . /etc/bash_completion.d/wol

5. HORDOZHATOSAG
----------------
A fo wol script szandekosan nem hasznal Bash-specifikus szintaxist. Hasznalt alap eszkozok: /bin/sh, awk, tr, command, valamint opcionálisan getent/ip/arp es valamelyik WOL backend.

6. ELTAVOLITAS
--------------

  sudo ./uninstall.sh

Az eltavolito az /etc/hosts fajlt nem modositja.

7. BIZTONSAG / ELLENORZES
-------------------------
Ha a kernel neighbour/ARP tablajaban levo MAC nem egyezik az /etc/hosts-ban feljegyzett Ethernet MAC-cimmel, a program megall. Ez segit eszrevenni egy elavult vagy hibas IP/MAC hozzarendelest.
