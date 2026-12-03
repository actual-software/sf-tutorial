# Capability map

Changes I want to make to my factory, ranked. Started in L2 on Day 1, finished on Day 2 morning, and built from in the three feature labs.

## The layer each change touches

Naming the layer is most of the thinking, because it decides what file you open.

| Layer | You are changing | Shape of the change |
| --- | --- | --- |
| **Pack** | What capabilities exist at all | One `gc import add`, often of one of the six Day 2 options |
| **Agent** | What an agent knows and how it judges | A prompt template, or an `agent.toml` |
| **Formula** | What steps a job has and what they depend on | A `*.formula.toml`, often an `extends` of an existing one |
| **Order** | When something happens with no human present | An `order.toml` with a `cron`, `cooldown`, `condition` or `event` trigger |

If a change does not fit any of the four, it is probably a change to your *project* rather than to your factory. Write it down somewhere else.

## The map

| Rank | What I want the factory to do | Layer | Why it does not do this today | How I will know it worked | Cost |
| --- | --- | --- | --- | --- | --- |
| 1 | | | | | |
| 2 | | | | | |
| 3 | | | | | |
| 4 | | | | | |
| 5 | | | | | |

Five to eight rows. Rank honestly rather than ambitiously: one finished change beats three half-finished ones, and each feature lab is one slot.

The "how I will know it worked" column is not optional. A change you cannot verify is a change you cannot tell has regressed.

## Where these rows came from

Note the evidence behind each row, so a future you can tell a real finding from a good idea.

- **My vague bead from L1 went straight through, and the polecat guessed:**
- **The architect or the refinery sent a bead of mine back, and its feedback said:**
- **A reviewer produced an opinion rather than a verdict, because it had nothing to cite:**
- **I read a diff the factory wrote and would have written it differently, because:**
- **Something ran that should not have, or did not run that should have:**

## Out of scope, deliberately

Things you decided not to do, and why. This section stops you re-litigating the same idea in three weeks.

-
