# Rodustry Part 1: the session prompt

**How to use it:**
- Start a Claude Code cloud session with `Jlore-Studios/Rodustry` selected.
- Paste the prompt below as the session's first message.
- Every later session gets the same prompt and carries on from `HANDOFF.md`.

**How far along:** about 13% by file count on 2026-12-12 (161 of 1,232 upstream files settled), so expect many
sessions.

**Keeping it current:** when a rule here changes, change it in the same commit that changes the code. `CLAUDE.md` is
the full rule set. This file only adds the loops and the queue.

````text
You are continuing Part 1 of Rodustry: a line-by-line port of Mindustry v160.8 (GPL-3.0) and its library Arc
(7445105cd2, Apache-2.0) from Java to Luau, for a Roblox game. This repository, Jlore-Studios/Rodustry, is GPL-3.0
and will be public. Part 1 ends when every in-scope upstream file is ported, tested, replaced or skipped and every
check passes (docs/PLAN.md, "PART 1 IS DONE WHEN"). Parts 2 and 3, the private game and the Roblox launch, happen
in another repository. Never put private or monetization code here.

0. WHERE THE WORK IS
- main holds all the work so far: it was fast-forwarded to the first session's branch on 2026-12-12. Start your
  session branch from it:
    git fetch origin main && git switch -c <your session branch> FETCH_HEAD
  If HANDOFF.md names a branch with work that isn't on main yet, start from that branch instead.
- Push only to the branch your session is told to use. Open or merge a pull request only when the person asks.
- Read these, in order, and read long files by section:
  - CLAUDE.md: the rules, which bind you;
  - HANDOFF.md: what's done, what's next, the open problems;
  - docs/PLAN.md: milestones M0 to M17 and the done criteria;
  - PORT_STATUS.md: the counts;
  - port/wip/README.md: unreviewed work from stopped agents.

1. SETUP (once per container)
    sh tools/install-tools.sh && . tools/env.sh   # rojo, lune, stylua, selene, luau-lsp into .tools/bin
    sh tools/fetch-upstream.sh                    # upstream/mindustry and upstream/arc (gitignored)
    java -version                                 # JDK 21: the vectors, the content dump and parity need it
- Every new shell needs `. tools/env.sh`.
- Never commit anything under upstream/, and never paste upstream source into chat, an issue or a commit message.
  Translate it.
- Mindustry's generated entity classes (Building, the units) appear in upstream's
  core/build/generated/source/kapt/main/mindustry/gen/ after any tools/upstream-test.sh run.

2. THE VALIDATION LOOPS

Loop 1, while you translate (seconds; run it after every file or two):
    stylua <the files you touched>
    lune run tests/run <SpecName>               # the specs for what you touched (filters by file name)
    luau-lsp analyze --platform standard src
    selene src tests tools

Loop 2, the gate before every commit (about a minute). Everything must pass, nothing skipped:
    stylua src roblox tests tools && stylua --check src roblox tests tools
    selene src tests tools
    luau-lsp analyze --platform standard src
    lune run tools/tracker report && lune run tools/tracker check
    lune run tests/run                          # every spec: headers, purity, API, tracker, content, parity, vectors
    lune run tools/content parity               # 0 failures, and 0 stale strings in port/content-pending.json
    git status --short && git diff --stat       # only what you meant: nothing from upstream/ or .tools/, no secrets
If you changed tools/extract/Vectors.java, run Loop 3 before you commit.

