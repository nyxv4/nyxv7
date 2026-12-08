# Assets needed

Everything below is referenced from `src/ReplicatedStorage/Config/Assets.luau`.
ID `0` = unset → that single item is disabled and warns once; nothing else
breaks. Fill in real IDs as they are produced. Do not invent IDs.

## Animations (`Assets.Animation`)

| Key | Used for |
| --- | --- |
| `DribbleIdle` | ball at feet while standing still |
| `DribbleJog` | touch rhythm at jog speed |
| `DribbleSprint` | touch rhythm at sprint speed |
| `DribbleTurn` | sharp direction change while dribbling |
| `KeeperDive` | goalkeeper dive |
| `SlideTackle` | slide tackle lunge |
| `Shot` | shooting strike |
| `Celebration1/2/3` | selectable goal celebrations |

## Sounds (`Assets.Sound`)

| Key | Used for |
| --- | --- |
| `Kick` | ball contact |
| `GoalWhistle` | goal confirmation |
| `Crowd` | ambient stadium loop |
| `CrowdGoal` | goal celebration swell |
| `WhistleShort` | kickoff / half / full time |
| `UI` | button clicks, menu open |

## Images (`Assets.Image`)

| Key | Used for |
| --- | --- |
| `BallTexture` | optional ball decal |
| `Logo` | menu logo (title is text-only today) |

## Marketplace (`Assets.Product`, `Assets.GamePass`)

Empty for now — Phase 5 (battle pass premium track, shop products) will add
entries here. No paid random items.

## Still needed outside this file

- Tutorial, training and replay systems need **no external assets** (all
  procedural), but any future jersey/badge art must also be original — no real
  club badges, league logos or player likenesses.
