# Package `sanilhac_buanderie_chauffe_eau_shedding` — Détection de surcharge et transition vers le délestage

**Documentation technique et guide d'utilisation**

## 1. Présentation générale

### 1.1 Objectif

Ce package assure la détection d'une situation de surcharge électrique et déclenche, après une temporisation adaptée à son intensité, la transition vers la phase d'arbitrage du délestage.

Il constitue la première étape de la machine à états du système de gestion énergétique.

Son rôle est de ne pas déclencher systématiquement un délestage dès qu'un dépassement de seuil est constaté.

Il introduit une temporisation proportionnelle à la gravité du dépassement, permettant notamment :

- D'éviter les délestages provoqués par des pointes de consommation très brèves.
- De réagir rapidement lorsque la surcharge devient importante.
- De laisser davantage de temps lorsque le dépassement est modéré.
- De déclencher immédiatement le processus lorsque la situation est particulièrement critique.

### 1.2 Principe de fonctionnement

Le mécanisme repose sur trois automatisations et un timer.

| Élément | Fonction |
|---|---|
| `sanilhac_buanderie_chauffe_eau_shedding_transition_idle_to_overload_process` | Détecte une surcharge et démarre la temporisation |
| `sanilhac_buanderie_chauffe_eau_shedding_overload_timer_abort` | Annule la temporisation si les conditions de surcharge disparaissent |
| `sanilhac_buanderie_chauffe_eau_shedding_overload_timer_finish` | Déclenche la transition vers l'arbitrage à la fin du timer |
| `timer.sanilhac_buanderie_chauffe_eau_shedding_overload_timer` | Assure la temporisation |

La transition est réalisée par le passage de la machine à états :

`idle` → `shedding_arbitration`

---

## 2. Entités utilisées

### 2.1 Paramètres de configuration

| Entité | Fonction |
|---|---|
| `input_boolean.sanilhac_buanderie_chauffe_eau_shedding_enabled` | Active ou désactive le mécanisme |
| `input_number.sanilhac_buanderie_chauffe_eau_shedding_high_threshold` | Seuil haut de déclenchement du délestage |

Le seuil est exprimé dans la même unité que le capteur de facteur de charge.

### 2.2 Capteurs

| Entité | Fonction |
|---|---|
| `sensor.sanilhac_buanderie_chauffe_eau_shedding_threshold_high_load_factor` | Facteur de charge utilisé pour détecter et quantifier le dépassement |
| `sensor.sanilhac_buanderie_chauffe_eau_shedding_load_sum_current` | Courant total mesuré sur le réseau |

Le premier capteur détermine si le seuil est dépassé et sélectionne la temporisation.

Le second sert de sécurité supplémentaire : le courant total doit être supérieur ou égal à 1 pour autoriser le démarrage du processus.

### 2.3 Machine à états

| Entité | État concerné |
|---|---|
| `input_select.sanilhac_buanderie_chauffe_eau_shedding_state_machine` | `idle` |
| `input_select.sanilhac_buanderie_chauffe_eau_shedding_state_machine` | `shedding_arbitration` |

Le mécanisme n'intervient que lorsque la machine à états est dans l'état `idle`.

### 2.4 Timer

`timer.sanilhac_buanderie_chauffe_eau_shedding_overload_timer`

Configuration :

- Durée initiale : 01:00:00
- Icône : `mdi:timer-outline`
- Restauration après redémarrage : activée (`restore: true`).

La durée initiale est une valeur par défaut. La durée réellement utilisée est calculée par l'automatisation avant chaque démarrage du timer.

---

## 3. Fonctionnement détaillé

### 3.1 Détection du dépassement

L'automatisation `sanilhac_buanderie_chauffe_eau_shedding_transition_idle_to_overload_process` surveille :

- L'activation ou la désactivation du système.
- Les modifications du facteur de charge.
- Le démarrage de Home Assistant.
- Une vérification périodique toutes les minutes.

Pour autoriser le démarrage, quatre conditions doivent être réunies :