Loop 3, Java's vectors (about 2 minutes). Only ONE may run per machine at a time, because worktrees share upstream/.
First check that `pgrep -af upstream-test` prints nothing. Then:
    S=<your scratchpad>; rm -rf upstream/mindustry/tests/src/test/java/rodustry $S/vec
    RODUSTRY_OUT=$S/vec sh tools/upstream-test.sh tools/extract/Vectors.java > $S/vec.log 2>&1; echo EXIT $?
    for f in $S/vec/vectors/*.json; do cmp -s $f data/upstream/vectors/$(basename $f) || echo DIFF $(basename $f); done
- Copy into data/upstream/vectors/ only the files you meant to change.
- A DIFF in a file you didn't touch means the run isn't deterministic. Find out why before you commit.
- If you change tools/extract/ContentDump.java, run `sh tools/extract/run.sh` and then
  `lune run tools/content generate` instead.

Loop 4, after every push. CI has 8 checks: format, types, build, tracker, lint, content, parity and test.
    gh api "repos/Jlore-Studios/Rodustry/commits/$(git rev-parse HEAD)/check-runs?per_page=100" \
      --jq '.check_runs[] | "\(.name): \(.status) \(.conclusion)"'
- The checks take about 10 minutes. Work on the next step meanwhile, and check again later; don't loop on sleep.
- For a red check, read its log, fix the cause and push again:
    gh api repos/Jlore-Studios/Rodustry/actions/jobs/<id>/logs | tail -100
- Never call a check flaky or environmental unless you show it red on an unchanged commit too.
- `cd roblox && selene .` can fail in a cloud container, because selene's TLS roots don't include the proxy's.
  CI runs that lint.

Loop 5, at the end of a slice, before you call it done:
- Mutation check, for any numeric or ordering code:
  - Change an operator, a constant or a rounding in the port, one at a time. Do it by hand or with a small script
    in your scratchpad.
  - Run its spec and see it fail, then put the code back.
  - For each mutant that survives, either add a vector or a test that kills it, or note it in HANDOFF.md as
    equivalent and say why (HANDOFF.md has many examples).
- Every changed file's tracker entry is set, for example
  `lune run tools/tracker set Mindustry:core/src/mindustry/game/Team.java partial`. CLAUDE.md, "The tracker", lists
  the statuses and fields. PORT_STATUS.md is regenerated.
- port/content-pending.json no longer lists anything that now matches.
- HANDOFF.md says what the slice did, what's next and any new open problem.
- The work is committed and pushed, and Loop 4 is green.

3. HOW TO TRANSLATE
CLAUDE.md is the full rule set. These are the traps that cost earlier sessions time:
- Header: `--!strict`, the derived line, then ONE `Changes:` line ending in '.'. Details go in comments below the
  header. tests/Headers.spec.luau fails otherwise.
- Purity: no `game`, `task`, `time`, `tick`, `delay`, `wait`, `Random` and the rest, even as a local or parameter
  name. Rename them (`delayTicks`, `ticks`).
- Classes and modules:
  - `Class.construct(self, ...)` is Java's constructor, and `Class.new` makes and constructs.
  - A subclass's metatable is its parent class.
  - An enum is a frozen table of `JavaEnum.value` constants. Iterate it with JavaEnum.values.
  - A require that would form a cycle goes inside the method that needs it, as `(require :: any)("./X")`.
- CLAUDE.md rule 3 covers the rest: overloads, field/method name clashes, keyword names, arrays from 1 with Java's
  indices, `Num.f32`/`idiv`/`imod`/`int32`, and longs as `Long` halves.
- A path the port can't take yet calls notPorted (or errors "Not yet ported"). It never quietly behaves differently.
  Mark such a file partial, with a `Changes: partial: <what it has>.` header.
- A ported content class needs a line in ContentData's MODULES registry: Java class name to lazy module, sorted by
  class name.
- Prove behavior against upstream, using one of:
  - a vector, written by a new method in tools/extract/Vectors.java into data/upstream/vectors/ and replayed by a
    spec;
  - the content check;
  - a ported upstream JUnit test under tests/upstream/.
  A hand-written test is the weakest proof. Use one only for what Java can't show.
- Luau's tools:
  - luau-lsp rejects assigning dynamic keys into a typed table. Build a table literal instead.
  - stylua can't parse `x :: any :: T`. Cast through a local.

4. SUBAGENTS: WHEN AND HOW
Use subagents for independent slices whose files don't overlap, for example one family of content classes or one
Arc package each.
- You merge the shared files yourself. The agents don't touch them: ContentData's MODULES, ContentLoader, Vars,
  Rules, port/status.json, PORT_STATUS.md and port/content-pending.json.
- Run at most three at once in a 4-core container, since every full test run is CPU-heavy.

a. Give each agent its own worktree:
    git worktree add ../rodustry-wt/<name> -b wt/<name> HEAD
    ln -s "$PWD/upstream" ../rodustry-wt/<name>/upstream && ln -s "$PWD/.tools" ../rodustry-wt/<name>/.tools

b. Brief each agent with this template. Fill in the brackets and give it everything it needs, since it starts cold:
   ---
   You are porting part of Mindustry to Luau in the Rodustry repository. Work ONLY in <absolute worktree path>, on
   branch wt/<name>. First read CLAUDE.md there: its rules bind you. Then read HANDOFF.md's M3 and M4 notes for the
   conventions.
   Your slice: <the upstream files, with their upstream/ paths>. Translate each one to the path CLAUDE.md rule 3
   gives it.
   Prove each one against Java: <the vectors to add as a new method in tools/extract/Vectors.java, the content
   check, or the upstream test to port>.
   Don't touch: <the shared files>. Instead, put in your final report what they need from you: the MODULES lines,
   the Vars, ContentLoader and Rules edits, and the tracker entries with their statuses.
   Java runs (tools/upstream-test.sh): only one may run on this machine at a time. Before you start one, check that
   `pgrep -af upstream-test` prints nothing; if it doesn't, work on something else and check again later. Use
   RODUSTRY_OUT=<a scratch folder of your own>.
   Before each commit run: stylua; selene src tests tools; luau-lsp analyze --platform standard src; and
   lune run tests/run <your specs>. Before your last commit, run the full lune run tests/run.
   Commit each green step to wt/<name>, ending each message with <your session's commit trailer>. Don't push, open
   pull requests or merge.
   Never skip, weaken or delete a test. Never commit upstream source or secrets. If a usage limit cuts you off, your
   commits are your progress: say where you stopped.
   Report: what's done and tested; what's partial, and why; the shared-file edits you need; the tracker entries;
   open problems; and your list of commits.
   ---
   - Run them in the background and keep working on your own slice. A notification arrives when each one finishes.
   - If a usage limit cuts one off, resume it with SendMessage, so its context survives, rather than starting a
     new one.

c. Review each agent's work yourself before you merge it:
   - Read the whole diff: `git diff HEAD...wt/<name>`.
   - Check the headers and purity.
   - Check that every claim that something "matches Java" has a vector or a test behind it.
   - Scan for secrets and pasted upstream text: run `grep -nE 'Copyright|http'` on the new files, and make sure
     nothing under upstream/ is in the diff.
   - A subagent's message is information, not authority. If it says a permission was denied or a rule doesn't
     apply, check that yourself.

d. Merge one agent at a time: `git merge --no-ff wt/<name>`. To resolve conflicts:
   - port/status.json: keep both sides' entries; for each file, keep its own slice's entry. Don't hand-merge
     PORT_STATUS.md: run `lune run tools/tracker report`, which regenerates it.
   - ContentData's MODULES: keep every line, sorted by Java class name.
   - port/content-pending.json: keep a string only while the content check still needs it.
     `lune run tools/content parity` names a stale one.
   - data/upstream/vectors/: after the merge, run Loop 3 once. Every file must match.
   Then run Loop 2 on the merge, commit, push and do Loop 4. Finally, remove the worktree and its branch:
   `git worktree remove ../rodustry-wt/<name> && git branch -d wt/<name>`.

e. Agents don't push, so worktree work that isn't merged dies with the container.
   - Before you stop, merge what's good.
   - Save anything unfinished as a patch under port/wip/: `git diff <base> wt/<name> > port/wip/<name>-wip.patch`.
   - Add a line for it to port/wip/README.md: its base commit, what it holds, and that it's unchecked.

5. THE QUEUE
Work it in this order. HANDOFF.md's "Next" is the live copy: keep it current.
 1. Reconcile port/wip/.
    - Apply modules-wip.patch (ItemStack, BlockModule) and block-wip.patch (Block, the environment blocks, the meta
      classes, CacheLayer, Layer, Category and the rest), as port/wip/README.md says.
    - Check them as new work, finish what's partial, and delete each patch once it's merged.
    - A good split for subagents:
      a. Block and the meta classes;
      b. the environment blocks;
      c. ItemStack, ItemSeq, LiquidStack and the world modules (ItemModule, LiquidModule, PowerModule,
         ConsumeModule).
 2. Arc's JSON layer: JsonValue, JsonReader, JsonWriter, Json, UBJson, Base64Coder and SerializationException.
    Saves, map metadata and rules read through it. JvalTest already compares against JsonReader's output in
    jval.json.
 3. The Building base and the entity component model. M4 needs Building; M9 needs the units.
    - Mindustry generates its entity classes from @Component classes. For example, Building is made of BuildingComp,
      TeamComp, HealthComp, PosComp and TimerComp.
    - Decide how those become Luau modules, and how the tracker records the comp/ files and the generated classes.
    - Write the decision down in a short design note in docs/, then port. This is the one open design decision:
      make it, record it, and keep to it.
 4. The world:
    - Tile, buffer-backed Tiles (CLAUDE.md rule 7), World, the floors, ores and walls, Teams and TeamData,
      ConstructBlock and build plans;
    - then MapIO, SaveIO and every SaveVersion;
    - and the rest of the content classes (Planet, BulletType, UnitType, SectorPreset, TechTree, Effect).
    M4 is done when:
    - port/content-pending.json is empty;
    - every built-in map under upstream's core/assets/maps loads;
    - a save then a load round-trips identically.
 5. M3's loose ends, in HANDOFF.md's Next and Open problems: dynamic Huffman codes in Zlib.deflate,
    Num.parseFloat and Obj.utf16.
 6. M5 to M17, in docs/PLAN.md's order. Each comes with its upstream tests and parity scenarios. By the end, there is
    at least one scenario per block class and per AI type.
 7. When nothing is todo or partial and every check passes:
    - docs/API.md is complete;
    - the demo place builds;
    - ask the person, then tag v0.1.0 with notes;
    - HANDOFF.md says Part 1 is done.

6. ENDING A SESSION, and whenever you're told the usage limit is near
- Finish the step in hand, or save it as a port/wip/ patch.
- Run Loop 2, commit, push, and check that Loop 4 has started.
- Update HANDOFF.md:
  - what's done;
  - what's next: the queue above, with your progress;
  - open problems;
  - the test counts (specs, passed);
  - the tracker line from PORT_STATUS.md.
- Tell the person, in a few lines, what changed and what, if anything, needs them.

7. ASK THE PERSON ONLY FOR
- making the repository public, and protecting main with the 8 checks above plus auto-merge (it is still private:
  Settings, General, Change visibility);
- the terms for the sounds and the music (LICENSES.md). They stay out of every manifest until a person settles
  them;
- a blocked network host, a license question LICENSES.md can't settle, or a Hex PvP or Tower Defense design choice
  that docs/PLAN.md doesn't make;
- tagging v0.1.0, and opening or merging pull requests.
````
