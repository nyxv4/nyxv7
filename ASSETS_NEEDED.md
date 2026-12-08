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

| Key | Used for |
| --- | --- |
| `PremiumPass` | dev product unlocking the premium battle-pass track |
| `Skill_<id>` | one dev product per premium skill (`Rainbow Flick`, `Knuckleball`, `Bicycle Kick`, `Scorpion Kick`, `Trivela`, `Rabona Pass`, `Explosive Power`, `Akka 3000`, `Hocus Pocus`, `Sombrero Flick`, `Panna`, `Tornado Flick`, `Around the World`, `Zidane Roulette`, `Neymar Flick`, `Ronaldinho Elastico`, `Ronaldo Chop`, `Okocha Flick`, `Puskás Feint`) |

All are `0` until real product ids exist — the shop hides any product whose
id is unset. No paid random items; every paid skill is also claimable free on
battle-pass tiers.

## Still needed outside this file

- Tutorial, training and replay systems need **no external assets** (all
  procedural), but any future jersey/badge art must also be original — no real
  club badges, league logos or player likenesses.
