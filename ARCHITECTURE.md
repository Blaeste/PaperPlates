# Paper Plates 0.4.3 : architecture

Remplaçant léger des plaques ennemies pour WoW Forever (Interface 16001). Ce document fait foi pour les interfaces.

## 1. Dossiers

| Fichier | Rôle |
|---|---|
| `PaperPlates/Locale.lua`, `Locales/enUS.lua` | `ns.L` (clé = texte français), `ns.L_EN` |
| `PaperPlates/Core.lua` | `ns.A` : base, profils, secrets, `Ask`, démarrage |
| `PaperPlates/Styles.lua` | `ns.Styles` : schéma des réglages (types, bornes), six styles, tailles (`Sized`), réparation, migration |
| `PaperPlates/Mobs.lua` | `ns.Mobs` : groupe d'un mob, couleurs par donjon, mobs appris dehors |
| `PaperPlates/Threat.lua` | `ns.Threat` : menace, repris de Not My Aggro 0.2.0 (même auteur) |
| `PaperPlates/Plate.lua` | `ns.Plate` : une plaque dessinée (la même pour le jeu et pour l'aperçu) |
| `PaperPlates/Elements.lua` | `ns.Elements` : un objet par élément (vie, nom, incantation…) |
| `PaperPlates/Marks.lua` | `ns.Marks` : effets autour de la barre (`cfg.look`) : cible, voile, survol, focus, exécution, lueur d'aggro |
| `PaperPlates/Blizzard.lua` | `ns.Blizzard` : cacher et rendre la plaque du jeu, conflits avec d'autres addons |
| `PaperPlates/Engine.lua` | `ns.Engine` : suivi des plaques, événements, files d'attente |
| `PaperPlates/Diag.lua` | `ns.Diag` : relevé des lectures secrètes |
| `PaperPlates/Slash.lua`, `Bindings.xml` | commandes, raccourci, `PaperPlates_API` |
| `PaperPlates/Media/groups.tga` | les 4 icônes de groupe, dessinées par nous (`tools/make_icons.py`) |
| `PaperPlates/Media/{glow,spark,stripes,cut}.tga` | lueur, étincelle, hachures, repère : dessinés par nous (`tools/make_marks.py`) |
| `PaperPlates_Options/*` | chargé à la demande (§9) |

`PaperPlates_Options` reçoit le noyau par le global `PaperPlates_API.ns` (même auteur, même version).

## 2. Règle d'or

1. `A.IsSecret(v)` AVANT toute comparaison, tout calcul, toute concaténation, tout test `if v`, toute clé de table.
   Seul `type(v) == "nil"` est permis avant.
2. Un secret va seulement dans : `SetValue`, `SetMinMaxValues`, `SetText`, `SetFormattedText`, `SetTexture`,
   `SetAlphaFromBoolean`, `SetVertexColorFromBoolean`, `SetSpriteSheetCell`. Jamais dans une table gardée
   (seule exception : `reading.value`, la lecture d'aggro partagée, consommée aussitôt et jamais comparée).
3. On ne relit jamais un widget qui a reçu un secret (`GetText`, `GetValue`, `GetStringWidth`).
4. `A.Ask(fn, ...)` = appel protégé ; renvoie nil si la fonction manque, échoue, ou répond par un secret.
5. Aucune clé écrite dans les tables des cadres de Blizzard ; aucun `hooksecurefunc` sur eux.

## 3. Réglages (`A.cfg`, le profil actif)

```
cfg = {
  style = "simple"|"square"|"column"|"block"|"clean"|"forge",   -- Classique (défaut), Carré, Vertical, Bloc, Net, Forge
  texture, font, outline, border = "thin"|"classic"|"none", scale, targetScale, otherAlpha, offsetY, classColors,
  mobOn = "health"|"group",                                    -- où va la couleur du mob : la vie, ou la case de groupe
  colors = { hostile, neutral, tapped, target, bg },
  look = { mark, shade, hover, focus, execute, alpha, farAlpha, bgAlpha, small, oneRow, fightColors, idle, groups, questColor, quest, questNeutral },
  elements = { [clé] = { on, x, y, ... } },
  aggro = { on, healthColor, edge, glow, glowAt = "bad"|"warn", second, loose, when, where, targetOnly, warnAt, priority, colors },
}
```

Les positions partent du centre de la plaque. Barres et groupes sont placés par leur centre ; les textes par `point`.
Clés d'éléments (`Styles.ORDER`) : `health`, `group`, `name`, `level`, `healthText`, `cast`, `castName`, `power`, `auras`,
`quest`, `combo`, `aggro`, `aggroText`, `raid`, `rank`.

Champs nouveaux :
- `health.dir`, `cast.dir`, `power.dir` = `"H"|"V"` : sens de remplissage (`StatusBar:SetOrientation`, bas vers haut).
- `cast.place` = `"bar"` (barre à part), `"veil"` (voile transparent sur la vie), `"side"` (colonne à gauche dans la case).
- `power.place` = `"bar"` ou `"side"` (trait à droite dans la case ; la vie reprend toute la largeur sans mana).
- `group` : icône du groupe ; `fill` = fond de la couleur du mob.
- `auras.grow` = `"center"|"right"|"left"|"down"`, `auras.wrap` = icônes par ligne ou colonne.
- `castName` : nom du sort, placé librement. Un sort non interruptible change de couleur ET montre un bouclier.
- `health.fw`, `health.fh`, `cast.fh` : taille quand le mob se bat ; 0 = la même. Ce qui entoure la barre s'écarte d'autant.
- `name.under`, `look.shade` : le nom et le texte de vie vont dans `w.low`, sous la barre de sort et sous le voile sombre.
- `cast.tight` : barre collée, sans bord. `cast.time` et le temps des icônes larges : écrits par le jeu (`DurationTextBinding`).
- `cast.tight` avec `cast.dir = "V"` : une colonne à côté de la vie, qui grandit avec elle ; l'icône est posée dessus.
- `name.under` : le nom est aussi caché tant que la barre de sort est là, sinon il se verrait au travers.
- `healthText.format` = `"value"|"percent"|"both"` : un choix pour tous les styles, gardé par `A:ApplyStyle`. `stacked` : « les deux »
  sur deux lignes. Le nombre est entier s'il tient (`Health.Room` compte les chiffres possibles), sinon abrégé : la vie étant
  secrète, c'est `AbbreviateNumbers` qui choisit, avec des paliers qui commencent juste après ce qui tient.
- `border = "classic"` : le cadre de métal de Forge, dessiné avec des carrés unis (`body.metal`). La case du niveau est au bout si
  l'élément `level` s'y trouve. Aucune image du jeu : sa découpe n'est pas la même sur tous les clients.
- `look.groups` : une couleur pour chacun des quatre groupes de mobs (avant la 0.4) ; sinon boss et lanceurs seulement.
- `aggro.edge` : le bord de la case prend la couleur de l'aggro.

`w.body` est la case entière (fond, bord, contour de cible) ; `w.health` est la barre de vie dedans.
`Styles.SCHEMA` sert aux bornes, à la réparation et aux commandes. `Styles.QUICK[clé]` = les 3 à 5 champs du mode Modifier.
`Styles.LIST` = `{ clé, nom, phrase }` des six styles, dans l'ordre.

```
PaperPlatesDB = { version = 5, enabled, lang, hide, told, minimap = bool, minimapAngle (degrés), picked = bool (style choisi au moins une fois), migrated = bool,
  profiles = { [nom] = cfg },
  groups = { default = { boss = {r,g,b}, caster, melee, small }, [ctx] = { [groupe] = {r,g,b} } },   -- seulement ce qui change
  mobs = { world = { ["n"..id] = entrée } },                    -- dehors : couleur exacte
  seen = { [uiMapID] = { [id] = { name, level, rank, mana } } } }   -- appris dehors
```

Migration : un cfg `modern`, `classic` ou inconnu devient un style neuf (`simple`, ou `forge` pour `classic`) ; les réglages
d'aggro sont gardés. Les couleurs `p:...` de la 0.1.0 (niveau + rang + mana) sont écartées, les couleurs exactes restent.
De la 0.2.x (version 2 ou 3) : le profil actif passe en `simple`, à l'échelle 1, avec les choix d'aggro que le joueur avait
changés ; l'ancien reste entier dans « Avant 0.3 ».
Vers la 0.4 (version 2 à 4) : `Styles:Update`. Un profil des cinq autres styles resté sur `Styles:Old(style)` devient `Styles:New(style)` ;
un profil retouché garde ses changements (et toute sa disposition s'il a déplacé ou redimensionné une partie), l'ancien reste
dans « Avant 0.4 ». Classique ne change pas. `cfg.old` marque une copie d'avant la 0.4 : elle se compare à `Styles:Old`. « Avant 0.3 » n'est refait que s'il est le profil actif.

## 4. Interfaces

### ns.A (Core)
`A.cfg`, `A.db`, `A.char`, `A.VERSION`, `A.LOGO`, `A.IsSecret(v)`, `A.Ask(fn, ...)`, `A.Print(msg)`,
`A:Role()`, `A:SetRole(role)`, `A:SettingsChanged()` (à appeler après TOUT changement ; redessine tout),
`A:Profiles()` (noms triés), `A:UseProfile(nom)`, `A:NewProfile(nom, copieDe)`, `A:DeleteProfile(nom)` → bool, erreur,
`A:ApplyStyle(style)` (remplace l'apparence, garde l'aggro),
`A:OnChange(fn)` (rappel après chaque changement ; l'éditeur s'y branche), `A:SetEnabled(bool)`, `A:Enabled()`.

### ns.Styles
`Styles.ORDER`, `Styles.LABELS[clé]`, `Styles.SCHEMA` (`global`, `aggro`, `elements`), `Styles:New(style)` → cfg neuf,
`Styles:Repair(cfg)` → cfg complet, borné, sans clé inconnue ; accepte n'importe quoi, ne lève jamais d'erreur.
`Styles.TEXTURES`, `Styles.FONTS` : listes `{ clé, libellé, fichier }`.

### ns.Mobs
Groupes : `Mobs.GROUPS` = `{ { "boss", "Boss" }, { "caster", "Élites à mana" }, { "melee", "Élites sans mana" }, { "small", "Petits mobs" } }`.
`Mobs:Context()` → clé (`"i"..id` ou `"world"`), nom affichable, `inInstance`.
`Mobs:Identify(unit, id)` remplit `id.group` (nil si pas sûr), `id.exact`, `id.level`, `id.rank`, `id.mana` ; jamais de secret.
`Mobs:GroupColor(ctx, groupe)` → `{ r, g, b }`, `propre` (vrai si changé pour ce donjon). `Mobs:SetGroup(ctx|"default", groupe, r, g, b)` ;
r nil = revenir à la valeur commune. `Mobs:ColorOf(id)` → couleur exacte dehors, couleur du groupe en donjon, ou nil.
`Mobs:Set("world", clé, r, g, b, info)`, `Mobs:Clear(ctx, clé)`, `Mobs:List(ctx)`, `Mobs:Contexts()`, `Mobs:Describe(e)`.
`Mobs:Seen(uiMapID)` → `{ [id] = { name, level, rank, mana } }` ou nil.
`Mobs:Pick()` → `{ unit, ctx, zone, inInstance, id, name|nil, exactKey|nil }` ou nil, raison.
Boss : `UnitIsBossMob`, rang `worldboss`, niveau caché, ou plaque d'une unité `boss1` à `boss5` (après l'engagement).
Limite connue : avant le combat, beaucoup de boss de donjon passent pour de simples élites.

### ns.Plate
`Plate:New(parent, preview)` → w. `Plate:Style(w, cfg)` (crée les éléments allumés, cache les autres).
`Plate:Fake(w, i)` valeurs factices pour l'aperçu (i de 1 à 5 ; 1 = élite à mana qui incante). `Plate:Region(w, clé)` → région à l'écran ou nil.

### ns.Threat, ns.Engine, ns.Blizzard, ns.Diag
`Threat:Read(unit, onTarget, r)`, `Threat:Fake(i, r)`. `Engine:RestyleAll()`, `Engine:RecolorAll()`, `Engine:MarkThreat()`,
`Engine:Paint()` colore UN mob (souris ou cible) tant que sa plaque reste : la touche passe d'une couleur à l'autre, puis rien.
`Engine:ForEach(fn(unit, w))`. `Engine:Status()` → code, phrase, bloqué. `Blizzard:Conflict()` → nom ou nil. `Blizzard:AggroOwner()` → `"paperplates"` ou `"notmyaggro"`.
`Diag:Start()`, `Diag:Report()` → texte, `Diag:Clear()`.

## 5. Couleurs

Couleur du mob : 1. touche « un mob » 2. couleur exacte (dehors) ou du groupe (en donjon). Elle va sur la vie, ou sur la case
de groupe si `mobOn = "group"`.
Barre de vie : 1. aggro qui demande une action, si `aggro.healthColor` 2. couleur du mob, si `mobOn = "health"`
3. aggro calme (tank, ou toujours si `mobOn = "group"`) 4. déjà réclamé, classe, réaction. `priority = "mob"` inverse 1 et 2.

Avec `look.fightColors` (les six styles) : déjà réclamé passe avant tout ; l'aggro calme se montre aussi en DPS ; pendant mon combat,
un mob qui se bat ailleurs prend « tout va bien », un ennemi au repos prend `look.idle`.

## 5 bis. Taille en combat

`w.base` = les réglages du joueur ; `w.cfg` = la version à la taille de ce mob (`Plate:Sized`, six au plus, gardées par réglage).
`Plate:Fight(w, fight)` rhabille la plaque UNE fois quand le mob entre en combat ou en sort (`UNIT_FLAGS`).
La place réservée est l'union des deux tailles : elle ne bouge pas pendant un combat.

## 6. Not My Aggro

Une seule règle : si Not My Aggro est chargé et activé, c'est lui qui montre l'aggro et Paper Plates coupe la sienne.
Pour basculer : `/nma off` (pris en compte en 0,5 s en combat). Rien n'est écrit dans Not My Aggro. Quand il montre l'aggro,
notre plaque de cible reste dans la strate de la plaque du jeu, pour ne pas couvrir sa bande.

## 6 bis. Plaque du jeu

Le UnitFrame est placé sous un cadre transparent de la même plaque (`Blizzard.lua`) : jamais caché, car cela lancerait des
scripts de Blizzard dans notre exécution. Limite connue : un ennemi qui devient allié sans disparaître peut montrer une vie
ou des débuffs périmés jusqu'à l'événement suivant ; les rafraîchir demanderait d'appeler le code de Blizzard.

## 6 ter. Zone cliquable et empilement

Deux cadres par plaque, posés sans toucher aux réglages du jeu :
- `w.hit` (`SetAllHitTestPoints`, si `CanChangeHitTestPoints()`) : la case, et la ligne du nom quand elle est montrée.
- `w.stack` (`SetStackingBoundsFrame`) : la barre, ses textes, le sort, et les débuffs montrés (`Plate:Bounds(cfg, isTarget, n)`)
  plus 2 de marge. Un sort ou une marque ne change pas la place ; le nombre de débuffs, la cible ou un réglage, oui
  (`Plate:Restack`). Les petites images à côté de la barre (marque, quête, rang, contrôle) n'y sont pas. Les tailles sont
  mesurées une fois par réglage et partagées. `w.stack` contient toujours `w.hit`.
- `w.stack` doit avoir un contenu (`w.stack.fill`, transparent) : vu en jeu, un cadre vide est accepté sans erreur puis ignoré.

`cfg.compact` (Carré et Vertical par défaut) : hors cible, ni nom, ni nom du sort, et une seule rangée de débuffs (`w.auraMax`).

Un refus en combat est noté et réglé à la fin du combat (`Blizzard:Settle`). Le jeu n'écarte les plaques que si son réglage
`nameplateStackingTypes` a le bit `Enum.NamePlateStackType.Enemy` : lu par `Blizzard:Stacking()`, écrit seulement par
`Blizzard:EnableStacking()`, sur un clic dans l'onglet Style, hors combat.

## 6 quater. Bouton de la minimap (`Minimap.lua`)

`PaperPlatesMinimapButton`, enfant de `Minimap`, image dans `.icon` : c'est ce que MiniDock cherche. Réglages du compte, pas du profil.
Caché au démarrage = jamais créé (MiniDock remontre tout bouton qu'il range). `OnUpdate` seulement pendant un glisser.
Le menu des addons du jeu fait les mêmes clics.

## 7. Budget de performance

- Aucun `OnUpdate` par plaque (seul secours : la barre d'incantation à l'écran, si le jeu refuse `SetTimerDuration`). Durée d'incantation et temps des débuffs : dessinés par le jeu (`SetTimerDuration`,
  `SetCooldownFromDurationObject`).
- Événements d'unité enregistrés par plaque (`RegisterUnitEvent`) : le jeu filtre, Lua ne voit pas les autres unités.
- Un seul `OnUpdate`, caché quand rien n'attend : aggro et débuffs regroupés (0,1 s ; 0,2 s pour l'aggro en raid).
- Un balayage de l'aggro toutes les 0,5 s en combat, seulement si l'aggro peut s'afficher.
- Zéro table créée par `UNIT_HEALTH`, `UNIT_POWER_UPDATE`, l'aggro et le changement de cible. Le jeu crée lui-même des
  tables pour les débuffs : relues seulement si un débuff change.
- Survol : vérifié toutes les 0,1 s seulement tant qu'une plaque est éclairée. Portée : toutes les 0,5 s, si un sort offensif d'au moins 20 m est connu.
- Élément coupé = jamais créé, événement jamais demandé.

## 8. Tests

`python tools/run_tests.py [motif]` : chaque `tests/test_*.lua` sur Lua 5.1 et LuaJIT.
`python tools/render.py [dossier]` : images des six styles et des trois textes de vie. Une image du jeu jamais mesurée est montrée barrée
de rose, jamais imitée.

## 9. PaperPlates_Options (chargé à la demande)

Dépend de `PaperPlates`. Premier fichier : `local _, O = ...; local ns = PaperPlates_API.ns`. Il pose `ns.Options` :

| Méthode | Rôle |
|---|---|
| `Options:Toggle()` | ouvre ou ferme la fenêtre : onglets Style, Zone, Aggro, Avancé |
| `Options:Open(onglet)` | ouvre sur `"style"`, `"zone"`, `"aggro"` ou `"advanced"` |
| `Options:Welcome()` | premier lancement : choisir un des six styles en image |
| `Options:Edit()` | mode Modifier : cliquer et glisser les parties d'une vraie plaque |
| `Options:OpenMob(pick)` | petit panneau de couleur d'un mob, dehors |
| `Options:ShowText(titre, texte)` | fenêtre avec texte à copier |

| Fichier | Rôle |
|---|---|
| `Zone.lua` | `O.Zone` : liste des mobs d'un lieu. Aucune interface. |
| `Facts.lua` | `O.Facts` : petite liste de faits, écrite par nous, pour les donjons |
| `StylePage.lua` | six styles en image, bouton Modifier ; sert aussi à l'accueil |
| `ZonePage.lua` | groupes et mobs du lieu |
| `EditMode.lua` | mode Modifier |
| `Editor.lua`, `Pages.lua`, `Preview.lua` | fenêtre, Aggro, Avancé (éléments, général, profils) |

`O.Zone:Load(ctx, uiMapID, fn)` prépare la liste par petits morceaux (hors combat, coupée proprement si on ferme) puis appelle
`fn(liste)`. `liste = { groups = { boss = {...}, caster, melee, small }, unsure = {...}, mobs = {...}, source = { installed, questie, seen, facts } }` ;
en donjon `groups` + `unsure`, dehors `mobs` trié par nom. Mob : `{ id, name, min|nil, max|nil, rank|nil, group|nil, mana|nil, ids|nil }` ; `ids` = tous les numéros qui portent ce nom.
`installed` : Questie est là, même s'il ne connaît rien ici.
`O.Zone:Cancel()`. Questie n'a pas la mana : une élite sans fait connu va dans `unsure`.

Import et export : `ns.Share:Export(avecMobs)`, `ns.Share:Import(texte)`. Préfixe `PP2:` ; `PP1:` reste accepté et migré.
Aucun `loadstring`. Tout passe par `Styles:Repair` et `Mobs:Sanitize`.
