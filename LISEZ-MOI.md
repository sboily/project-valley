# Project Valley : de Grenoble à Briançon

[English version](README.md)

116 km de route réelle à l'échelle 1:1 (Vizille, Bourg-d'Oisans, barrage du Chambon, La Grave, col du Lautaret, Le Monêtier, vallée de Serre Chevalier,
Briançon et sa vieille ville dans les remparts de Vauban), prêts pour Godot 4.8.

## Jouer

**Sur un Mac** (processeur Apple, M1 ou plus récent) : télécharger [Project Valley pour Mac](https://github.com/sboily/project-valley/releases/latest)
(`.dmg`, 30 Mo), glisser le jeu dans Applications, puis le lancer.

*La version Windows arrive avec la prochaine publication, après la 0.14.0 : elle n'est pas encore sur la page de téléchargement.*

**Sur Windows** (Windows 10 ou 11 en 64 bits, carte graphique compatible Vulkan ou Direct3D 12, avec son pilote à jour) : télécharger
[Project Valley pour Windows](https://github.com/sboily/project-valley/releases/latest) (`-windows.zip`, 50 Mo), clic droit, « Extraire tout », puis lancer
`Project Valley.exe`. Le programme n'est pas signé : la première fois, Windows peut afficher « Windows a protégé votre ordinateur ». Cliquer sur « Informations
complémentaires », puis « Exécuter quand même », et seulement pour un fichier qui vient de cette page. Le décor, les réglages et les photos vont dans
`%APPDATA%\Project Valley` : pour enlever le jeu, supprimer ce dossier et le programme. Cette version est toute jeune : dites-nous comment elle tourne chez vous.

Le jeu demande d'abord où partir :

| Voyage | Route | À télécharger | Sur le disque |
| --- | --- | --- | --- |
| Serre Chevalier | Villar-d'Arêne → Briançon, par le col du Lautaret | 3,1 Go | 4,5 Go |
| Au départ de Grenoble | Grenoble → Vizille | 2,0 Go | 3,3 Go |
| Le trajet entier | Grenoble → Briançon, 116 km | 6,5 Go | 8,6 Go |

« Choisir les tronçons un par un » montre la liste à la place. Pendant que le décor arrive, on se prépare : voiture, peinture, plaque, saison
et heure du départ. Le bouton « Rouler » s'allume dès que le premier tronçon est là, et la suite s'ajoute pendant qu'on roule. Si on ferme le jeu, le
téléchargement reprend au lancement suivant. Le jeu cherche ensuite, en quelques secondes, les réglages de l'image que l'ordinateur tient à 60 images par
seconde, et le voyage commence par un film. La radio (0,2 Go) et les montées du col du Galibier (230 Mo) et du col du Granon (275 Mo) s'ajoutent à
part, si on veut : Menu > Décor.

Là où le décor manque, une barrière ferme la route. Le jeu prévient trois kilomètres avant : la touche E (B à la manette) télécharge la suite sans
s'arrêter, et la barrière disparaît quand elle est là.

**Mises à jour** : quand une nouvelle version du jeu est sortie, l'accueil le dit en haut à droite, et le bouton ouvre la page de téléchargement.
Sur un Mac, glisser le nouveau jeu dans Applications à la place de l'ancien ; sur Windows, remplacer `Project Valley.exe` par le nouveau : les réglages, les résultats et le décor sont gardés. Le décor se met à jour
à part, depuis le jeu : « Décor : mise à jour » apparaît dans le menu, seul ce qui a changé est téléchargé, puis un
bouton redémarre le jeu pour s'en servir.
Le numéro de version (« Version 0.14.0, décor 16 ») figure en bas à droite de l'accueil, de la pause et de la page du décor,
ainsi que dans le titre de la fenêtre. L'onglet « À propos » de « Réglages et commandes » regroupe la version, les crédits et les licences.

**Depuis le code**, avec Godot 4.8 : double-cliquer sur `play.command` (ou ouvrir `godot/project.godot` dans Godot, puis F5).

Le menu d'accueil propose de reprendre le voyage jusqu'au chalet, de repartir là où la partie s'est arrêtée, ou de choisir un départ sur la carte : cliquer n'importe
où sur une route (la carte s'agrandit à la molette et se déplace à la souris), choisir le sens, puis Partir. Un double-clic part
tout de suite. La liste de gauche mène directement aux villes et villages.

« Partir pour le chalet » montre la route et ses sept étapes : Vizille, Le Bourg-d'Oisans, le lac du Chambon, La Grave, le col du Lautaret,
Le Monêtier-les-Bains et le chalet, au-dessus de Villeneuve. On choisit la voiture, la saison, l'heure et la météo, puis on part. Arrêtez-vous où vous
voulez, quittez le jeu, faites une course ou allez ailleurs : « Reprendre le voyage » vous remet au même endroit, avec la même voiture, à la
même heure et avec la même essence. À l'arrivée, le jeu montre les chiffres de tout le voyage.

En route, six panneaux bleus avec un appareil photo signalent les arrêts photo, tous facultatifs. Arrêtez-vous à côté, appuyez sur E (B à la manette) :
la famille descend, le retardateur tourne, et la photo de votre voiture va dans le carnet de voyage. La septième se prend devant le chalet. Le carnet
s'ouvre depuis la page du voyage ; les photos sont de simples fichiers JPG, et un bouton ouvre leur dossier.

Le voyage s'ouvre par une cinématique de 34 secondes. La voiture vous attend
sur le cours Lafontaine. Pour prendre le volant tout de suite, cliquez sur « Passer », appuyez sur Entrée ou Échap,
ou utilisez A ou B à la manette (Croix ou Rond sur PlayStation). Une reprise de partie ou un départ depuis la carte
vous donne directement le volant. Si le décor de Grenoble n'est pas installé, le départ se fait au premier endroit ouvert, par exemple
Villar-d'Arêne, qui a son propre film. Le premier départ est réglé à 9 h. Vous pouvez choisir une autre heure avant de partir.

Depuis le bouton jaune, appuyez sur la flèche droite du clavier ou de la croix directionnelle pour accéder au carnet de route,
puis à « Changer de voiture » et à « Heure et météo ». Dans les réglages, les flèches gauche et droite changent la valeur sélectionnée.
Dans l'onglet « Son », on peut aussi faire glisser les curseurs à la souris.

La flèche du haut mène du bouton jaune à « Plein écran », en haut à droite de l'accueil et de la pause. F11, Alt + Entrée
et, sur un Mac, Ctrl + Cmd + F et le bouton vert de la fenêtre agrandissent aussi l'image. Le jeu rouvre comme on l'a laissé.

| Action | Clavier | Manette (Xbox / PlayStation) |
| --- | --- | --- |
| Accélérer, freiner / reculer | ↑ ↓ ou W S (Z S en AZERTY) | gâchettes RT / LT (R2 / L2) |
| Tourner | ← → ou A D (Q D en AZERTY) | stick gauche |
| Frein à main | Espace | A / croix |
| Changer de vue : arrière, arrière plus haute, avant, intérieure | C ou V | Y / triangle |
| Tourner la caméra autour de la voiture | souris, bouton enfoncé (ou deux doigts sur le pavé tactile) | stick droit |
| Éloigner, rapprocher la caméra | molette ou pincement | |
| Caméra libre (drone) | F | clic du stick droit |
| Phares (la nuit, ils s'allument seuls : pleins phares) | L | X / carré |
| Klaxon, tant qu'on appuie | K | clic du stick gauche (L3) |
| Clignotant gauche, droit (encore une fois : éteint) | B, N | croix directionnelle gauche, droite, appui bref |
| Feux de détresse | J | croix directionnelle haut, appui bref |
| Avancer, reculer l'heure : dix minutes, ou en continu si on maintient | H, G | à choisir dans les réglages |
| Faire le plein à une pompe, appeler la dépanneuse (panne ou panne sèche), télécharger la suite avant une route fermée | E | B / rond |
| Remettre sur la route, là où on l'a quittée et dans le sens où l'on roulait | R | croix directionnelle bas |
| Afficher ou cacher la petite carte ronde | I | à choisir dans les réglages |
| Carte | M | Select / Back |
| Village suivant / précédent | Page suiv. / Page préc. | croix directionnelle droite / gauche, appui long (presque une seconde) |
| Radio | T | croix directionnelle haut, appui long |
| Station précédente, suivante | Y, U | une fois les carrés affichés : LB, RB ou croix gauche, droite |
| Morceau suivant de « Ma musique » | O | une fois les carrés affichés : croix bas |
| Menu | Échap ou P | Start |

Le clignotant s'éteint seul quand le virage est fini, comme sur une vraie voiture : pas dans une courbe douce, ni si l'on tourne de l'autre côté. Il se voit sur la planche de bord, au-dessus de la vitesse dans les autres vues,
et sur la carrosserie, de jour comme de nuit. Les voitures de la circulation restent sur la route principale : elles ne mettent que leurs feux de détresse, après un choc.

La caméra revient seule derrière la voiture après quelques secondes de route ; à l'arrêt, elle reste où on l'a mise.
Dans la vue avant, on ne voit pas la voiture, seulement la route (et son ombre). Le jeu retient la vue choisie, qui se règle aussi dans Menu > Réglages > Conduite.

Dans la vue intérieure, chaque voiture a sa planche de bord. Les compteurs marchent (vitesse, régime, rapport, essence, eau, voyants des phares et de la réserve) ; l'écran du milieu montre la carte des routes autour, le prochain village, l'altitude,
l'heure et la route où l'on est ; les trois rétroviseurs montrent la route derrière. Le vieux camion n'a pas d'écran : le lieu y reste écrit en bas de l'image. Ce qui se règle :

- Menu > Réglages > Conduite > « Angle de la vue intérieure » : plus large, on voit mieux la planche de bord et les côtés ; plus serré, la route paraît plus proche ;
- Menu > Réglages > Affichage > « Rétroviseurs de la vue intérieure » : « Reflet du ciel » rend 10 à 15 % d'images par seconde ;
- Menu > Réglages > Affichage > « Vitesse et lieu écrits dans la vue intérieure » : « Aussi à l'écran » remet les grands chiffres en bas de l'image.

En caméra libre, le jeu est en pause et on vole où l'on veut, le paysage se charge en chemin :

| Action | Clavier et souris | Manette |
| --- | --- | --- |
| Regarder | souris | stick droit |
| Voler | mêmes touches que pour conduire | stick gauche |
| Monter, descendre | E ou Espace, Q (A en AZERTY) | gâchettes RT / LT (R2 / L2) |
| Plus vite | Maj | |
| Vitesse de croisière | molette ou pincement | RB / LB (R1 / L1) |
| Partir en ULM, de l'endroit où l'on est | C | Y / triangle |
| Revenir à la voiture | F ou Échap | clic du stick droit ou B / rond |

En ULM, on visite pendant que la vallée vit : la circulation, les télécabines, les skieurs. On part de la caméra libre (touche C), ou de Menu > « Voler en ULM », au-dessus de la voiture :

| Action | Clavier et souris | Manette |
| --- | --- | --- |
| Tourner | ← → ou A D (Q D en AZERTY) | stick gauche |
| Monter, descendre | E ou Espace, Q (A en AZERTY) | stick gauche : tirer, pousser (ou RB / LB, R1 / L1) |
| Plus vite, moins vite | ↑ ↓ ou W S (Z S en AZERTY) | gâchettes RT / LT (R2 / L2) |
| Regarder autour de soi | souris, bouton enfoncé | stick droit |
| Rapprocher, éloigner la caméra | molette ou pincement | |
| Changer de vue : derrière, place du pilote, aile | C | Y / triangle |
| Revenir à la voiture | F | clic du stick droit |

Au volant : le tourner pour s'incliner, les pédales pour la vitesse, les palettes pour monter et descendre.

Sans rien toucher, il va tout droit, à plat, à 80 km/h. Il vole de 50 à 150 km/h, jusqu'à 4 900 m d'altitude, au-dessus de tout le trajet et jusqu'à 8 km de part et d'autre. Il ne décroche pas et ne casse pas :
contre une pente ou un toit, il s'écarte. On peut se poser dans un pré ou sur la route, rouler et repartir. Le lieu, l'altitude, la hauteur au-dessus du sol et la montée s'affichent en bas à gauche.
La voiture attend là où on l'a laissée. Pour un seul joueur, hors des courses.

**Langue** : le jeu suit celle du système, français ou anglais ; Menu > Réglages > Affichage > « Langue » la change tout de suite. Les noms de lieux et les panneaux restent en français, comme en vrai.

Les commandes du premier tableau se changent dans Menu > Réglages, où se trouvent aussi la distance d'affichage, les ombres, l'herbe, la
finesse de l'image, le plein écran, la sensibilité de la direction, les vibrations, l'aide à la trajectoire,
la circulation (aucune, légère, normale, dense), les passants, les dégâts, la vitesse à laquelle le réservoir se vide et le volume du moteur, de la radio et des autres sons.

## Radio

T, ou la croix directionnelle maintenue vers le haut un court instant, allume la radio et montre ses carrés en haut de l'écran : arrêt, quatre stations, et « Ma musique ». Celui qu'on écoute est
plus grand, avec son nom et le titre du morceau. On passe de l'un à l'autre avec Y et U, avec LB et RB, avec la croix, ou avec la molette du volant : la musique change tout de suite. Encore T, ou la
croix vers le haut, pour éteindre. Les carrés s'en vont trois secondes après le dernier geste, et les boutons servent de nouveau à conduire. En boîte manuelle, LB et RB continuent de passer les rapports : il reste la croix.

| Station | Musique |
| --- | --- |
| Radio Belledonne | jazz |
| Romanche Blues | blues |
| Écrins Rock | rock |
| 2058 FM | techno (l'altitude du col du Lautaret) |

Comme sur une vraie radio, on tombe au milieu d'un morceau, et chaque station continue pendant qu'on en écoute une autre. Loin dans un tunnel, elles grésillent. Cette musique est libre ; ses auteurs sont
dans [docs/music.md](docs/music.md). Dans le jeu installé, les stations se téléchargent à part : Menu > Décor.

**Ma musique** : Menu > Réglages > Son > « Ma musique », puis choisir un dossier. Le jeu joue ses fichiers MP3, Ogg et WAV, et ceux des dossiers qu'il contient, dans le désordre ; O passe au morceau suivant. Les fichiers
d'autres formats (M4A, FLAC) ou protégés contre la copie ne peuvent pas être lus. Les fichiers restent où ils sont, et rien n'est envoyé nulle part.

Le même onglet règle le volume de la radio, si elle est étouffée quand on voit la voiture de l'extérieur, et si les stations grésillent dans les tunnels. À deux, il n'y a qu'une radio, et chacun peut s'en servir.

## Volant Logitech G923

Le volant ne fonctionne pour l'instant qu'avec la version Mac. Sur Windows et Linux, le jeu ne l'écoute pas, car ses pédales dérangeraient les menus.

Brancher le volant (version PlayStation / PC) en USB, avec son bloc d'alimentation et son pédalier : il tourne tout seul pour se régler, puis le jeu le reconnaît, même en cours de partie. Rien à installer. Dès
qu'on le tourne ou qu'on appuie sur une pédale, c'est lui qui conduit ; une touche ou une manette de conduite reprend la main.

| Volant | Action |
| --- | --- |
| Palettes gauche et droite | rapport inférieur, supérieur (boîte manuelle) |
| × / Rond / Carré / Triangle | frein à main / faire le plein / phares / vue |
| R2 | klaxon |
| L3 / R3 | clignotant gauche, droit |
| L2 | feux de détresse |
| Options / Share | menu / carte |
| Croix : bas, gauche, droite | remettre sur la route, village précédent, suivant |
| + et – | avancer, reculer l'heure |
| Molette rouge : appuyer, tourner | radio, station précédente ou suivante |
| Croix : haut | morceau suivant de « Ma musique » |
| Dans les menus | croix ou molette rouge pour se déplacer, × ou Entrée pour valider, Rond pour revenir |

Menu > Réglages > Volant montre en direct l'angle, les pédales et le dernier bouton, et règle la force, l'amplitude (270 à 900°, 720° au départ) et les boutons. Le volant tire vers la ligne droite d'autant plus que la voiture
tourne fort, s'allège quand l'avant va glisser, tremble dans l'herbe et quand l'antiblocage travaille ; les diodes montrent le régime. Au volant, la « sensibilité de la direction » ne sert pas : les roues suivent l'angle, sans correction.

**Boîte manuelle** : Menu > Réglages > Volant ou Conduite, pour chacun des deux joueurs. Palettes, X et Z (la touche W d'un clavier AZERTY), ou RB et LB d'une manette. Le rapport et le compte-tours s'affichent à côté de la vitesse et passent
au rouge quand il faut changer. À l'arrêt en première, rapport inférieur enclenche la marche arrière : c'est alors l'accélérateur qui fait reculer. Avec le volant, la pédale d'embrayage débraye, sans être obligatoire ; le moteur ne cale pas.
En boîte automatique, au volant, il faut relâcher le frein à l'arrêt puis appuyer de nouveau pour reculer. Pour repartir, l'accélérateur freine d'abord, puis fait avancer. Les deux feux blancs à l'arrière s'allument en marche arrière.

## À deux, en écran partagé

Menu > Jouer à deux : l'écran se coupe en deux, côte à côte ou l'un au-dessus de l'autre. Le joueur 1 a la plaque rouge, le joueur 2 la bleue ; chacun a sa voiture,
sa vue, son réservoir, son klaxon et ses vibrations. Les voitures se touchent vraiment, et la circulation compte avec les deux. Si les deux prennent la même voiture, celle du joueur 2 change de couleur.

| Manettes branchées | Joueur 1 | Joueur 2 |
| --- | --- | --- |
| Deux | la première, ou le clavier et la souris | la deuxième |
| Une | clavier et souris | la manette |
| Le volant et une manette | le volant ou le clavier | la manette |
| Le volant seul | le volant | le clavier |
| Aucune | Z Q S D (W A S D en QWERTY), espace, et le reste du clavier | flèches ; frein à main : Entrée ; les trois touches à gauche de Maj droite : klaxon, remise sur la route, vue ; les deux à gauche d'Effacer : clignotants ; Effacer : détresse |

« Échanger les commandes » inverse les deux ; dans cette page, appuyer sur un bouton éclaire le joueur à qui il appartient. Une manette branchée en cours de partie va au joueur qui n'en a pas.
Les deux peuvent ouvrir le menu, qui met tout le monde en pause. La carte emmène les deux voitures, l'une derrière l'autre.

**Les joueurs restent à moins de 2 km l'un de l'autre.** Au-delà, un message et un compte à rebours de 10 secondes s'affichent ; s'ils ne se sont pas rapprochés, le joueur 2 est ramené sur la
route, juste derrière le joueur 1 et à la même allure. La distance de l'autre s'affiche sous la plaque. Croix du bas (ou R) remet seulement sa propre voiture sur la route.

À deux, il n'y a pas de caméra libre. Le paysage est dessiné deux fois : sur le Mac où le jeu a été fait (M5 Max), 45 à 70 images par seconde au lieu de 60 à 100. Si besoin, baisser la finesse de l'image ou les ombres.

## Le col du Galibier

Au col du Lautaret, la D 902 part vers le col du Galibier : 8,9 km de lacets jusqu'à 2 642 m. C'est un décor à part (230 Mo), que personne n'est obligé de
télécharger : Menu > Décor > « Montée du col du Galibier ». Il lui faut le tronçon de La Grave au Monêtier.

- **Y aller** : tourner au Lautaret, choisir un départ sur la carte (la route est en jaune), ou faire la course « Montée du col du Galibier ». Le tableau de
  bord compte alors les kilomètres depuis le Lautaret.
- **En hiver**, la route est fermée, comme tous les ans : une barrière « Route barrée » l'arrête au Lautaret. Elle s'ouvre pour une course, ou si on part de plus
  haut avec la carte.
- La route s'arrête 300 mètres après le col : la descente vers Valloire et le tunnel n'existent pas dans le jeu.

## Le col du Granon

Au rond-point de Chantemerle, prendre la direction de Saint-Chaffrey : la petite route du Granon monte par Villard-Laté jusqu'à 2 413 m, 11,7 km à 9 % de
moyenne, et s'arrête au parking du col, au milieu des casernes. C'est aussi un décor à part (275 Mo) : Menu > Décor > « Montée du col du Granon ». Il lui faut le
tronçon du Monêtier à Briançon.

- La vraie route est étroite, sans aucune ligne peinte. Elle fait 5 mètres de large dans le jeu, un mètre de plus qu'en vrai, pour qu'on puisse se croiser.
- La vraie n'a de glissière qu'au-dessus de Saint-Chaffrey, en rondins. Le jeu en ajoute de semblables là où on tomberait.
- **En hiver**, une barrière la ferme au km 5,7, après les dernières maisons. Elle s'ouvre pour la course, ou si on part de plus haut avec la carte.

## Courses

Menu > Faire une course : choisir l'épreuve, le nombre d'adversaires (1 à 7), leur niveau, puis « Au départ ! ». La caméra remonte la grille jusqu'à votre voiture
(accélérer passe cette présentation, et « Recommencer la course » s'en dispense), puis trois feux rouges s'allument l'un après l'autre sur le portique, rappelés en petit en haut de l'image : au vert, partez.

| Course | Longueur | Dénivelé |
| --- | --- | --- |
| Traversée du Monêtier | 3,2 km | descend de 87 m |
| Rampe des Commères | 5,4 km | monte de 261 m |
| Montée au Lautaret, Descente vers La Grave (la même dans l'autre sens) | 10,1 km | 551 m |
| Montée du col du Galibier (décor à part) | 8,3 km | monte de 570 m |
| Montée du col du Granon (décor à part) | 11,1 km | monte de 1 025 m |
| Descente vers Le Monêtier | 12,0 km | descend de 528 m |
| Du Bourg-d'Oisans à La Grave | 26,3 km | monte de 741 m |
| Du Monêtier à Briançon | 12,9 km | descend de 131 m |
| Le trajet entier | 114 km | arrive 1 102 m plus haut |
| Sur mesure | d'un village à un autre, au choix | |

- **Type de course**, dans la même page, sur n'importe quelle épreuve :
  - **Premier à l'arrivée** : la course habituelle ;
  - **Élimination** : de 12 à 24 voitures au départ, et vous aux deux tiers de la grille. À chaque point de passage, un portique bleu au-dessus de la route, seules les premières continuent : avec 24 voitures et 4
    éliminées par passage, 20 passent le premier, 16 le deuxième, et les 4 dernières se disputent la victoire. Dès que la dernière place est prise, toutes celles qui suivent sont éliminées. Votre rang
    s'affiche en rouge quand il ne suffirait pas. Une épreuve courte a moins de points de passage et élimine plus de voitures à chacun ;
  - **Contre la montre** : seul sur la route, il faut atteindre chaque point de passage avant la fin du chrono. Il redonne alors du temps, en plus de ce qui restait. Il y en a jusqu'à 15 ; le temps accordé dépend
    de la difficulté, de la route et de votre voiture. Pas de points au classement.
  Ces deux types ont leurs propres meilleurs temps.
- **Points** : 10, 8, 6, 5, 4, 3, 2, 1 selon l'ordre d'arrivée. Le classement général les additionne d'une course à l'autre, adversaires compris. Il se lit à tout moment dans
  Menu > Classement des courses, à l'accueil comme en pause, et se remet à zéro dans cette page. Le meilleur temps de chaque
  joueur est gardé pour chaque course.
- **Adversaires** : Chamois, Marmotte, Bouquetin, Hermine, Tétras, Gypaète et Truite ont leur nom en petit au-dessus de la voiture et leur couleur sur la ligne de progression, en haut de l'image. Ils conduisent de vraies voitures,
  avec la même physique que la vôtre, dont la puissance est ramenée à celle de votre voiture : changer de voiture ne rend pas la course plus facile. Contre le vieux camion, ils prennent des camions.
- **Leur allure** :
  - « Normal » : l'allure de leur niveau, quoi que vous fassiez.
  - « Ils vous attendent » : devant vous ils ralentissent, derrière ils accélèrent un peu.
  - « Toujours près de vous » : même si vous êtes bien plus fort que leur niveau, il y en a toujours un à une ou deux secondes derrière vous. Ils trichent pour revenir, pas pour doubler : à côté de vous et devant,
    ils roulent à l'allure de leur niveau, et ceux qui s'échappent vous attendent. Une erreur coûte une place, qu'on peut reprendre. À deux, chacun a ses adversaires.
- « Circulation » : la route est fermée aux autres voitures, sauf si on le demande. Avec la circulation, les adversaires restent dans leur file, doublent quand la voie d'en face est libre, et ont parfois des accidents.
- R (croix du bas) remet sur la route, là où on l'a quittée : un raccourci ne compte pas. En course, le réservoir ne se vide pas ; la carte et le changement de voiture attendent la fin.
- **À deux** : c'est le joueur en retard qui est ramené derrière l'autre au-delà de 2 km, et seulement tant que personne n'est arrivé.
  Il ne gagne pas de place : il revient derrière l'adversaire qui était juste devant lui, et les adversaires qui étaient entre les deux joueurs se rapprochent aussi, dans le même ordre. Contre la montre, le temps qu'il aurait
  mis sur la route sautée s'ajoute au sien. Son temps ne compte pas pour les records. La course se termine quand les deux ont franchi la ligne ; pour les adversaires encore en route,
  le temps est calculé d'après leur allure (« environ »).

**Conduite accompagnée**, pour un enfant : dans la page de la course, dans celle du jeu à deux, ou dans Réglages > Conduite. Il suffit d'accélérer : la voiture suit la route, freine avant les virages et contourne ce qui la gêne ; gauche
et droite la déplacent sur la chaussée. En course, son allure suit le niveau des adversaires, jusqu'à « Difficile ». Elle ne marche que sur le trajet Grenoble – Briançon : ailleurs, la conduite redevient normale.

## La vieille ville de Briançon

La route principale se termine au Champ de Mars, devant les remparts. Pour visiter la Cité Vauban, tourner juste avant, entrer par la porte de Pignerol
et descendre la Grande Rue, « la Grande Gargouille », avec son ruisseau au milieu ; ou choisir un départ dans ses rues sur la carte. Toutes les rues
où une voiture passe sont ouvertes : place d'Armes, collégiale, rue du Temple, porte d'Embrun, pont d'Asfeld au-dessus des gorges de la Durance.

Le reste de la ville, en bas, est ouvert aussi : Sainte-Catherine et ses commerces, la gare avec ses quais et son train, la voie ferrée, son passage à niveau et ses ponts. Deux bus de ville tournent de la gare au centre.
La carte propose dix-sept points de départ en ville. Six donnent accès au parc de la Schappe, aux jardins de Rosenheim, Jean Rousson,
d’Independencia et Chanoine Motte, ainsi qu’au square de Termier. Le GPS s’arrête dans la rue près de chaque entrée.
Sur l’avenue du Général de Gaulle, le jardin côté voies ferrées est visible juste avant la gare.

En balade solo à Briançon, ouvre la carte et choisis un de ces lieux ou clique sur une rue. **Y aller en voiture** (G au clavier ou Y à la manette)
active le GPS depuis ta position. Suis la ligne turquoise sur la minicarte ou sur l'écran de bord. Le trajet se recalcule si tu fais un détour
et s'efface à l'arrivée. Pour arrêter le guidage avant d'arriver, rouvre la carte et choisis **Arrêter le GPS** à ta position.
**Partir d'ici** déplace directement la voiture au point choisi.

## Les cascades

Deux cascades se voient, et s'entendent, depuis la route. Le Voile de la Mariée, ou cascade de la Pisse, tombe de 230 m de la falaise de Mizoën, peu après
le lac du Chambon : regarder derrière soi à gauche au km 67,8, ou à droite en descendant. Le Saut de la Pucelle se cache au fond de sa gorge au-dessus
des Fréaux, à gauche au km 75,6, juste avant La Grave. L'hiver, elles sont gelées.

## Serre Chevalier

La vallée commence au col du Lautaret. Après Le Lauzet et Le Casset, la vieille télécabine rouge, à droite, annonce Le Monêtier-les-Bains. Dans l'autre
sens, le panneau lumineux à la sortie du village dit si les cols sont ouverts et quel temps il y fait. De là à Briançon, les onze ronds-points de la route
ressemblent aux vrais : sculptures, fleurs, murets. Chaque arrêt a son abribus, là où il y en a un en réalité.

**Les navettes** passent à leurs vraies heures : celles de la saison d'hiver quand c'est l'hiver dans le jeu, celles de l'intersaison sinon. Chaque arrêt
porte son nom et ses horaires : s'arrêter devant pour les lire, et attendre la prochaine. Il faut de la circulation (réglages > Conduite).

**Les fleurs et les arbres.** Massifs des ronds-points, fleurs au pied des maisons, prés fleuris et épilobes au bord de la route : l'hiver, la neige les cache.
Bouleaux, peupliers, érables, épicéas bleus et thuyas poussent dans les jardins.

## Les passants

Dans les villes et les villages, des gens marchent sur les trottoirs, s'arrêtent pour discuter, regardent la montagne ou téléphonent. Les endroits les plus animés
sont la rue principale du Monêtier-les-Bains (km 101,3), Chantemerle (km 109,7) et la vieille ville de Briançon. Les rues se remplissent le matin, sont pleines vers
11 h et 17 h, et presque vides la nuit. Sous la pluie, ceux qui sortent quand même ont un parapluie ; l'hiver, tout le monde est habillé chaudement.

Au passage piéton, ils regardent et attendent que la route soit libre. La circulation s'arrête pour eux, et si vous vous arrêtez, ils traversent devant vous. Si une
voiture monte sur le trottoir, ils s'écartent en courant : on ne peut blesser personne. Pendant une course sur route fermée, personne ne traverse. Menu > Réglages >
Conduite > « Passants dans les rues » règle leur nombre : aucun, peu, normal, beaucoup.

## Les remontées mécaniques

Du Monêtier-les-Bains à Briançon, les pentes de droite portent les cinquante remontées mécaniques de la vallée, là où elles sont en réalité. On les voit
surtout à la sortie du Monêtier (km 102), à l'arrivée à Villeneuve (km 105,4 à 107) et à Chantemerle (km 109,7). L'hiver, toutes tournent de 9 h à 16 h 45 ; l'été, quelques télécabines et télésièges seulement. La nuit, en automne et par orage, rien ne bouge.

## Les pistes de ski

L'hiver, les pentes de Serre Chevalier ont leurs 240 km de pistes, avec leur neige damée, leurs jalons et leurs canons à neige. Skieurs et snowboardeurs descendent de
9 h à 17 h : plus nombreux en fin de matinée et en début d'après-midi, moins quand il neige, aucun par orage. La piste que l'on voit le mieux est celle qui finit à
Chantemerle (km 109,7). Au fond de la vallée, entre Le Monêtier et Villeneuve, des skieurs de fond suivent la Guisane. De 17 h 30 à 23 h, et avant 8 h, les
points lumineux qui montent dans le noir sont les dameuses.

## Heure, météo et saison

L'heure s'affiche en haut à droite. Touches H et G en roulant (et en caméra libre), ou Menu > Heure et météo : un curseur sur les
24 heures, neuf moments tout prêts (en ce moment, aube, midi, coucher du soleil, nuit étoilée…), la vitesse à laquelle le temps passe (arrêté, une heure
en 6 minutes…), la lune (absente, croissant, demi-lune, pleine). Pour voir le plus d'étoiles : nuit étoilée, sans lune, phares éteints.

La météo se choisit au même endroit : dégagé, quelques nuages, couvert, pluie, forte pluie, orage, chute de neige, brouillard, ou « Selon les lieux » : beau
à Grenoble, de la pluie dans la vallée de la Romanche, un orage sur La Grave, du brouillard dans la plaine du Bourg-d'Oisans, un col dans les nuages, et le ciel bleu vers Briançon.
**La route mouillée glisse** : il faut environ un tiers de distance en plus pour s'arrêter (24 m au lieu de 18 depuis 70 km/h), et sous une forte pluie les pneus commencent à flotter au-dessus de 70 km/h. Les phares s'allument
tout seuls. Les tunnels et le sol sous les auvents des stations restent secs. Après la pluie, la route met environ deux minutes à sécher, et les flaques davantage. En hiver, la pluie devient de la neige en
altitude ; avec « Chute de neige », il neige partout et le paysage blanchit peu à peu. Aux autres saisons, la neige fond en touchant le sol.

Par temps d'orage, les éclairs illuminent toute la vallée un instant. Le tonnerre arrive ensuite, le temps que le son fasse le chemin : comptez trois secondes par
kilomètre. Les éclairs restent doux pour les yeux, jamais plus de trois par seconde ; s'ils vous gênent, choisissez une autre météo.

Depuis le volant, la pluie s'accumule sur le pare-brise et coule vers le bas, ou vers le haut quand on roule vite. Les essuie-glaces partent tout seuls, et se
pressent quand il pleut fort ou quand on roule vite.

Dans le brouillard, on voit de 130 à 350 m devant soi. Côté Grenoble, il s'arrête à 860 m d'altitude : la route en sort juste après le tunnel des Commères,
et on le voit alors d'en haut, comme une mer de nuages. Côté Briançon, il s'arrête à 1 530 m : on y entre en arrivant au Monêtier-les-Bains.

« Météo réelle » est celle qu'il fait en ce moment même le long de la route, de Grenoble à Briançon : nuages, pluie, orages, neige, brouillard, vent et, en hiver,
altitude où commence la neige. Elle vient d'[Open-Meteo.com](https://open-meteo.com) et se relit toutes les dix minutes ; sans Internet, la dernière lue sert pendant
trois heures, puis la météo change selon les lieux. Le bouton **En ce moment** la choisit en même temps que l'heure des horloges de la vallée et la saison du
calendrier : le soleil se lève et se couche dans le jeu quand il le fait là-haut. Dès qu'on touche à l'heure, l'horloge repart de là.

La saison se choisit elle aussi au même endroit. Été : 10 août. Automne : 18 octobre, avec des jours plus courts et un soleil plus bas ; les feuillus vont de l'or au rouge,
les mélèzes sont dorés, les sapins et les pins restent verts, les alpages sont roux, les feuilles tombent et s'amassent au bord de la route, une première neige poudre
les sommets et la brume traîne le matin au fond des vallées.

Hiver : 26 janvier. La neige apparaît par plaques à 700 m, vers Bourg-d'Oisans, et s'épaissit en montant ; cette altitude se change au même endroit (« Neige sur le
paysage », de Grenoble à 1 300 m). La route reste noire jusqu'à La Grave ; un peu après, la neige gagne les bords, puis l'entre-deux des traces de roues, et couvre tout
avant le col du Lautaret. De l'autre côté elle tient plus bas : elle couvre encore la route au Monêtier, puis s'éclaircit jusqu'à Briançon. Les tunnels et la galerie du col restent secs. Les feuillus n'ont plus de feuilles, les mélèzes plus d'aiguilles.

**La route enneigée glisse** : il faut environ deux fois plus de distance pour s'arrêter (31 m au lieu de 14 depuis 60 km/h). Les voitures de la circulation y roulent plus doucement.

## Carburant

La jauge est au-dessus du compteur, avec les litres et les kilomètres possibles au rythme du moment. La consommation vient de la puissance que le moteur fournit :
elle monte dans les côtes, à grande vitesse et pied au plancher, et tombe à zéro en descente, pied levé. Par défaut le réservoir se vide quatre fois plus vite qu'en vrai,
pour qu'un trajet complet demande un arrêt ; Menu > Réglages > Conduite > « Le réservoir se vide » : jamais, comme en vrai, 4 ou 8 fois plus vite.

Huit stations-service : Grenoble (km 3,4), Le Pont-de-Claix (km 10), Vizille (km 18), l'entrée du Bourg-d'Oisans (km 48), La Grave (km 76,5), la sortie du Monêtier-les-Bains (km 102), Villeneuve (km 107) et Le Moulin Baron, juste avant Chantemerle (km 108).
En venant de Grenoble elles sont à droite, sauf celle de Villeneuve. Elles sont sur la carte et dans la liste des départs.
S'arrêter le long d'une pompe, d'un côté ou de l'autre, appuyer sur E : la trappe à essence s'ouvre, et le plein s'arrête seul, ou quand on rappuie,
ou quand on accélère. Le voyant s'allume à 12 % ; sous 30 %, la station où aller s'affiche.
En panne sèche, le moteur se coupe : une fois arrêté, E appelle la dépanneuse, qui apporte 10 litres (voir plus bas). Chaque voiture garde son propre niveau d'une partie à l'autre.
Rien n'est à payer : les euros ne sont qu'affichés.

## Dégâts et dépannage

Les chocs laissent des traces : carrosserie enfoncée, phares cassés, pare-brise fissuré, roue avant faussée qui fait tirer la voiture d'un côté. Le moteur perd de la
force, puis il fume, il a des ratés, et il finit par s'arrêter pour de bon. En dessous de 15 km/h, rien. Une petite voiture vue de dessus, à droite de l'image, montre ce
qui a souffert, en orange puis en rouge ; dans la vue intérieure, c'est un voyant de la planche de bord.

Menu > Réglages > Conduite > « Dégâts sur la voiture » : aucun, légers (il faut quatre ou cinq gros chocs pour arrêter le moteur) ou comme en vrai (un mur à 70 km/h suffit).
La conduite accompagnée pardonne tout.

**La dépanneuse** vient quand la voiture est en panne, ou en panne sèche, et qu'on appuie sur E ; ou quand on veut : Menu > Appeler la dépanneuse, même du fond d'un ravin.
Les feux de détresse s'allument d'eux-mêmes et l'écran dit quoi faire : laisser rouler jusqu'à un endroit sûr, puis appeler.

- **Panne sèche** : la dépanneuse se gare derrière, gyrophares allumés. Quelqu'un en descend avec un jerrican, verse 10 litres dans le réservoir et salue ; on repart de là.
- **Panne** : elle emmène la voiture au garage. Pareil si la voiture en panne sèche est sur le toit.

Entrée (ou A, croix) passe les scènes. Le garage est le plus proche des onze ; il répare la voiture et remplit au moins un quart du réservoir. Ils sont sur la carte :
Grenoble, Vizille, Séchilienne, Livet, Le Bourg-d'Oisans, Le Freney-d'Oisans, Villar-d'Arêne, Le Monêtier-les-Bains, Villeneuve, Saint-Chaffrey et Briançon. La facture n'est
qu'affichée.

En course et à deux, la dépanneuse ne vient pas : une voiture en panne est réparée là où elle s'arrête, juste assez pour repartir, et le jerrican arrive tout seul.
Cela prend 6 secondes, mais 12 pour une panne en course. À deux, Menu > Réparer les voitures les remet toutes les deux à neuf. Une course commence toujours avec une voiture en bon état.

## Carnet de route

La fiche en bas à droite de l'accueil et de la pause ouvre le carnet de route (avec les flèches ou une manette : à droite de la liste).

- **Ce trajet** : distance, temps de conduite, vitesses moyenne et maximale, dénivelé monté, carburant brûlé, freinages forts, chocs, pannes, factures ; et deux dessins, l'altitude et
  la vitesse tout au long du chemin. En passant la souris dessus, on lit les chiffres de l'endroit.
- **Trajets** : les cent derniers. En choisir un pour le revoir.
- **Totaux** : tout depuis le premier trajet, et voiture par voiture.
- **Meilleurs temps** : le meilleur temps de chaque course, pour chaque joueur.

Un trajet se termine quand on part d'un autre endroit, qu'on change de voiture, qu'on commence ou finit une course, ou qu'on quitte le jeu ; à moins de 500 mètres, il n'est pas gardé.
Les arrêts ne comptent pas dans le temps, ni ce que la voiture fait toute seule : sur la dépanneuse, ou après la ligne d'arrivée. Le carburant est celui que le moteur brûle vraiment,
même si le réglage vide le réservoir plus vite. Un choc compte à partir de 15 km/h, même sans les dégâts.

À deux, chacun a ses trajets et ses totaux. Le carnet est un fichier de votre ordinateur, qui n'est envoyé nulle part ; Totaux > Effacer le carnet repart de zéro, sans toucher
aux meilleurs temps.

## Voitures

Menu > Changer de voiture (ou l'onglet Voiture des réglages). Le changement se fait sur place, à l'arrêt. Chiffres relevés dans le jeu, sur le plat :

| Voiture | Vitesse maxi | 0 à 100 km/h | Arrêt depuis 80 km/h | Caractère |
| --- | --- | --- | --- | --- |
| Concept | 271 km/h | 5,0 s | 19 m | propulsion, conducteur au centre |
| Supercar V12 | 351 km/h | 2,9 s | 17 m | quatre roues motrices, très collée à la route |
| Coupé GT | 299 km/h | 4,4 s | 18 m | propulsion, V8, préparé pour la piste |
| Compacte sport | 250 km/h | 5,3 s | 20 m | quatre roues motrices, quatre cylindres |
| Tout-terrain | 188 km/h | 8,4 s | 23 m | diesel, garde de l'adhérence dans l'herbe |
| Vieux camion | 98 km/h | jamais | 24 m | 4,8 tonnes, benne en bois |

En haut de la page : quatorze peintures (métallisées, unies ou mates), et la plaque d'immatriculation, portée à l'avant et à l'arrière. Pour l'écrire, clic dessus ou
Entrée, puis taper au clavier : neuf lettres, chiffres, tirets ou espaces au plus, puis les deux caractères du département, sur la bande bleue de droite. À la manette, haut et bas
changent le caractère, gauche et droite la place. À deux joueurs, chacun a la sienne.

## Si l'image ralentit

Menu > Réglages > Affichage > « Régler l'image pour cet ordinateur » : le jeu chronomètre le paysage là où l'on est et baisse ce qu'il faut pour tenir 60 images
par seconde en plein écran. À la main : baisser d'abord le lissage des contours, puis les ombres, la finesse de l'image, l'herbe et les rétroviseurs.
Sous la finesse maximale, l'image est calculée plus petite, puis agrandie avec netteté.

## Pour aller plus loin

Le reste de la documentation est en anglais, comme le code :

| Fichier | Contenu |
| --- | --- |
| [docs/technical.md](docs/technical.md) | rôle de chaque fichier, fabrication du décor, paquets à télécharger, fonctionnement du jeu, part du réel et de l'inventé |
| [docs/tests.md](docs/tests.md) | essais automatiques |
| [docs/releasing.md](docs/releasing.md) | publier une version : décor, image disque pour Mac |
| [CONTRIBUTING.md](CONTRIBUTING.md) | signaler un problème, proposer une modification |
| [SECURITY.md](SECURITY.md) | ce que le jeu fait sur l'ordinateur et sur le réseau, signaler une faille |
| [CREDITS.md](CREDITS.md) | auteurs et licences des cartes, des voitures, du ciel et des matières |
| [CHANGELOG.md](CHANGELOG.md) | nouveautés |

Le code est sous [licence MIT](LICENSE). Si vous diffusez le jeu, conservez les mentions de [CREDITS.md](CREDITS.md),
dont celles des contributeurs d'OpenStreetMap (ODbL), de l'IGN (relief, photos, BD TOPO et BD Forêt, Licence Ouverte 2.0)
et des auteurs des voitures et du ciel. Elles figurent dans « Réglages et commandes » > « À propos ».
