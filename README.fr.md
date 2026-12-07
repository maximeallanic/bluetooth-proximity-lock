# bluetooth-proximity-lock

[![CI](https://github.com/maximeallanic/bluetooth-proximity-lock/actions/workflows/ci.yml/badge.svg)](https://github.com/maximeallanic/bluetooth-proximity-lock/actions/workflows/ci.yml)
[![Licence : MIT](https://img.shields.io/badge/licence-MIT-blue.svg)](LICENSE)

[English](README.md) | Français

> **Bêta : testé sur une seule machine.** La logique de sonde tourne chaque jour sur un seul portable (Debian
> testing, GNOME 51 sous Wayland, Intel AX211, un téléphone Android). L'installeur, l'unité systemd et le reste
> sont vérifiés avec des simulations et en conteneur, jamais encore sur d'autres machines. Commencez en essai à
> blanc, attendez-vous à des aspérités et [signalez ce que vous voyez](https://github.com/maximeallanic/bluetooth-proximity-lock/issues).

**Votre téléphone s'en va, votre session Linux se verrouille.** Vous partez avec le téléphone en poche :
environ deux minutes plus tard, la session est verrouillée. Comme le verrouillage dynamique de Windows, l'outil
ne fait que verrouiller : il ne **déverrouille jamais** rien, et au retour vous tapez votre mot de passe comme
d'habitude.

```sh
curl -fsSL https://raw.githubusercontent.com/maximeallanic/bluetooth-proximity-lock/main/install.sh | bash
```

Par défaut, la première installation est un **essai à blanc** : elle écrit `would lock (dry run)` dans le
journal et ne verrouille rien tant que vous ne l'avez pas décidé.

<p align="center">
  <img src="docs/marketing/how-it-decides.fr.svg" width="900"
       alt="Toutes les 5 secondes, une demande de nom part vers le téléphone. Un nom en retour : présent. Pas
            de nom : l2ping tranche. Un écho : présent ; un délai dépassé : absent ; tout le reste est non
            concluant et ignoré. Après 3 absences d'affilée et 120 secondes, la session est verrouillée une
            fois. L'outil ne déverrouille jamais.">
</p>

<p align="center">
  <img src="docs/assets/dry-run-demo.svg" width="900"
       alt="Enregistrement de terminal : téléphone présent, le démon envoie une demande de nom à chaque sonde et n'écrit rien d'autre. Téléphone parti, il écrit « phone absent for 120 s (3 probes): would lock (dry run) » et ne verrouille rien.">
</p>

*Le vrai démon en essai à blanc, contre de faux `hcitool`, `l2ping` et `loginctl` (ceux des tests unitaires) : aucun
téléphone nécessaire. L'horloge est factice aussi : 120 s ne s'écoulent pas pendant l'enregistrement.
Enregistrement : [dry-run-demo.cast](docs/assets/dry-run-demo.cast) (`asciinema play`), produit par
[make-demo.sh](docs/assets/make-demo.sh).*

## Pourquoi celui-ci

Verrouiller selon la proximité Bluetooth est une vieille idée sous Linux : la dernière version de
BlueProximity date de 2013. Beaucoup d'outils apparus depuis ont les mêmes points faibles : ils lisent la
puissance du signal, qui saute sans arrêt ; ils gardent le téléphone connecté en permanence ; et ils
déverrouillent la session autant qu'ils la verrouillent. Celui-ci fait d'autres choix :

- **Pas de faux verrouillage dû à une radio occupée.** Une sonde a trois réponses, pas deux. Seul un délai de
  radiomessagerie dépassé (*page timeout*) compte comme « parti » ; une sonde qui ne sait pas (adaptateur
  occupé par la découverte d'un autre programme, liaison en cours d'ouverture) est ignorée. Il faut 3 absences
  d'affilée **et** 120 secondes avant que quoi que ce soit n'arrive.
- **L'accessibilité, pas la puissance du signal.** Le RSSI d'une liaison n'existe que sur une connexion
  ouverte, celui que BlueZ rapportait en Bluetooth basse consommation restait figé, et les téléphones changent
  régulièrement leur adresse basse consommation. Savoir si le téléphone répond à un appel est la seule mesure
  restée fiable ([pourquoi](docs/how-it-works.md#why-not-signal-strength-rssi), en anglais).
- **Pas de connexion permanente, rien sur le téléphone.** La sonde habituelle est une demande de nom, qui
  n'ouvre aucune connexion : le bureau n'affiche pas le téléphone comme connecté. Il suffit qu'il soit appairé.
- **Verrouillage seul, par principe.** Déverrouiller à la proximité ferait d'un signal radio un mot de passe.
  L'outil ne touche ni à PAM, ni à votre mot de passe, ni à votre trousseau.
- **Tout bureau qui obéit à `loginctl lock-session`.** Pas d'extension de bureau à maintenir à jour.

## Comment il évite les faux verrouillages

1. Toutes les 5 secondes, il demande son nom au téléphone. Un nom en retour veut dire **présent**, et le
   compteur repart de zéro.
2. L'absence de nom ne prouve rien : certains contrôleurs refusent toute demande de nom tant qu'un programme fait
   une découverte Bluetooth. C'est donc `l2ping` qui tranche : un écho veut dire **présent**, un délai dépassé
   veut dire **absent**.
3. Tout autre échec est **non concluant** : il ne compte pas comme une absence et ne remet pas le compteur à zéro.
4. La session est verrouillée quand les deux conditions sont réunies : 3 absences d'affilée, **et** 120 secondes
   depuis la première. Une seule fois par absence : si vous déverrouillez à la main alors que le téléphone est
   encore loin, il vous laisse tranquille jusqu'à ce que le téléphone soit revenu puis reparti.
5. Tant que la session se déclare verrouillée (GNOME et KDE Plasma le font) ou que vous êtes déconnecté, il ne
   sonde plus.

Sur l'installation d'origine : 267 sondes en 31 minutes, quatre positions du téléphone, du contact avec le
portable jusqu'au fond de la pièce, aucune fausse absence alors qu'un autre programme laissait une découverte
Bluetooth ouverte. Détails : [docs/how-it-works.md](docs/how-it-works.md) (en anglais).

## Installation

Il faut Linux avec systemd, le Bluetooth allumé, et le téléphone **appairé** avec l'ordinateur.

```sh
git clone https://github.com/maximeallanic/bluetooth-proximity-lock.git
cd bluetooth-proximity-lock && ./install.sh
```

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
./install.sh --lock
```

Vérifier l'installation, sans rien modifier :
`bash /usr/local/share/bluetooth-proximity-lock/verify.sh`

> **Installation en une ligne.** La ligne `curl ... | bash` du début télécharge la version v0.1.0 et ne l'exécute
> que si son SHA-256 correspond à celui inscrit dans `install.sh`. Pour lire le code d'abord, clonez le dépôt
> (`git clone`, puis `./install.sh`). Les options se placent après `bash -s --`.

## Modèle de sécurité

- **Il ne déverrouille jamais.** Ni module PAM, ni mot de passe, ni accès au trousseau. Le pire qu'une radio
  usurpée ou capricieuse puisse faire : verrouiller à tort, ou empêcher le verrouillage.
- **C'est un confort, pas une barrière de sécurité.** Quelqu'un près de l'ordinateur, avec un adaptateur
  Bluetooth réglé sur l'adresse de votre téléphone, pourrait l'empêcher de verrouiller. Gardez le verrouillage
  automatique du bureau ; l'outil raccourcit la fenêtre d'exposition.
- **Root, en bac à sable.** `l2ping` exige des sockets Bluetooth brutes et logind laisse root verrouiller
  n'importe quelle session : le service tourne donc en root dans une unité durcie. Toutes les capacités sauf
  `CAP_NET_RAW` retirées, système en lecture seule, aucun accès aux répertoires personnels, sockets Unix et
  Bluetooth seulement, pas d'IP, filtre d'appels système
  ([pourquoi et comment](docs/how-it-works.md#what-runs-as-root-and-why), en anglais).
- **La configuration est une donnée, jamais du code.** Elle est lue comme des lignes `CLÉ=VALEUR` et validée ;
  elle n'est jamais sourcée.
- **Vos sessions seulement.** Chaque compte a sa propre instance du service, qui verrouille les sessions de ce
  compte et de personne d'autre.

Signaler une vulnérabilité en privé : [SECURITY.md](SECURITY.md).

## Compatibilité

| Quoi | État |
|---|---|
| GNOME 51 sous Wayland, Debian testing, Intel AX211, un téléphone Android | **Testé** : la logique de sonde y tourne au quotidien |
| L'empaquetage de ce dépôt (installeur, unité par compte, vérification, désinstallation) | **Pas encore lancé sur du vrai matériel** ; ses tests tournent sur une couche Bluetooth et systemd simulée |
| KDE Plasma, Cinnamon, Xfce (xfce4-screensaver) | Vérifié dans le code source de leur verrouilleur ; non testé |
| Sway, Hyprland, gestionnaires de fenêtres X11 | Seulement avec un démon d'inactivité ou un gestionnaire qui réagit à `Lock` ; non testé |
| Debian, Ubuntu 24.04, Fedora 44, Arch | Paquets vérifiés en conteneur, tests verts en CI ; pas de radio là-dedans |
| iPhone | **Non testé.** Devrait fonctionner en Bluetooth classique ; personne n'a encore vérifié |
| Appareils uniquement Bluetooth basse consommation (la plupart des balises, beaucoup de montres) | Non pris en charge : `l2ping` ne peut pas les sonder |

Avant de vous y fier, lancez `loginctl lock-session` depuis votre session : si l'écran ne se verrouille pas,
cet outil ne le verrouillera pas non plus. Tableaux complets et sources :
[docs/compatibility.md](docs/compatibility.md) (en anglais).

## Configuration

Fichier `/etc/bluetooth-proximity-lock/$USER.conf` :

```ini
# Adresse Bluetooth du téléphone appairé
PHONE_MAC=00:11:22:33:44:55
# Secondes d'absence du téléphone...
ABSENCE_DELAY=120
# ...et sondes consécutives qui l'ont prouvée
MISSED_PROBES=3
# Secondes entre deux sondes
PROBE_INTERVAL=5
# yes : écrire « would lock », ne jamais verrouiller
DRY_RUN=no
```

Relancez l'installeur avec `--delay`, `--misses`, `--interval`, `--phone`, `--lock` ou `--dry-run` pour la
modifier ; le reste est conservé. Toutes les options : `./install.sh --help`. Toutes les clés :
[docs/configuration.md](docs/configuration.md) (en anglais).

## Questions fréquentes

**Est-ce que ça vide la batterie du téléphone ?** Pas encore mesuré. L'outil envoie une sonde toutes les
5 secondes (une demande de nom, ou un `l2ping` quand elle reste sans réponse), et aucune tant que la session se
déclare verrouillée. `PROBE_INTERVAL=10` divise les requêtes par deux, au prix d'une réaction plus lente. Une
mesure serait une contribution bienvenue.

**Ça marche avec un iPhone ?** Non testé. Tout téléphone appairé en Bluetooth classique qui répond aux appels
de son ordinateur devrait fonctionner, et les iPhone devraient en faire partie. Si vous essayez, dites-nous le
résultat, quel qu'il soit.

**Est-ce que ça verrouille si le Bluetooth du téléphone est coupé ou sa batterie vide ?** Oui. Pour l'outil,
le téléphone est parti. Déverrouillez avec votre mot de passe, comme d'habitude.

**« Loin », c'est à quelle distance ?** Hors de portée Bluetooth, pas « à quelques pas ». Selon les murs et les
radios, cela peut être au-delà de la pièce voisine. Avec les réglages par défaut, le verrouillage arrive
environ deux minutes après que le téléphone est sorti de portée.

**Plusieurs personnes partagent l'ordinateur.** Lancez l'installeur pour chacune (`--user NOM`). Chaque compte
a sa propre instance, son téléphone et ses réglages, et seules ses propres sessions sont verrouillées.

**Existe-t-il un paquet Fedora ou Arch ?** Pas encore : ni paquet de distribution, ni entrée AUR. L'installeur
fonctionne sur Debian, Ubuntu, Fedora et Arch et installe les outils BlueZ nécessaires. Les empaqueteurs sont
les bienvenus.

**Puis-je utiliser ma montre à la place ?** Si elle parle le Bluetooth classique, oui :
`./install.sh --phone XX:XX:XX:XX:XX:XX`. Un appareil uniquement basse consommation ne peut pas être sondé.

**Pourquoi le service tourne-t-il en root ?** Voir [Modèle de sécurité](#modèle-de-sécurité). Le faire tourner
sous le compte protégé avec seulement `CAP_NET_RAW` devrait fonctionner et demanderait moins de privilèges ;
ce n'est pas encore testé sur du vrai matériel, et une contribution testée est la bienvenue.

## Désinstallation

```sh
bash /usr/local/share/bluetooth-proximity-lock/uninstall.sh
```

Le service et votre configuration sont retirés, puis le programme quand plus aucun compte ne l'utilise.
L'appairage Bluetooth et les paquets BlueZ ne sont pas touchés.

## Donner un coup de main

Ce qui aide le plus aujourd'hui, c'est un retour sur du vrai matériel : installez-le en essai à blanc,
laissez-le tourner une journée, puis
[ouvrez un ticket](https://github.com/maximeallanic/bluetooth-proximity-lock/issues) avec votre bureau, votre
distribution, votre téléphone et ce que dit le journal. Les retours sur iPhone, KDE Plasma, Cinnamon et Xfce
sont les plus attendus. Voir [CONTRIBUTING.md](CONTRIBUTING.md).

Plus : [fonctionnement](docs/how-it-works.md) · [compatibilité](docs/compatibility.md) ·
[dépannage](docs/troubleshooting.md) · [historique](CHANGELOG.md) (en anglais)

## Licence

[MIT](LICENSE) © 2026 Maxime Allanic