| Condition | Valeur attendue |
|---|---|
| Délestage activé | `on` |
| Machine à états | `idle` |
| Facteur de charge | Supérieur ou égal au seuil haut |
| Courant total | Supérieur ou égal à 1 A |

Si toutes les conditions sont satisfaites, le calcul de temporisation est exécuté.

### 3.2 Calcul de la temporisation

La temporisation dépend du facteur de charge constaté.

Le principe consiste à associer à chaque niveau de charge une durée minimale et une durée maximale.

Le système sélectionne ensuite aléatoirement une durée comprise entre ces deux limites.

#### Table des temporisations

| Facteur de charge | Délai minimum | Délai maximum |
|---:|---:|---:|
| 80 % | 300 s | 500 s |
| 85 % | 150 s | 250 s |
| 90 % | 75 s | 125 s |
| 95 % | 30 s | 60 s |
| 100 % | 5 s | 30 s |
| 105 % | 0 s | 5 s |
| 110 % | 0 s | 0 s |
| 115 % | 0 s | 0 s |
| 120 % | 0 s | 0 s |
| 125 % | 0 s | 0 s |

Les durées sont exprimées en secondes.

#### Interprétation

Le comportement recherché est le suivant :

- À 80 %, le système attend plusieurs minutes avant de délester.
- À 90 %, la réaction est plus rapide.
- À 100 %, la temporisation devient très courte.
- Au-delà de 105 %, la réaction est pratiquement immédiate.

La sélection aléatoire permet d'éviter une temporisation strictement identique à chaque déclenchement.

#### Exemple

Pour un facteur de charge de 90 % :

- Délai minimum : 75 secondes.
- Délai maximum : 125 secondes.
- Durée sélectionnée : par exemple 103 secondes.

Le timer est alors démarré avec une durée de :

`00:01:43`

### 3.3 Démarrage du timer

Avant de démarrer le timer, l'automatisation exécute systématiquement deux opérations :

1. Annulation du timer éventuellement en cours.
2. Démarrage du timer avec la nouvelle durée calculée.

Cette séquence garantit que la durée utilisée correspond au calcul effectué lors de cette exécution de l'automatisation.

### 3.4 Annulation de la temporisation

L'automatisation `sanilhac_buanderie_chauffe_eau_shedding_overload_timer_abort` surveille les mêmes variations principales que l'automatisation de détection.

Elle vérifie notamment :

- Que le délestage est activé.
- Que le timer est en cours.
- Que la machine à états est toujours dans `idle`.
- Que le facteur de charge est repassé sous le seuil haut.

Si ces conditions sont réunies, le timer est annulé.

Cette fonction évite de déclencher un délestage lorsque la surcharge a disparu pendant la période d'observation.

### 3.5 Fin de temporisation et transition

L'automatisation `sanilhac_buanderie_chauffe_eau_shedding_overload_timer_finish` écoute l'événement :

`timer.finished`

Elle vérifie que la machine à états est toujours dans `idle`.

Si cette condition est satisfaite, elle commande le changement d'état :

`idle` → `shedding_arbitration`

La responsabilité du package s'arrête à cette transition.

La suite du processus appartient à la logique d'arbitrage du délestage.

---

## 4. Cycle fonctionnel

Le cycle nominal peut être représenté ainsi :

```text
                 MACHINE À ÉTATS
                      idle
                       |
                       v
              Vérification surcharge
                       |
             +---------+---------+
             |                   |
        Pas de surcharge    Surcharge détectée
             |                   |
             v                   v
            idle          Calcul temporisation
                                 |
                                 v
                           Démarrage timer
                                 |
                    +------------+------------+
                    |                         |
              Charge repasse              Timer arrive
              sous le seuil               à expiration
                    |                         |
                    v                         v
              Annulation timer         Vérification état
                    |                         |
                    v                         v
                   idle              shedding_arbitration
```

---

## 5. Guide d'utilisation

### 5.1 Mise en service

Avant d'activer le système, vérifier :

