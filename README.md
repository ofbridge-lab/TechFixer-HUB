<h1 align="center">TechfiXhub</h1>

<p align="center">
  <b>Le menu rapide de la clé TechFixer — pensé pour le dépannage PC.</b><br>
  Lanceur d'outils portables avec mises à jour automatiques, téléchargements vérifiés, auto-réparation et panneau de monitoring système en direct.
</p>

<p align="center">
  <a href="https://github.com/ofbridge-lab/TechFixer-HUB/releases/latest"><img src="https://img.shields.io/github/v/release/ofbridge-lab/TechFixer-HUB?style=flat-square&labelColor=0B0C14&color=00D4FF&label=version" alt="Dernière version"></a>
  <a href="#️-prérequis"><img src="https://img.shields.io/badge/platform-Windows-0B0C14?style=flat-square&labelColor=0B0C14&color=00D4FF" alt="Platform"></a>
  <a href="#️-prérequis"><img src="https://img.shields.io/badge/.NET_Framework-4.8-0B0C14?style=flat-square&labelColor=0B0C14&color=7B4FFF" alt=".NET"></a>
  <a href="#-installation"><img src="https://img.shields.io/badge/clé_TechFixer-2608-0B0C14?style=flat-square&labelColor=0B0C14&color=41B375" alt="Clé TechFixer"></a>
  <a href="https://ofbridgelab.blogspot.com/2026/10/techfixhub-le-nouveau-menu-de-la-cle.html"><img src="https://img.shields.io/badge/blog-Ofbridge_Lab-0B0C14?style=flat-square&labelColor=0B0C14&color=FF8C00" alt="Blog"></a>
</p>

<p align="center">
  <a href="docs/techfixhub-1.3.0.png">
    <img width="650" alt="TechfiXhub 1.3.0 : le menu des outils et le panneau Monitoring, thème sombre" src="docs/techfixhub-1.3.0.png" />
  </a>
</p>

<p align="center">
  <a href="https://youtu.be/0_0XjeIljC0">
    <img width="480" alt="Vidéo de présentation : TechfiXhub, tous vos outils au même endroit" src="https://img.youtube.com/vi/0_0XjeIljC0/maxresdefault.jpg" />
  </a><br>
  ▶️ <a href="https://youtu.be/0_0XjeIljC0"><b>Voir la présentation en vidéo</b></a>
</p>

---

## 💡 Pourquoi TechfiXhub ?

Le menu de la clé TechFixer reposait jusqu'ici sur **Appetizer**, un lanceur portable qui n'est plus maintenu. En atelier, ses limites devenaient gênantes :

- certains programmes ne se lançaient pas toujours correctement ;
- avec le durcissement de Windows Defender, des outils de la clé étaient supprimés — il fallait les retélécharger et les replacer à la main ;
- les mises à jour étaient manuelles, et mettre à jour un seul outil obligeait souvent à refaire toute la clé.

TechfiXhub remplace Appetizer par un menu conçu pour le terrain : rapide au lancement, capable de se mettre à jour et de se réparer seul.

---

## 🗂️ Outils classés par usage

Chaque outil affiche sa vraie icône, une courte description et sa version. Un clic sur la ligne lance l'application.

| Catégorie | Outils |
|---|---|
| **Suite Ofbridge Lab** | CyclObs · WinMedic · TechMis |
| **Informations PC** | Battery Monitor · BlueScreenView · ShowKeyPlus · HWiNFO |
| **Stockage** | CrystalDiskInfo · HDDScan · TreeSize |
| **Benchmark** | OCCT · UserDiag · FurMark 2 · RealBench · Final Fantasy XV Benchmark |
| **Réseaux** | 3DP Net · Complete Internet Repair |
| **Désinstallation** | Antivirus Removal Tool · Display Driver Uninstaller · Revo Uninstaller |

La catégorie **Suite Ofbridge Lab** regroupe mes propres outils, nés de cas rencontrés en atelier :

