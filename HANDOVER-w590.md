# W590 handover (lane 6252, 25 Dec)

Brief: MyDrive\Incubator\3D Web\Sessions\brief-g2-c-messages-2026-12-22.md. Process: ~\.claude\scripts\work\code.md (at step 6).
Earlier notes: C:\src\zz-lane-checkpoints\lane-6230.md and row-W590-design.md (predecessors' judgement calls and names).

## Done
- conescript front end: compiled, `conescript\test.ps1` 29/29 at 61e1f838 (log C:\src\zz-lanes\6247\cs-test3.log). Not rerun after merging master.
- Merged 6247's branch onto origin/master f4c76a0c.
- Sim side wired: simrules.cone (host.arg/send_arg/send, RULE_ARGS, WRITE_ARG/WRITE_SEND, `messages`, `deliver`, `senseEntries`,
  clickBy -> `clicked`, animate -> `created`, the "is now" line prints numbers for non-part fields), simactor.cone (`hearEntries`,
  `deliver` in react), simmessages.cone, simrulescheck.cone `checkMessages()` (12 handlers).
- `pegasus\build.ps1` succeeds (log C:\src\zz-lanes\6252\build3.log).
- NOT YET RUN: any check of the Sim side. checkMessages has never executed.

## Left
1. Set $env:PEGASUS_BROWSER_FILE to a scratch file in your lane folder. Run `pegasus\build\release\pegasus.exe --checks --no-audio`
   (path per build3.log) through loaded-run -LrBuild -LrCores 2; fix what checkMessages says. Then mutant
   `PEGASUS_MUTANT=unknown-said-each-time` must fail its "one line" case (save both logs).
2. `conescript\test.ps1`; `pegasus\tools\press-once-test.ps1` (-LrCores 8), chess-test.ps1, gallery-player-test.ps1.
3. Docs: pegasus/doc/actors/messages.md; design/actions-and-triggers.md (~l.92-102 "two triggers"); actors/sim.md (l.12 react
   order: sends run in rounds, each round's writes apply at its end, cap 16 rounds / 256 messages, unknown verbs to the log;
   a W590 entry under "What exists today"); design/content-language.md (one entry: `on name(params)` and the send).
4. `tools\merge-checks.ps1 -Since master -List` (brief: do not run it whole), tools\names-check.ps1, guidebrowser still builds
   (its import table lacks arg/send; those units are dropped alone). Then quality-pass.md, result.json.

## Judgement calls (for the report)
- Old on(...) rules keep their own path, not lowered into the queue: they fire for every holder containing the part, a message
  stops at the first handler, so lowering would change behaviour (brief "If it falls short"). The queue serves declared handlers.
- Messages run in rounds and each round reads the world as it began (three `n = n + 1` sent together add 1). The alternative,
  settling after each message, would let each see the last one's writes: flag this to the owner.
- Caps 16 rounds / 256 messages a step, one log line, the rest dropped.
- Unknown verb: a `sim:` line on stdout at run time, once per sender, target and verb; not the loader's load problems, which toast.
- A send keeps the visitor whose click or entry began the chain (only engine handlers can name it).
- `entered` fires for a visitor already inside at the first step it is seen; `left(zone, by:)` left out (not approved by Jon).
- `let` written by a handler is refused "'d' is not a `var`" (a let is neither calc nor derive target).
- Engine verbs: `on clicked()` / `on clicked(by: v)`, `on created()`, `on entered(zone, by: v)`; a world may not send these.
  Other engine reports refused "the engine does not send 'X' yet". Handler parameters are never left out.
- Not built: sends to a visitor, `world.x()`, a field of type part as send target, occupied()/if/let/each in a handler.
- Known verbs: the standard's list in handlers.cone `standardVerb`, plus any verb some `on` declares.
- Question for the World designer: the manual says only the browser sends clicked/entered; the messages page sends block.clicked().
  Also the manual writes `on hailed(by: b)` untyped, the brief says typed like fn.

## Public names added (list in the report)
conescript: HandlerParam, HandlerStmt (Set, PlayerSet, Send), HandlerInfo, SendSite, Calc.Arg, Understood.handlers/.sends,
N_ON_HANDLER, N_ON_ASSIGN, ENTRY_ON_FLAG, HOST_ARG, HOST_SEND_ARG, HOST_SEND, sendArgSignature.
pegasuscore: HandlerDecl(s), SendDecl(s), Behaviour.handlers/.sends, SimMessage, EyeAt, SimMessages and its methods,
RuleHost.setArgs, SimRules.messages/.deliver/.senseEntries.
