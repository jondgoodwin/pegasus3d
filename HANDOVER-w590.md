# W590 handover (lane 6247, 25 Dec)

Brief, predecessors' notes: see C:\src\zz-lane-checkpoints\lane-6247.md (this lane), lane-6230.md, row-W590-design.md.

## Done
- conescript front end COMPILES and all 29 tests pass (`conescript\test.ps1`, log zz-lanes\6247\cs-test3.log), with new
  tests\messages.cone/.out, the model-`var` fix (expand.cone varNames), 4a for old keys rules (understand.cone: the RULE is
  dropped with SAYS_CALC), lexer: `on NAME(..){..}` ends at its `}`.
- New pegasuscore\src\simmessages.cone (written, NOT compiled, not yet wired): SimMessage, EyeAt, SimMessages (load, receiver,
  answer + unknown line with dedupe, post, entries, take, overflow). Mutant "unknown-said-each-time".

## Left (Sim side, then tests, docs, checks)
1. simrules.cone:
   - `const RULE_ARGS = 11usize`, `WRITE_ARG = 6u64`, `WRITE_SEND = 7u64`; alloc the args handle after the clock in RuleHost.make (~l.399).
   - hostArg (slots[0]=index -> f64 bits of RULE_ARGS, fail if out of range), hostSendArg (stage WRITE_ARG, slots[0]),
     hostSend (stage WRITE_SEND, slots[0]=site, slots[1]=target f64 bits). In ruleImports (~l.303): HOST_ARG with fieldSignature
     acts=false; HOST_SEND_ARG with sendArgSignature acts=true; HOST_SEND with setFieldSignature acts=true. Names already imported
     in pegasuscore.cone:70. A `pub fn setArgs(self:&uni, &List[u64])` on RuleHost.
   - SimRules: field `pub messages: SimMessages` (none() at ~l.783 is positional). makeFor (~l.856): take behaviour.handlers/sends;
     do NOT early-return when handlers exist; units = unitOrNone(h.unitFor(ENTRY_HANDLER, ENTRY_ON_FLAG | handlers[i].number, 0u32));
     `messages.load(...)`.
   - settle (~l.1314): collect WRITE_ARG values; on WRITE_SEND `messages.post(u32.from(w.a), f64.fromBits(w.b), &args, *byAt[k])`,
     clear args. Explicit branches BEFORE the final else (which is the glide).
   - deliver(step): if queue empty return; rounds: msgs = messages.take(); per message (count <= 256): answer(&slots, step, m) ->
     unit; set args; curBy = m.by; runHandler(unit, step, m.target); after the round settle(step); curBy = NO_BY. More than 16
     rounds or 256 messages: messages.overflow(step).
   - clickBy (~l.1036), after the old move and keys loops (keep their path): `receiver(&slots,"clicked",slot,NO_UNIT)` ->
     runHandler (curBy is still the presser). Return true if any.
   - animate (~l.1132, `!begun` block): after old created rules, before settle: run every handler whose verb is "created", in order.
   - senseEntries(eyes: &List[EyeAt]): if messages.watchedCount()==0 return; slots.refresh(); for each eye and watched zone:
     areas[z].live && eyeInArea(&areas,&slots,areaMutant,z,eye); zoneSlots[w] = areas[z].slot; messages.entries(...).
2. simactor.cone: stepOnce (~l.1354, after self.sense()), if role != SIM_CLIENT: server = one EyeAt per declared net.clients
   (conn = client id, r.person.feet + (0,EYE_HEIGHT,0)), whole = EyeAt(NO_BY, person.feet + ...). react (~l.2597):
   settle, deliver(step), then takeAsks.
3. simrulescheck.cone checkMessages() (pattern checkZones ~l.497, rulesVerdict, readImage, behaviourOfWorld; the existing
   predecessor edit there only updated a constructor): three sends in one handler with values 3,1,2 to one var: none runs before
   the sender returns (var unchanged after clickBy+settle), then in order (final 2; PRINT); known verb passes to holder; no
   handler anywhere = nothing and unknownLines 0; unknown verb twice = exactly one line (print shows it), state unchanged;
   entered once per entry with the visitor (two calls inside = one, out and in = two). Mutant "unknown-said-each-time" must fail it.
4. Docs: pegasus/doc/actors/messages.md, design/actions-and-triggers.md (~l.92-102 "two triggers"), actors/sim.md (l.12 react
   order: sends run in rounds, cap 16/256, unknown verbs to the log), design/content-language.md (one entry `on name(params)`).
5. Checks: conescript\test.ps1; pegasus\build.ps1; `pegasus.exe --checks --no-audio` once; pegasus\tools\press-once-test.ps1
   (-LrCores 8), chess-test.ps1, gallery-player-test.ps1; `tools\merge-checks.ps1 -Since master -List`; tools\names-check.ps1;
   PEGASUS_BROWSER_FILE to a scratch file in the lane folder first; guidebrowser still builds. Then quality-pass.md, result.json.

## Judgement calls (report them; 6230's list in lane-6230.md also applies)
- Old on(...) rules keep their own path: they fire for every holder containing the part, a message stops at the first, so
  lowering them into the queue would change behaviour (brief "If it falls short"). The queue serves declared handlers.
- Rounds: messages of one round read the world as it began (three n = n + 1 add 1).
- `let` written by a handler: refused "'d' is not a `var`" (a let is neither calc nor derive target).
- entered fires for a visitor already inside at the first step it is seen.
- left(zone, by:) left out (not approved by Jon).