- **CyclObs** — Observateur d'événements avancé : fait ressortir les événements utiles pour comprendre une panne.
- **WinMedic** — Réparation de Windows automatisée : enchaîne les commandes DISM à ta place.
- **TechMis** — Validation d'intervention par tests interactifs, avant de rendre la machine.

---

## 🔎 Recherche et favoris

**Retrouver un outil sans ouvrir les catégories.** La barre de recherche est toujours visible en haut du menu.

- `Ctrl+F` place le curseur dans la recherche, `Échap` l'efface.
- Elle cherche dans le **nom**, la **description** et la **catégorie** : « réseau », « disque » ou « GPU » suffisent. Les accents et les majuscules sont ignorés.
- Les **raccourcis système** (Wi-Fi, BIOS, configuration…) sortent aussi dans les résultats.
- `Entrée` lance le premier résultat présent sur la clé.

**Garder ses outils habituels sous la main.** Les favoris s'affichent sous la recherche.

- Pour ajouter un favori : **roue dentée** de l'application, puis **Favori**.
- Quatre favoris sont visibles ; les suivants sont derrière le bouton **+N**.
- Un clic lance l'outil. S'il a disparu de la clé et qu'il a une source de téléchargement, le même clic permet de le récupérer.
- Ils sont enregistrés avec tes personnalisations (`tools.user.json`) : une mise à jour de la clé ne les efface pas.

---

## 🔄 Mises à jour automatiques

TechfiXhub compare les versions présentes sur la clé aux dernières versions disponibles. Une **cloche** dans la barre de titre affiche le nombre de mises à jour. Un clic ouvre la liste (version actuelle → nouvelle version) : mise à jour outil par outil, ou **Tout mettre à jour**, avec l'avancement et un bouton **Arrêter** sur chaque ligne.

Le hub se met aussi à jour lui-même : une bannière apparaît quand une nouvelle version existe, un clic suffit.

> Fini de refaire la clé pour mettre à jour un seul logiciel.

---

## 🔒 Des téléchargements vérifiés

Le hub tourne en administrateur : il ne fait pas confiance à ce qu'il télécharge.

- **HTTPS obligatoire**, redirections comprises.
- **Empreinte SHA-256** vérifiée avant d'installer ; une empreinte incorrecte est refusée avec un message.
- **Signature de l'éditeur** exigée sur les programmes des outils concernés ; des règles par outil sont intégrées à l'exe et ne peuvent pas être affaiblies par le manifeste.
- **Archives contrôlées** : un ZIP ou un 7z qui tente d'écrire hors du dossier de l'outil est refusé en entier, avant la première écriture.
- Un **journal des téléchargements** (`%LOCALAPPDATA%\TechFixHUB\telechargements.log`) garde la trace des étapes et des refus.

---

## 📊 Monitoring — le PC en un coup d'œil

Un panneau latéral affiche en direct l'état de la machine, avec des jauges qui passent à l'orange puis au rouge quand une valeur s'approche de ses limites :

- version de Windows et temps depuis le démarrage ;
- carte mère et version du BIOS ;
- processeur : charge et température ;
- carte graphique : charge, température, VRAM ;
- mémoire : quantité, barrettes, fréquence, occupation ;
- espace libre par disque ;
- niveau de batterie.

Le panneau peut être **masqué** (une languette « Monitoring » le fait revenir) ou **détaché en fenêtre flottante**, pour le garder sous les yeux pendant un test de stress.

**Enregistrer les mesures** : un clic enregistre le processeur, la carte graphique et la mémoire toutes les 2 secondes dans un journal JSON, utilisable pour le diagnostic. Un point rouge reste visible sur la languette pendant l'enregistrement, et le chemin du journal est affiché à l'arrêt.

> Les températures du processeur et de la VRAM demandent les droits administrateur et le pilote PawnIO ; sans lui, le panneau l'indique (« Capteurs limités ») au lieu d'afficher un zéro inventé.

---

## ⚡ Raccourcis système

