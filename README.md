# soundnode — Luanti (anciennement Minetest)

Un petit mod qui ajoute un **bloc haut-parleur** capable de jouer des sons **OGG Vorbis** via des commandes de chat.
Fonctionne sur **Luanti ≥ 5.13.0**.

---

## ✨ Fonctionnalités

- Node `soundnode:speaker` (haut-parleur)
- Commandes :
  - `/soundnode_add <nom_son>` — place un haut-parleur ciblé avec le son indiqué
  - `/soundnode_play [gain]` — lance la lecture (en boucle) avec un gain optionnel
  - `/soundnode_stop` — arrête la lecture
- **Clic droit** sur le bloc : bascule **Play/Stop**
- **Atténuation dynamique** : le volume diminue en s’éloignant et augmente en s’approchant (fondu progressif)
- Privilège dédié : `soundnode` (donné automatiquement au singleplayer)

> ℹ️ Pour que l’atténuation spatiale fonctionne, tes sons doivent être **OGG Vorbis en mono** (1 canal).
> Les fichiers stéréo sont joués sans spatialisation.

---

## 📦 Installation

1. Dézippe le dossier dans `luanti/mods/` (ou `worldmods/`) sous le nom **`soundnode`**.
2. Active le mod dans le monde.
3. Arborescence recommandée :
   ```
   soundnode/
   ├─ init.lua
   ├─ mod.conf
   ├─ sounds/
   │   └─ soundnode_bell.ogg      (exemple)
   └─ textures/
       ├─ soundnode_top.png       (facultatif)
       └─ soundnode_side.png      (facultatif)
   ```

**mod.conf**
```ini
name = soundnode
description = Node qui joue un son OGG via des commandes.
```

---

## 🔊 Ajouter des sons

- Place tes fichiers **.ogg** (Vorbis, **mono**) dans `soundnode/sounds/`.
- Convention de nom par défaut : `soundnode_<nom>.ogg`
  - Exemple : `soundnode_bell.ogg` → commande : `/soundnode_add bell`
- Tu peux aussi utiliser un nom complet déjà présent dans d’autres mods (ex. `default_chest_open`).

---

## ▶️ Utilisation rapide

1. Place un haut-parleur en visant un bloc ou l’air :
   ```
   /soundnode_add bell
   ```
   (nécessite `soundnode_bell.ogg`)

2. Joue le son (boucle) :
   ```
   /soundnode_play
   ```
   Option volume :
   ```
   /soundnode_play 0.5
   ```

3. Arrête :
   ```
   /soundnode_stop
   ```

4. Astuce de test sans fichier perso :
   ```
   /soundnode_add default_chest_open
   /soundnode_play
   ```

---

## ⚙️ Détails techniques

### Atténuation dynamique (proximité → volume)
Le mod suit périodiquement la distance entre chaque `soundnode:speaker` et le **joueur le plus proche**, puis applique un **fondu** vers un gain cible.

Paramètres (dans `init.lua`) :
```lua
local UPDATE_INTERVAL = 0.2   -- secondes entre mises à jour
local PROX_RADIUS     = 48    -- rayon utile (en nodes)
local CURVE_POWER     = 1.6   -- >1 = plus de contraste près du bloc
local MIN_GAIN        = 0.02  -- ne jamais atteindre 0 (sinon stop forcé)
```

- Le **gain de base** est stocké par node (métadonnée `gain`, 1.0 par défaut) et peut être ajusté via `/soundnode_play [gain]`.
- Le **rayon d’influence** par défaut est `PROX_RADIUS`. (Modifiable dans le code si besoin.)

### Portée et boucle
- `max_hear_distance` est automatiquement fixé à une valeur adaptée (≥ `PROX_RADIUS * 2`).
- La lecture est **bouclée** par défaut. Clic droit ou `/soundnode_stop` pour arrêter.

### Privilège
Le mod enregistre un privilège `soundnode` :
- accordé d’office au **singleplayer** ;
- requis pour les trois commandes.

---

## 🧰 Dépannage

- **Rien ne s’entend ?**
  - Vérifie que le fichier est dans `soundnode/sounds/`.
  - Nom exact (sensible à la casse sous Linux) et **Vorbis mono** (pas Opus, pas stéréo).
  - Paramètres du client : *Paramètres → Audio* → “Activer le son” + volume > 0.
  - Consulte `debug.txt` : messages du type `Sound <nom> not found`.

- **Le son ne faiblit pas avec la distance** :
  - Ton `.ogg` est probablement **stéréo**. Réencode en **mono** :
    ```bash
    ffmpeg -i ton_son_stereo.ogg -ac 1 -c:a libvorbis -qscale:a 5 soundnode_bell.ogg
    ```

- **Volume trop brutal / trop doux** :
  - Ajuste `CURVE_POWER` (ex. `2.0` pour plus de contraste).
  - Ajuste `PROX_RADIUS` (ex. `64` pour un plus grand rayon).

---

## 🗺️ API & commandes (rappel)

- `/soundnode_add <nom_son>` — place `soundnode:speaker` et mémorise le son
- `/soundnode_play [gain]` — joue en boucle le son du bloc ciblé (met à jour `gain` si fourni)
- `/soundnode_stop` — arrête la lecture
- **Interaction** : clic droit sur le bloc → **Play/Stop**

---

## ✅ Compatibilité

- Testé avec **Luanti 5.13.0**.
- Multijoueur : OK (le son est joué côté client, l’atténuation dépend de la position du joueur).

---

## 📜 Licence

MIT — fais-en ce que tu veux, en gardant l’attribution.

---

## 🗓️ Changelog

- **v0.2** — Atténuation dynamique proximité + fondu progressif ; robustesse du `sound_play`.
- **v0.1** — Version initiale : node haut-parleur + commandes add/play/stop + clic droit.
