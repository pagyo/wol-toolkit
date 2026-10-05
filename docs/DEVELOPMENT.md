# WOL Toolkit – Fejlesztői környezet

## Tartalomjegyzék

- [1. Fejlesztőkörnyezet](#1-fejlesztőkörnyezet)
- [2. Használt nyelvek és eszközök](#2-használt-nyelvek-és-eszközök)
- [3. IntelliJ IDEA projekt](#3-intellij-idea-projekt)
- [4. IDEA Run Configurationök](#4-idea-run-configurationök)
- [5. Git és repositoryk](#5-git-és-repositoryk)
- [6. GitHub CLI telepítése Linux Minten](#6-github-cli-telepítése-linux-minten)
- [7. GitHub CLI hitelesítése](#7-github-cli-hitelesítése)
- [8. Fejlesztői ellenőrzések](#8-fejlesztői-ellenőrzések)

Ez a dokumentum a WOL Toolkit fejlesztéséhez használt környezetet rögzíti.
A futó program ennél jóval kevesebb függőséget igényel; az itt felsorolt
eszközök egy része kizárólag fejlesztéshez, teszteléshez vagy kiadáshoz kell.

## 1. Fejlesztőkörnyezet

A projekt elsődleges fejlesztőkörnyezete **IntelliJ IDEA** Linux alatt.
A repository megosztott **.idea** konfigurációt tartalmaz, hogy a projekt
megnyitása után a közösen használt Run Configurationök is rendelkezésre
álljanak. A személyes, géphez kötött IDEA állományokat nem verziókezeljük.

## 2. Használt nyelvek és eszközök

- **POSIX shell (/bin/sh)** – főprogram, telepítő, eltávolító, build és tesztscriptek.
- **POSIX AWK** – hosts/MAC, hálózati kimenetek és release manifest feldolgozása.
- **Bash** – csak a Bash completion réteghez szükséges.
- **Git** – forráskód-, commit- és release-tag kezelés.
- **GitHub CLI (gh)** – GitHub Release publikáció; nem futási függőség.
- **ShellCheck** – statikus shell-ellenőrzés.
- **shfmt** – shell forrás formázásának ellenőrzése és egységesítése.
- **tar/gzip** – kiadási archívum készítése.
- **sha256sum**, szükség esetén **OpenSSL** – SHA-256 ellenőrzőösszeg.

Az IDEA-ban a Shell Script támogatást használjuk. Az AWK fájlokhoz AWK
szintaxiskiemelést biztosító plugin ajánlott. A ShellCheck és shfmt az IDEA
shell-támogatásával vagy External Toolként is használható.

## 3. IntelliJ IDEA projekt

A repository gyökerét kell projektként megnyitni. A verziókezelt **.idea**
könyvtár projekt/modul- és VCS-beállításokat, valamint közös Run
Configurationöket tartalmaz.

Az IDEA projektben beállított Java SDK nem a WOL Toolkit futási követelménye:
a WOL Toolkit shell/AWK alapú, Java forráskódot nem tartalmaz.

~~~text
bin/                     fő shell program
lib/                     AWK és közös shell modulok
bash_completion/         Bash completion
tests/                   regressziós és egységtesztek
scripts/                 build/publikációs fejlesztői eszközök
scripts/lib/             release segédmodulok
docs/                    fejlesztői dokumentáció
.idea/runConfigurations/ közös IDEA futtatási konfigurációk
~~~

## 4. IDEA Run Configurationök

A repository jelenleg két közös konfigurációt tartalmaz.

**Run all tests** a teljes tesztkészletet futtatja:

~~~sh
tests/run-tests.sh
~~~

**Build release package** a kiadási csomagkészítőt indítja:

~~~sh
scripts/build-package.sh
~~~

A builder interaktívan RC vagy végleges kiadást készít. A release build
szabályait a **docs/RELEASE.md** dokumentálja. A GitHub publikáló script
elkészülte után annak IDEA Run Configurationjét is megosztott
projektkonfigurációként tartjuk fenn.

## 5. Git és repositoryk

A kiadási folyamat több push célt támogat. Ezeket nem hardcode-oljuk a
scriptekbe, hanem a Git konfigurációból olvassuk ki.

A build előtt a helyi **main** és az összes beállított push repository
**main** ágának ugyanarra a commitra kell mutatnia. A builder a main ágat
nem pusholja automatikusan.

A package build/tag és a GitHub Release publikáció két külön tranzakció.
A GitHub publikációt külön, újrafuttatható publikáló script végzi.

## 6. GitHub CLI telepítése Linux Minten

A GitHub Release publikálásához a fejlesztőgépen a GitHub hivatalos CLI
csomagját használjuk. Linux Minten a GitHub hivatalos APT repositoryja
ajánlott a disztribúció esetleg régi gh csomagja helyett.

~~~sh
(type -p wget >/dev/null || (sudo apt update && sudo apt install wget -y)) \
    && sudo mkdir -p -m 755 /etc/apt/keyrings \
    && out=$(mktemp) \
    && wget -nv -O"$out" https://cli.github.com/packages/githubcli-archive-keyring.gpg \
    && cat "$out" | sudo tee /etc/apt/keyrings/githubcli-archive-keyring.gpg >/dev/null \
    && rm -f "$out" \
    && sudo chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg \
    && sudo mkdir -p -m 755 /etc/apt/sources.list.d \
    && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
       | sudo tee /etc/apt/sources.list.d/github-cli.list >/dev/null \
    && sudo apt update \
    && sudo apt install gh -y

gh --version
~~~

Frissítés:

~~~sh
sudo apt update
sudo apt install gh
~~~

## 7. GitHub CLI hitelesítése

Telepítés után:

~~~sh
gh auth login
gh auth status
~~~

A projekt GitHub repositoryjához hozzáférő GitHub felhasználót kell
hitelesíteni. Hitelesítési adatot vagy tokent nem teszünk a repositoryba,
konfigurációs fájlba vagy scriptbe.

## 8. Fejlesztői ellenőrzések

A teljes regressziós ellenőrzés:

~~~sh
tests/run-tests.sh
~~~

A shell források külön ShellCheckkel ellenőrizhetők, formázásuk shfmt-tel
egységesíthető. Kiadási csomagot csak zöld teljes tesztkészletből készítünk.

Az IntelliJ IDEA, Git, GitHub CLI, ShellCheck és shfmt fejlesztői eszközök;
nem a telepített WOL Toolkit futási függőségei.
