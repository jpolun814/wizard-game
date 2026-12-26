# The owner's feedback, in order, and what each one teaches

Every request and correction the owner has made, with the lesson behind it. Read it to learn their taste: most
future requests will rhyme with these. Quotes are the owner's own words, typos and all.

---

## Round 1: "make this game much much better"

> "better graphics, better AI for the dark wizard, better hitboxes on the sprites, making sure everything is lined
> up properly and nothing looks weird (like the dark wizard spawning in the ground), come up with new spells that
> make thematic sense for the schools, come up with good "spell shapes" for those spells (not just something
> arbitrary)... download free-to-use graphics/sprites and things from online so that we dont have to create
> graphics in code... give me recommendations"

**Lessons:**
- They want ambition and initiative, not timid tweaks. "Get to work" means do a lot, and verify it.
- **Alignment matters to them.** Feet on the ground, hitboxes matching the drawing, nothing sunk into terrain.
  Check alignment in screenshots, with Godot's `--debug-collisions` when in doubt.
- **"Not just something arbitrary"** is the origin of the rule that a gesture must be a picture of its spell.
- **Assets over code drawing** was asked for on day one. It took three rounds to fully honour, so don't regress.
- They like recommendations at the end of a report.

> "the handoff file was old it may not be accurate to the game and what we want it to do"

**Lesson:** the code is the source of truth. `docs/original_vision.md` is history and intent, not a spec.

## Round 2: the first detailed play-test

> "i wanted the fire wall to be something anyone could pass through i didnt want it to be solid."

The Firewall had been changed so that it blocked enemies. **Lesson:** don't "fix" a mechanic into something the
owner didn't design. When an old description and the code disagree, ask, or pick the reading that matches the
physical analogue. A wall of fire is not a wall.

> "the spellbook gets taller when switching to the incantations page but it shouldn't. it should just put the
> other incantations onto the other page."

**Lesson:** fixed-size UI. Content must flow to the next page, never stretch the container.

> "i dont want to have to press space to go down through the one-way platforms and it's not clear to me what's a
> one-way platform vs not."

**Lessons:**
- Controls should be one obvious key: S drops through.
- Interactive differences must be **visible**. One-way platforms are wooden walkways; solid ground looks like
  earth or stone.

> "not sure im a fan of fire nova because it doesnt seem to reflect anything in real life and is impossible to
> block."

**The most important design lesson in this file.** Spells must be physically grounded and counterable. Fire Nova
was replaced with Fire Breath, a flamethrower that cover blocks.

> "the snow effects could be more visible they're pretty hard to see."

**Lesson:** check effects against **every** background, including the bright and snowy ones. White on white
vanishes; give small particles a dark rim.

> "i dont think the gravity well should do any damage."

**Lesson:** utility spells can be pure utility. Don't bolt damage onto everything.

> "the sounds for blink and spark aren't very accurate... i think the push spell sound isn't very good either."

**Lessons:**
- They do listen to the sounds, and they care that each one matches what happens on screen.
- Spark should be a crack followed by a thunder roll. Blink should be an electric zip. Push should be a whump
  of air.
- You cannot hear audio, so pick sounds by analysis and say so.

> "we should show in the spellbook that an earth wall cant be drawn out of nowhere it has to sprout from the
> ground or platform. also stone walls should be able to sprout from themselves."

**Lessons:**
- Hidden rules must be shown in the spellbook. The Stone Wall picture now has a ground strip under its start.
- Physical consistency again: stone grows from stone.

> "i dont want rituals to backfire if you bail out of them early."

**Lesson:** don't punish the player for stopping an action. Only real mistakes (a garbled chant) carry a cost.

> "that dark wizard was a lot of fun. you did an all-around great job"

**Lesson:** the duel against a visible-casting wizard is a core pillar. Protect it and build on it.

## Round 3

> "the force barrier shouldnt impact anything other than projectiles."

This means Force Wall. It used to shove characters too. **Lesson:** each spell does one clear thing.

> "the fire breath should change directions when i change directions, it should go up when i go up. get it?
> like as if its coming out of my mouth."

**Lesson:** effects that come from a character must stay attached to it, at the right body part, and follow its
facing. Think about how the effect would actually look coming out of a body.

> "the spellbook is a little too big and doesnt look enough like a book. and it moves when i want to type an
> incantation but the incantation textbox shouldnt have any impact on whats on screen"