1. Que les capteurs de courant sont disponibles.
2. Que le facteur de charge est correctement calculé.
3. Que le seuil haut est correctement paramétré.
4. Que la machine à états est dans `idle`.
5. Que le timer est disponible.

Activer ensuite :

`input_boolean.sanilhac_buanderie_chauffe_eau_shedding_enabled` = `on`

Le système est alors prêt à détecter une surcharge.

### 5.2 Réglage du seuil haut

Le seuil haut est paramétrable par :

`input_number.sanilhac_buanderie_chauffe_eau_shedding_high_threshold`

Il représente le niveau à partir duquel une situation de surcharge est considérée comme suffisamment importante pour engager le processus.

La valeur doit être cohérente avec l'échelle du capteur de facteur de charge.

### 5.3 Surveillance du fonctionnement

Pour contrôler le fonctionnement, il est recommandé de suivre les entités suivantes dans un tableau de bord technique :

| Entité | Information à surveiller |
|---|---|
| `input_boolean.sanilhac_buanderie_chauffe_eau_shedding_enabled` | Activation du système |
| `sensor.sanilhac_buanderie_chauffe_eau_shedding_threshold_high_load_factor` | Facteur de charge |
| `input_number.sanilhac_buanderie_chauffe_eau_shedding_high_threshold` | Seuil de déclenchement |
| `sensor.sanilhac_buanderie_chauffe_eau_shedding_load_sum_current` | Courant total |
| `timer.sanilhac_buanderie_chauffe_eau_shedding_overload_timer` | Temporisation restante |
| `input_select.sanilhac_buanderie_chauffe_eau_shedding_state_machine` | État de la machine |

Il est particulièrement utile d'afficher le timer avec son état et sa durée restante.

### 5.4 Désactivation

La désactivation s'effectue par :

`input_boolean.sanilhac_buanderie_chauffe_eau_shedding_enabled` = `off`

**Attention : dans la version actuelle du YAML, la désactivation ne garantit pas l'annulation d'un timer déjà en cours.** Ce point nécessite la correction décrite au chapitre 7.

---

## 6. Comportements particuliers

### 6.1 Redémarrage de Home Assistant

Le timer est déclaré avec :

`restore: true`

Cela permet de restaurer son état après un redémarrage de Home Assistant.

Toutefois, l'automatisation de détection possède également un déclencheur au démarrage de Home Assistant.

Il faut donc veiller à ce que cette automatisation ne redémarre pas systématiquement une temporisation déjà restaurée.

### 6.2 Facteur de charge très élevé

Pour les valeurs de 110 à 125 %, la temporisation est nulle.

Le déclenchement de la transition intervient donc pratiquement immédiatement.

### 6.3 Courant total nul

Même si le facteur de charge dépasse le seuil, le processus ne démarre pas lorsque le courant total est inférieur à 1 A.

Cette condition constitue une sécurité supplémentaire contre les déclenchements non pertinents.

---

## 7. Points de vigilance et améliorations recommandées

Cette section est importante : elle distingue le fonctionnement souhaité du comportement exact du YAML actuel.

### 7.1 Redémarrage intempestif du timer

L'automatisation de détection est déclarée en `mode: restart`.

Elle possède un déclencheur périodique toutes les minutes, mais également un déclencheur sur chaque changement du facteur de charge.

Or, à chaque nouvelle exécution, elle annule le timer puis le redémarre.

Conséquence : lorsque la surcharge persiste, le timer peut être continuellement réinitialisé avant son expiration.

Cela concerne particulièrement les temporisations de 75 à 500 secondes.

**Correction recommandée :**

- Supprimer le déclencheur périodique de l'automatisation de détection.
- Ajouter une condition vérifiant que le timer est `idle` avant de lancer une nouvelle temporisation.

Exemple de condition :

```yaml
      - condition: state
        entity_id: timer.sanilhac_buanderie_chauffe_eau_shedding_overload_timer
        state: "idle"
```

Cette modification permet de conserver la première temporisation calculée tant qu'elle est active.

L'automatisation d'annulation conserve, quant à elle, sa vérification périodique.

