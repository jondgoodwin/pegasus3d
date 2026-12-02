# W266 handover (stopped at coordinator's request, 2 Dec)

Done (commit 52f2663, branch w266-netmsg-stream): pegasuscore/src/simactor.cone gets actor NetWalk (walks a NetEventGen into Sim.onNet);
openNet uses `let bound, events = mustListen/mustConnect(...)` then `NetWalk().run(events, me)`. Imports in pegasuscore.cone and
pegasus/src/pegasus.cone: EventHandler/eventHandler replaced by NetEventGen (pegasus.cone's import was unused).
Builds: pegasus and pegasusserver compile against Cone master 8f6141f48.
Run: pegasus.exe --checks exit 0; net-test loop, loss, rejoin, glide pass; chess-test all passed; net-test refuse FAILS identically
on pegasus3d master's old build (stale scenario, not this change). net-test avatar was cut off, not judged.
Left: re-run `tools\net-test.ps1 avatar`, `glideloss`, `lamp`, full suite after 11:00; browser/ (separate older program) still uses
EventHandler/eventHandler/pairInProcess in browser.cone, server.cone, simactor.cone, viewactor.cone: not migrated (not in brief; needs
the pair's two streams handed to two walker actors, wire() takes a stream not a handler).
