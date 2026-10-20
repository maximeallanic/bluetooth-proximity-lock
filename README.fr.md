# bluetooth-proximity-lock

[![CI](https://github.com/maximeallanic/bluetooth-proximity-lock/actions/workflows/ci.yml/badge.svg)](https://github.com/maximeallanic/bluetooth-proximity-lock/actions/workflows/ci.yml)
[![Licence : MIT](https://img.shields.io/badge/licence-MIT-blue.svg)](LICENSE)

[English](README.md) | Français

Verrouille votre session Linux quand votre téléphone s'éloigne. Vous partez avec le téléphone en poche : environ
deux minutes plus tard, l'écran est verrouillé. L'outil ne **déverrouille jamais** rien : au retour, vous tapez
votre mot de passe comme d'habitude.

- **Pas de faux verrouillage dû à une radio occupée.** Une sonde qui ne sait pas est ignorée ; seul un délai de
  radiomessagerie Bluetooth (*page timeout*) compte comme « parti », et il en faut plusieurs d'affilée plus un délai.
- **Rien à installer sur le téléphone.** Il doit seulement être appairé avec l'ordinateur.
- **Tout bureau qui obéit à `loginctl lock-session`** : GNOME (testé), KDE Plasma, Cinnamon, Xfce, Sway ou
  Hyprland avec leur démon d'inactivité ([ce qui est testé](docs/compatibility.md), en anglais).
- **Essai sans risque** : la première installation est un essai à blanc qui écrit seulement « would lock » dans
  le journal.

## Installation

Il faut Linux avec systemd, le Bluetooth allumé, et le téléphone **appairé** avec l'ordinateur.

```sh
curl -fsSL https://raw.githubusercontent.com/maximeallanic/bluetooth-proximity-lock/main/install.sh | bash
```

> **Avant la première version publiée**, cette commande refuse de s'exécuter (elle n'installe qu'une version
> épinglée par SHA-256). En attendant, installez depuis un clone :
>
> ```sh
> git clone https://github.com/maximeallanic/bluetooth-proximity-lock.git
> cd bluetooth-proximity-lock && ./install.sh
> ```

L'installeur tourne sous votre compte et demande `sudo` quand il en a besoin. Il :

1. vérifie `bluetoothctl` et `l2ping`, et propose d'installer les paquets BlueZ manquants (Debian, Ubuntu,
   Fedora, Arch) ;
2. liste vos téléphones appairés, reconnus à leur classe Bluetooth et non à leur nom, et demande lequel vous
   portez ;
3. propose de commencer par un **essai à blanc** (choix par défaut) ;
4. sonde le téléphone une fois, pour ne jamais installer un service qui vous verrouillerait aussitôt ;
5. installe le programme, un service systemd durci pour votre compte et votre configuration, puis le démarre.

Pour essayer : `journalctl -fu bluetooth-proximity-lock@$USER`, éloignez-vous avec le téléphone (ou coupez son
Bluetooth) pendant deux minutes et cherchez `would lock (dry run)`. Pour passer au vrai verrouillage :

```sh
curl -fsSL https://raw.githubusercontent.com/maximeallanic/bluetooth-proximity-lock/main/install.sh | bash -s -- --lock
# ou, depuis un clone : ./install.sh --lock
```

Vérifier l'installation (sans rien modifier) : `bash /usr/local/share/bluetooth-proximity-lock/verify.sh`.

## Comment il décide

Toutes les 5 secondes, il demande son nom au téléphone, sans ouvrir de connexion : le bureau n'affiche donc pas
le téléphone comme connecté. Sans réponse, `l2ping` tranche : un écho veut dire présent, un délai de
radiomessagerie veut dire absent, et tout le reste (adaptateur occupé par la découverte d'un autre programme,
liaison en cours d'ouverture) est **non concluant** et ignoré. Après 3 absences d'affilée **et** 120 secondes, il
verrouille la session, une seule fois. Détails et mesures : [docs/how-it-works.md](docs/how-it-works.md).

## Configuration

Fichier `/etc/bluetooth-proximity-lock/$USER.conf` : `PHONE_MAC`, `ABSENCE_DELAY` (120 s), `MISSED_PROBES` (3),
`PROBE_INTERVAL` (5 s), `DRY_RUN` (`yes` ou `no`). Relancez l'installeur avec `--delay`, `--misses`,
`--interval`, `--phone`, `--lock` ou `--dry-run` pour la modifier ; le reste est conservé. Toutes les clés :
[docs/configuration.md](docs/configuration.md).

## Désinstallation

```sh
bash /usr/local/share/bluetooth-proximity-lock/uninstall.sh
```

Le service et votre configuration sont retirés, puis le programme quand plus aucun compte ne l'utilise.
L'appairage Bluetooth et les paquets BlueZ ne sont pas touchés.

## À savoir

- **Il verrouille si le Bluetooth du téléphone est coupé** ou si sa batterie est vide : pour l'outil, le
  téléphone est parti.
- **C'est un confort, pas une barrière de sécurité.** Quelqu'un près de l'ordinateur, avec un adaptateur
  Bluetooth réglé sur l'adresse de votre téléphone, pourrait l'empêcher de verrouiller. Gardez le verrouillage
  automatique du bureau. Voir [SECURITY.md](SECURITY.md).
- **La portée Bluetooth n'est pas « quelques pas ».** Il réagit quand le téléphone est hors de portée, ce qui
  peut être au-delà de la pièce voisine.
- **Root, en bac à sable.** Le service tourne en root, la configuration éprouvée au quotidien : `l2ping` exige
  des sockets Bluetooth brutes et logind laisse root verrouiller n'importe quelle session. systemd lui retire
  toutes les autres capacités et l'essentiel du système.
- **Téléphones Bluetooth classique seulement.** Un appareil uniquement Bluetooth basse consommation ne peut pas
  être sondé par `l2ping`.

## Licence

[MIT](LICENSE) © 2026 Maxime Allanic