### 7.2 Désactivation pendant une temporisation

Actuellement, l'automatisation d'annulation exige que :

`input_boolean.sanilhac_buanderie_chauffe_eau_shedding_enabled` = `on`

Par conséquent, si le système est désactivé pendant une temporisation, cette automatisation ne peut pas annuler le timer.

Il faut modifier sa logique pour annuler le timer dans deux situations :

- Le système est désactivé.
- Le facteur de charge repasse sous le seuil haut.

Il est également recommandé d'ajouter une condition `enabled = on` à l'automatisation de fin de temporisation.

Ainsi, un timer qui arrive à expiration ne pourra pas engager le délestage après une désactivation.

### 7.3 Valeurs hors table de temporisation

Le calcul utilise :

```jinja
tempos.get(load_factor | int, [0,0])
```

Toute valeur absente de la table reçoit donc une temporisation nulle.

Il faut s'assurer que le capteur de facteur de charge ne retourne pas de valeurs inattendues ou non valides.

En particulier, une valeur supérieure à 125 % déclencherait une temporisation nulle.

### 7.4 Arrondi du facteur de charge

La table suppose que le facteur de charge correspond aux valeurs définies par pas de 5 %.

Si le capteur renvoie des valeurs intermédiaires, elles ne sont pas automatiquement ramenées au palier inférieur ou supérieur.

Par exemple, 92 % ne correspond à aucune clé de la table et entraîne donc une temporisation nulle.

Il convient de garantir que le capteur fournit bien les valeurs attendues.

---

## 8. Résumé des responsabilités

| Fonction | Responsabilité |
|---|---|
| Détection | Identifier le dépassement du seuil |
| Qualification | Vérifier que le courant total est significatif |
| Temporisation | Adapter le délai à l'intensité de la surcharge |
| Annulation | Interrompre le processus si la surcharge disparaît |
| Transition | Passer à la phase d'arbitrage du délestage |


### Philosophie de la temporisation adaptative et de la répartition du délestage

Le mécanisme de temporisation adaptative ne vise pas uniquement à filtrer les dépassements momentanés de consommation.

Il constitue également un mécanisme de coordination entre les différentes charges susceptibles d'être délestées.

Chaque charge candidate dispose de sa propre instance du package `sanilhac_buanderie_chauffe_eau_shedding`. Lorsqu'un dépassement est détecté, chaque instance détermine indépendamment une temporisation aléatoire, dont la plage dépend du niveau de surcharge constaté.

Cette indépendance permet d'étaler dans le temps les décisions de délestage.

L'objectif est de ne pas délester simultanément toutes les charges candidates, mais de laisser à chaque délestage effectué la possibilité de résoudre la situation de surcharge avant que les autres candidats n'arrivent à échéance.

Ainsi, lorsqu'une première charge est délestée et que le facteur de charge repasse sous le seuil de déclenchement, les temporisations encore en cours des autres candidats peuvent être annulées.

Ces charges conservent alors leur fonctionnement normal.

Le tirage aléatoire apporte également une forme d'équité statistique entre les charges : aucune charge ne bénéficie d'une priorité temporelle systématique. D'un épisode de surcharge à l'autre, chacune dispose d'une possibilité d'échapper au délestage.

**Le principe directeur est donc le suivant :**

> Délester progressivement, uniquement autant que nécessaire, en laissant à chaque charge candidate une chance de ne pas être délestée.

La temporisation adaptative assure ainsi une coordination décentralisée des candidats, sans nécessiter un ordonnanceur central chargé de définir à l'avance leur ordre de délestage.


**Principe architectural :**

Ce package ne décide pas quels équipements doivent être délestés. Il décide uniquement quand la situation justifie de transmettre la responsabilité à la logique d'arbitrage.

Cette séparation permet de faire évoluer indépendamment la détection des surcharges et les règles de délestage.



---

*Fin de la documentation — Package `sanilhac_buanderie_chauffe_eau_shedding` — Détection et transition vers le délestage.*