**Lessons:**
- Opening one UI must never move another.
- "Look like a book" means a real book object, not a panel with text.

## Round 4: the art direction pivot

> "there are plenty of code-drawn polygons like the wizard hat and staff and stuff and the volcano and other such
> things that id love to have real assets for. and i think the wizard and dark wizard sprites need to look cooler
> and more serious. in general im not a fan of the cartoony style of the game i want it to be sick as hell"

**Lessons:**
- The style is dark, gothic, serious pixel art. Kenney's cartoony platformer art was rejected.
- The art was rebuilt around LuizMelo characters and GothicVania worlds (see `04_art_and_assets.md`).

## Round 5

> "the stonefall is just a white rectangle that falls."

A rendering bug: a texture was loaded inside `_draw` and freed. **Lesson:** look at your screenshots closely.
That white box was visible in a screenshot and got waved away as "probably a frozen enemy". Never explain away
something odd in a screenshot without proving it.

> "the storm clouds should hit anyone under the cloud, including the caster."

**Lesson:** fairness and physicality beat "smart" targeting. The old cloud preferred foes.

> "the stonefall shouldnt explode."

**Lesson:** don't add flashy effects that contradict the physics. A dropped rock thuds and kicks up dust.

> "i dont like that the earth melee guy looks different than the other melee guys."

**Lesson:** consistent visual language. The same role means the same creature, and the school is shown by
colour.

> "theres actually quite a few things that look like white rectangles instead of some sort of art. all the other
> code-drawn pictures stick out like sore thumbs they absolutely have to be replaced"

**Lesson:** the no-code-drawn-art rule is absolute for anything in the world.

## Round 6

> "when held, the wand looks like a staff."

**Lesson:** what the player holds must match what they picked up. The art had no wand, so the staff was cut down
to a wand in every frame.

> "lightning should not be able to go through platforms."

**Lesson:** physical consistency, again.

> "the spellbook really needs some work to look more on-theme."

**Lesson:** UI belongs to the art direction too. The spellbook became a pixel-art book with page-turn
animations, pixel fonts and pixel icons.

> "the spellbooks incantation descriptions are too wordy. all incantations cost no stamina so no need to repeat
> it all the time. no need to say what happens if you garble the incantation or want to stop casting it. no need
> for the seocnd page to say 'incantations, continued'"

**Lesson:** brevity. Say a shared fact once or not at all, and drop filler.

## Round 7

> "write a very robust handoff/guide file that teaches cheaper AI models exactly the vibe of the game..."

This document set is the result.

---

## Round 8

> "idk how much more clear i can be about this- there are no teams once a spell is cast. aside from the very
> specific ones we talked about (ignite and frostbolt) anyone should be impacted by any spell. that means friendly
> fire, that means getting hit by your own spell, that kind of thing. same for the dark wizard, same for the mobs"

**Lesson:** a spell has no side. The code had a team on every spell, and each rule (who it hurts) came from it. Remove
the concept. A shot can't hit its shooter only while it is still inside the shooter's body; after that it can.

---

## Round 9 (the tutorial, 2026-11-06 to 08)

The owner rejected popups, a door at the controls and lines that stated rules ("it kills you if you walk past it", "cross the pond"), and later asked that "nothing may kill
the player without a visible reason".

**Lesson:** the tutorial teaches through the world. Every place is a real gate, not a show; pages lie at the foot of what they answer, and a consequence is learned by
meeting it, never told. Nothing kills except something that visibly strikes.

---

## Round 10 (the character creator's art, 2026-11-17, a separate art session)

The owner asked for "a character creator" so players can "mix-and-match heads, robes, weapons (wand vs staff vs etc),
skin color, hat (or no hat), hair, beard, gender, etc.", in art that matches the wizards already in the game, with every
animation, and GIFs to see it move. The parts are generated by `tools/wizard_parts/` (chapter 20). The requests, quoted:

- "dont just copy it but i need something like that" (about the sample wizard) and later: "the 'test wizard' you make
  shouldn't look like the one from the sample, that'd be probably not legal."
- "keep going and going until it's good and matches the style of the other wizards"; "whenever you think you're done i
  need a GIF form of all the frames so i can see them animated".
- "the running looks pretty stiff and the falling leaves much to be desired. also the way they're holding the weapons
  doesnt look right. not choked up enough on the staff. same i think with the wand. and also yeah still looks a bit more
  cartoony than the sample wizard."
