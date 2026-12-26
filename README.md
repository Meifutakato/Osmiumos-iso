<p align="center">
  <img src="docs/vitrine/logo.svg" width="112" alt="Logo OsmiumOS">
</p>

<h1 align="center">OsmiumOS — la clé USB</h1>

<p align="center">
  <b>Un Linux pour jouer et travailler, aussi simple à vivre qu'un téléphone.</b><br>
  Essaie-le depuis une clé USB sans rien toucher à ton PC, puis installe-le en quelques clics.
</p>

<p align="center">
  <img alt="Arch Linux" src="https://img.shields.io/badge/base-Arch%20Linux-1793d1?logo=archlinux&logoColor=white">
  <img alt="Hyprland" src="https://img.shields.io/badge/bureau-Hyprland%20%2B%20Quickshell-8b5cf6">
  <img alt="Rust" src="https://img.shields.io/badge/outils-Rust-dea584?logo=rust&logoColor=black">
  <img alt="Langue" src="https://img.shields.io/badge/langue-fran%C3%A7ais-4f8bff">
  <img alt="x86_64" src="https://img.shields.io/badge/PC-x86__64-64748b">
</p>

<p align="center">
  <img src="docs/vitrine/store.jpg" width="900" alt="Le bureau OsmiumOS et son magasin d'applis">
</p>

---

## OsmiumOS en bref

Basé sur Arch Linux, entièrement en français, avec son propre bureau (Hyprland + Quickshell) et ses
propres applis écrites en Rust. Tout se règle à la souris : pas besoin du terminal au quotidien.

- **Léger** : environ 2 Go de mémoire au repos ; les applis qu'on ne regarde plus sont gelées et compressées.
- **Sûr** : téléchargements en quarantaine, jeux Windows dans une bulle, Windows protégé en lecture seule.
- **Prêt à jouer** : Steam et les pilotes 32 bits inclus, Proton, GameMode, Heroic (Epic, GOG).
- **Complet** : magasin d'applis, explorateur de fichiers avec dossiers protégés, agenda, téléphone relié, assistant IA.

<table>
<tr>
<td width="50%"><img src="docs/vitrine/store-github.jpg" alt="Osmium Store, onglet GitHub"></td>
<td width="50%"><img src="docs/vitrine/defender.jpg" alt="Osmium Defender"></td>
</tr>
<tr>
<td><b>Osmium Store</b> — Flathub, plus les projets GitHub du moment, analysés avant d'être installés dans un espace isolé.</td>
<td><b>Osmium Defender</b> — quarantaine, antivirus, isolation des jeux Windows, protection de Windows, analyste IA local.</td>
</tr>
<tr>
<td><img src="docs/vitrine/fichiers-coffre.jpg" alt="Fichiers, dossier protégé"></td>
<td><img src="docs/vitrine/agenda.jpg" alt="Agenda"></td>
</tr>
<tr>
<td><b>Fichiers</b> — l'explorateur d'OsmiumOS, avec des dossiers protégés par mot de passe ou QR code.</td>
<td><b>Agenda</b> — mois, liste, rappels ; ouvert d'un clic sur la date de la barre.</td>
</tr>
<tr>
<td><img src="docs/vitrine/mises-a-jour.jpg" alt="Mises à jour"></td>
<td><img src="docs/vitrine/osmium-link.jpg" alt="Osmium Link"></td>
</tr>
<tr>
<td><b>Mises à jour sans terminal</b> — système, AUR, Flathub et OsmiumOS, avec un instantané avant chaque mise à jour.</td>
<td><b>Osmium Link</b> — le téléphone relié par QR code : presse-papiers, fichiers, écran du téléphone sur le PC.</td>
</tr>
</table>

## Télécharger

- **Version publiée** : onglet **Releases** (sans compte GitHub).
- **Dernière fabrication** : onglet **Actions › Image ISO** › la dernière exécution › *Artifacts* (compte GitHub, 7 jours).

Écrire l'ISO sur une clé : [Ventoy](https://www.ventoy.net), Rufus (mode « image DD ») ou
`sudo dd if=osmiumos-….iso of=/dev/sdX bs=4M status=progress oflag=sync`.
Si l'ISO est découpée (`.001`, `.002`) : 7-Zip › *Combiner les fichiers* sous Windows, `cat osmiumos-….iso.00? > osmiumos.iso` sous Linux.

## Installer

Démarre sur la clé (touche F12 ou équivalent au démarrage du PC), essaie le bureau, puis clique sur
**Installer OsmiumOS**.

<p align="center"><img src="docs/vitrine/installateur.jpg" width="720" alt="Installateur graphique"></p>

- **Où** : sur une autre clé USB ou un disque externe (ton PC reste tel quel), ou sur le disque du PC.
- **Comment** : copie du système de la clé (sans Internet), ou téléchargement des toutes dernières versions.
- Rien n'est touché sur les disques avant d'avoir cliqué sur « Installer maintenant ».

## Ce qu'il y a dans l'image

- Le bureau OsmiumOS complet, en français, clavier AZERTY : barre, îlot dynamique, menu, Paramètres, gestionnaire de tâches.
- Les outils OsmiumOS (Store, Fichiers, Defender, Agenda, Link, mises à jour, veille, jeux, SafeZone…), en
  [paquets signés](https://github.com/Meifutakato/osmium-depot) : ils se mettent à jour avec le reste du système.
- Steam et les pilotes graphiques 32 bits, GameMode, MangoHud.
- Un pare-feu actif dès le premier démarrage, aucun serveur ouvert.
- Pas dans l'image (trop lourds, installés ensuite avec Internet) : Wine, Proton, modèles d'IA.

Chaque image publiée a d'abord été essayée dans un PC virtuel : démarrage, installation, puis démarrage du PC installé.

## Fabriquer soi-même

Sur un Arch Linux, en root, avec ~15 Go libres (rien n'est compilé, tout vient de paquets) :
```
git clone https://github.com/Meifutakato/Osmiumos-iso && cd Osmiumos-iso
bash construire.sh          # → sortie/osmiumos-AAAA.MM.JJ-x86_64.iso
```

| Fichier | Rôle |
|---|---|
| `construire.sh` | toute la fabrication (`CANAL=essai` : les nouveautés en avance) |
| `paquets.txt` | paquets de l'image |
| `profil/` | ce qui change par rapport au profil « releng » d'Arch (session d'essai, langue, réseau) |
| `applications/` | entrées de menu OsmiumOS |
| `essais/` | l'essai dans un PC virtuel |

OsmiumOS fonctionne sur les PC x86_64 (Intel et AMD), en démarrage UEFI ou BIOS.