En bas du menu, les actions qu'on refait à chaque dépannage :

- **Connexion Wi-Fi auto** : injecte le profil Wi-Fi du dossier `WLANProfile` et se connecte.
- **Redémarrer vers le BIOS** : redémarre directement dans les paramètres UEFI (avec confirmation).
- **Panneau de configuration** : pour les réglages que l'application Paramètres ne propose plus.
- **Gestion de l'ordinateur** : disques, services, Observateur d'événements, au même endroit.

---

## ➕ Tes propres applications

En **mode édition**, un bouton **+ Ajouter** apparaît dans chaque catégorie. Pour chaque appli :

- fichier à lancer (`.exe`, `.bat`, `.cmd`), nom et description ;
- icône — laisse vide et le hub récupère celle de l'exécutable ;
- lien de téléchargement, ouvert automatiquement si l'appli a disparu de la clé ;
- catégorie et tag ;
- option **Lancer en administrateur**.

Les ajouts sont **stockés à part** (`tools.user.json`) : une mise à jour de la clé ne les efface pas. La **roue dentée** de chaque application donne un accès direct à ses options : lancer en administrateur, favori, icône, lien, réparer.

---

## 🛠️ Réglages et maintenance

- **Apparence** : thème clair, sombre, ou celui de Windows.
- **Réparer une application** : retélécharge l'outil. L'ancienne version est mise de côté et remise en place si la réparation échoue : un refus ou une coupure réseau ne fait pas perdre l'outil.
- **Réinitialiser les icônes** : réextrait les icônes des applications.
- **Exporter / Importer** tes personnalisations pour les retrouver sur une autre clé.

---

## 🩹 Une clé qui se répare toute seule

À la racine de la clé, un seul lanceur : **Menu rapide**. Il ouvre TechfiXhub avec les droits administrateur. Si le hub a été supprimé ou endommagé, le lanceur le restaure automatiquement :

1. depuis une sauvegarde présente sur la clé ;
2. à défaut, en le retéléchargeant depuis ce dépôt GitHub.

---

## 📦 Installation

TechfiXhub est inclus dans la **clé TechFixer à partir de la version 2608** (qui remplace la 2511).

- **Nouvelle clé** : prépare-la avec [TechFixer Installer](https://ofbridgelab.blogspot.com/2026/09/techfixer-installer.html).
- **Clé existante** : relance l'installeur **sans cocher « Reformater »** — seuls les fichiers nouveaux ou modifiés sont copiés.
- **Mise à jour du hub seul** : automatique depuis le hub (cloche), ou en lançant `TechFixHUB-CleUSB.exe` (auto-extractible), téléchargé depuis la [dernière release](https://github.com/ofbridge-lab/TechFixer-HUB/releases/latest), et en choisissant la racine de la clé comme destination.

---

## 🖥️ Prérequis

- Windows (64 bits)
- .NET Framework 4.8
- Droits administrateur (le hub les demande au lancement)

---

## 🤝 Contribuer

Une idée d'outil à intégrer, un bug ? Ouvre une [issue](https://github.com/ofbridge-lab/TechFixer-HUB/issues) ou laisse un commentaire sur [l'article du blog](https://ofbridgelab.blogspot.com/2026/10/techfixhub-le-nouveau-menu-de-la-cle.html).

---

## 📄 Licence

<!-- TODO : confirmer — GPL v3 / licence commerciale -->

Les outils tiers lancés par TechfiXhub restent la propriété de leurs éditeurs respectifs et sont soumis à leurs propres licences. Les polices et icônes de l'interface (Lexend, Phosphor) sont sous licences libres ; leurs avis sont dans « À propos » > « Licences ».

---

<p align="center">
  <b><a href="https://ofbridgelab.blogspot.com/">Ofbridge Lab</a></b> ·
  <a href="https://ofbridgelab.blogspot.com/p/telechargement.html">Téléchargement</a> ·
  <a href="https://linktr.ee/ofbridgelab">Linktree</a>
</p>