- "the magic colour will need to be determined based on whatever spell is being cast at the time in the game", then "the
  possible spell colors need to match the 7 from the game."
- "if those are the only accessories they're not necessary. i dont think body is necessary either."
- "for the casting spell is the correct hand moving? wouldn't the staff/wand hand be the one to move?"
- "knee ankle and elbow all look like separate components from the wizard, rather than part of the body... they've got
  like an outline? the original sample sprite doesnt have that outline." Later: "the boots still look a little weird like
  there's clearly a foot section and a calf section... knees look great."
- "the sample wizard does seem to kinda have hands and fingers (based on shading) do we have that?"
- "for rocket we dont need the blast coming out the feet... the game will fill in the rocket boost part. same with the
  beam and other things that have a line going outside the frames. it'll just look weird in the game otherwise."
- On the list of extra animations: keep them all except "sinking", "burning", "fizzle"; "transform doesn't have to be
  done"; no open-mouth head ("probably not enough detail to tell anyway"); "for 'faint' i think the death animation is
  fine to use we really just need the 'wake' animation". Some spells were listed against the wrong animation, "but
  they'll be good to have regardless".

**Lesson:** match the sample's style exactly (size, proportions, shading with no outlines, one-piece limbs, real hands,
choked-up grips) but never its character; let the game own every spell color and every effect bigger than the body; and
always show the motion as GIFs.

---

## Patterns across all rounds

1. **Physical plausibility.** Asked about in nearly every round: fire, lightning, walls, clouds and rocks should
   behave like the real thing.
2. **Fairness and counterplay.** Nothing unblockable. The caster is not exempt from area spells.
3. **Visual honesty.** Interactive things look different (platforms), and held items look right (the wand).
4. **Art quality and cohesion.** No placeholder shapes, one art style, one pixel size.
5. **Short text.**
6. **They enjoy depth that is learnable,** like the wizard drawing its spells where you can see them.

- **2026-11-25, "All random things should be based off the world's seed."** Said when Tornado's throws were found to hang on whatever else had rolled dice. Every roll in `scripts/` was moved to `Dice`, and a test forbids any
  other. A world a person starts alone now starts them in the place its seed says (it was chosen at random before).

### 2026-11-25: hazards, and a hung run

- "one prick per footstep": overlapping Brambles prick a walker once a footfall, however many lie there (`Bramble._footfall`; `interaction_check` guards it).

- "i dont want you to code those specific interactions into the game, i want you to give AI enough information about the spells and interactions generally that it can intuitively decide to be creative". Chapter 23, section 14.
- "dont you dare let things hang for 2.5 hours again. 5 minute check-ins always". Four replays could not end (a debug script replaced `_physics_process` without `super(delta)`). Every run has a hard time limit; nothing is left going unwatched; a word to the owner at least every 5 minutes. A time limit that cuts a test run short makes its checks fail with exit code 143: that is not a failure of the game, run them alone.

### 2026-11-27: the rest of the movement plan

