# Notice de fonctionnement et d'utilisation — Module Time Program & Arbitrage

## 1. Rôle et Vue d'Ensemble

Ce module gère le déclenchement programmé d'une charge ou d'un équipement (ex. : ballon d'eau chaude ECS) sur la base d'une liste dynamique d'horaires de début.

Il s'intègre dans une architecture modulaire en agissant comme un « demandeur » : il pilote un `input_text` de requête (`sanilhac_exterieur_salon_guirlande_time_program_arbitrator_request`) qui est ensuite évalué et synchronisé par le package central d'arbitrage (hub de priorités).

---

## 2. Architecture des Entités

| Type d'entité | Identifiant (ID) | Rôle / Description |
| --- | --- | --- |
| **Input Boolean** | `input_boolean.sanilhac_exterieur_salon_guirlande_time_program_enabled` | Autorise ou bloque globalement le fonctionnement du programme horaire. |
| **Input Text** | `input_text.sanilhac_exterieur_salon_guirlande_time_program_start_list` | Liste des heures de début au format `HH:MM`, séparées par des virgules (ex. : `06:00, 12:30, 19:00`). |
| **Input Text** | `input_text.sanilhac_exterieur_salon_guirlande_time_program_arbitrator_request` | Valeur de commande envoyée à l'arbitre (ex. : `10_on` ou `0_disable`). |
| **Input Text** | `input_text.sanilhac_exterieur_salon_guirlande_time_program_arbitrator_request_on_state` | Valeur personnalisée de la commande ON (par défaut : `10_on`). |
| **Input Text** | `input_text.sanilhac_exterieur_salon_guirlande_time_program_arbitrator_request_off_state` | Valeur personnalisée de la commande OFF (par défaut : `0_disable`). |
| **Binary Sensor** | `binary_sensor.sanilhac_exterieur_salon_guirlande_time_program_is_on` | État calculé (`on`/`off`) selon l'heure actuelle et la liste des horaires (maintien actif pendant 60 minutes après chaque heure de début). |
| **Automation** | `automation.sanilhac_exterieur_salon_guirlande_time_program` | Logique de contrôle qui évalue les plages et met à jour la requête d'arbitrage si l'état change. |
| **Scènes** | `scene.sanilhac_exterieur_salon_guirlande_time_program_scene_mode_enabled`<br>

<br>`scene.sanilhac_exterieur_salon_guirlande_time_program_scene_mode_disabled` | Permettent d'activer ou de désactiver proprement le programme et ses automatismes associés. |

---

## 3. Logique de Fonctionnement

1. **Évaluation horaire (Capteur binaire) :**
Le capteur `binary_sensor.sanilhac_exterieur_salon_guirlande_time_program_is_on` analyse chaque minute l'heure courante (`now()`) par rapport aux horaires configurés dans `sanilhac_exterieur_salon_guirlande_time_program_start_list`. Dès qu'une heure de début correspond, le capteur passe à l'état `on` et y reste pendant une durée fixe de **60 minutes**. La gestion gère automatiquement le passage à minuit.
2. **Arbitrage et Filtrage :**
L'automatisation `automation.sanilhac_exterieur_salon_guirlande_time_program` se déclenche soit lors du changement d'état du capteur binaire ou de l'activation globale, soit toutes les minutes via une tâche de fond (`time_pattern`).
* Elle vérifie que le programme est autorisé (`input_boolean ... enabled` à `on`).
* Elle compare la valeur actuelle de la demande d'arbitrage avec la valeur souhaitée.
* Si une modification est nécessaire, elle met à jour `sanilhac_exterieur_salon_guirlande_time_program_arbitrator_request` avec la chaîne définie (`10_on` ou `0_disable`), évitant ainsi toute écriture redondante si l'état est déjà correct.



---

## 4. Guide d'Utilisation au Quotidien

* **Modifier les plages horaires :**
Modifiez directement le texte de `input_text.sanilhac_exterieur_salon_guirlande_time_program_start_list` en séparant les heures par une virgule (ex. : `05:30, 13:00`). Les espaces superflus sont nettoyés automatiquement.
* **Désactivation temporaire :**
Basculez `input_boolean.sanilhac_exterieur_salon_guirlande_time_program_enabled` sur `off` (ou activez la scène *Désactiver time_program*). Cela force la suspension de la logique sans effacer vos horaires.
* **Personnalisation des commandes d'arbitrage :**
Si votre système d'arbitrage requiert des libellés de priorité ou des commandes spécifiques autres que `10_on` et `0_disable`, ajustez simplement les valeurs des champs `*_on_state` et `*_off_state`.