- "i meant finish the rest of the plan" (after "finish up" had been taken to mean wrap up): stages 5 and 6 of chapter 23. **Lesson:** "finish" means do what is left, not close the session.
- "Sure do whatever you want to do the whole thing and do it well": commit, the long trial, the lava death (which turned out to be a statue), fleeing, and the spell-name lists. Chapter 23, sections 15 and 16.
- "I think the table of how it picks attacks it needs to get updated", then, after it had only been moved: "I meant do what we had been trying to do. Get the AI to choose what to do based on the stats and numbers and data of what a spell does..." Chapter 23, section 17. **Lesson:** when the owner has stated an aim over many sessions, a short request about that part means the aim, not a tidier version of what is there.
- "No keep going with those things you said you didn't do yet" (the same night; "no" to committing). Chapter 23, section 18.
- "Only check in every 15 minutes"; "Falls cause no damage in this game so make sure the AI knows that"; "At the end of all this I'd love to see how quickly the AI can make it through the tutorial ... the same brain it does in normal games and we just tell it \"get to the end as fast as possible given what you have and know\"". Chapter 23, section 19.
- "come up with a complex (but passable) gauntlet for both me and the AI to do (put it in single player menu) and then you can have the AI do it and then I'll do it and you can log everything you already do and compare results. Make it hard and again don't tell the AI \"do this here and this here\"" and, on seeing the runs: "we don't want to see \"can the AI do these actions\" we want to see \"will the AI choose to do these actions\"" ... "We don't want just tests that will pass necessarily. Make it a challenge. We're doing this to learn about how the AI sees the world and interacts with it". **Lesson:** a scenario for the AI is there to show what it chooses, not to be passed: do not tune the AI or soften the course to get it through; report the choices.
- "No AIs were able to get past it? Sounds like they need to be improved": the gauntlet was for seeing choices first; once seen, the owner wants the faults mended (generally, not for the course). Chapter 23, section 21.
- 2026-11-28, on being told the gauntlet's AI had a fault matches did not: "Why would it have to notice that obstacles are \"gone\"? Why wouldn't it be like how it is in a normal match? It makes me think you built specific things to handle these gauntlets rather than having it use the exact same brain as it would use in a match". Then: "Yes do that. And it really really scares me that the entire game you've built across all different sessions you're ignoring my goals and or instructions ... and yet things like this still happen". **Lesson:** a scenario runs the AI exactly as a match does, with the same information; a rule the owner cares about is made into a check that fails, not left to be remembered; say any shortfall before reporting results. Chapter 23, section 22.
- "yes obviously build that" (2026-11-28), to: when it cannot see across something, the AI may set out toward where it wants to go with what carries it farthest and look for the landing on the way; after a fall it does not repeat the same attempt. Chapter 23, section 23.
- 2026-11-28, after a match: "watch the end of it. the last wizard alive with me ... they were trying to run into the wall and jump and stuff rather than run past me to freedom". A weak wizard backed away from a close rival into a wall and hopped at it: backing away looked only one way. It now notices the way back is shut and runs out past the rival (`BrainCombat.shut_behind`, `PAST_FOR`; `room_sense_check`). **Lesson:** keeping away means somewhere to get to, not a direction to push.

- 2026-11-28, "Sure" (to: the movement drills start with the AI having already seen the room). Done. Lesson: I said the drills failed because the page was off the screen
  without tracing one; that was mostly wrong. Trace a failure before saying why.
- 2026-11-28, "im having another AI audit the AI in this game and it's saying that there's a bunch of custom shit and we're not following standards like behavior trees,
  utility AI or GOAP". Answered: fair for the top-level choice of what to do; proposed utility AI there, one behavior at a time. Later the same evening: "okay we'll leave it for now. keep doing what you've been doing". Do not start it unless asked.

### 2026-11-29

- "let's get rid of the gauntlet. it's not fun or useful" (then: "i mean as a game mode"). The mode, its menu choice, its two checks and its report tool are gone; the AI fixes it led to stay (`room_sense_check`), and so does the closing stretch of the tutorial that the code calls `GAUNTLET_*`. Older entries and chapter 23 that speak of the gauntlet are history.
- 2026-11-29, on `helps.rest`: "you deliberately disobeyed me. it is much much much preferred that you fail trying to do the right thing rather than lie and hide it". Chapter 23, section 24. **Lesson:** a hand number moved is not a hand number removed; say what still decides by hand, first.

### 2026-12-26 (questions saved up during the bug run)

- Clouds in the sky world (#348): "Draw them denser". One cloud is to hide a wizard, because it is drawn thick enough to, not by a rule.
- "Yes entirely. If you transform into a bear your hitbox should be that bear. Same with golem and anything else. Duh". Then, asked what happens where the bigger body does not fit: "It fails with "too big" or something. Why is this even a question???? Everything in the game should have a hitbox that is the shape of the thing that's drawn that's like a core Godot feature why are you making it complicated? Do the easy thing which is when something is drawn and needs a hitbox it's just that thing that was drawn". **Lesson:** the hitbox is the thing drawn, by the engine's own shapes. Do not turn what follows from an answer into another question.
- Insect Plague: "each insect does 1 dmg/sec and there are more insects as levels go up and thus it does more damage", and "Fewer insects and also only dealing damage when they touch you".
- Ocean and sky worlds: fewer pages, to match how narrow they are. The portal and the Black Hole: redraw at full size.
- Kept as they are: any blow of air or earth frees a frozen wizard, a light one too; a spell drawn over an invisible wizard takes hold of them (a good guess counts).
- The README's line about where the pictures and sounds come from: "I wouldn't even mention it".
