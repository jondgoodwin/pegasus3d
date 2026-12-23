# W582 handover (lane 6079, 23 Dec)
Brief: MyDrive\Incubator\3D Web\Sessions\brief-lodge-decor-2026-12-22.md. Design (checked by a fresh agent): C:\src\zz-lane-checkpoints\row-W582-design.md.

## Done
- `pegasus/worlds/lodge-decor.ddd` written: every brief piece plus bowls, bottles, loaf, tray, wreath, antler shed, hurricane candle. NEVER OPENED in Pegasus yet: expect checker errors and visual fixes.
- `C:\src\zz-lanes\6079\shots.ps1` (-Exe -World -Out -Views "n=ex,ey,ez,lx,ly,lz,fov;..." in cm; makes PNGs) and `gen_costs.py <ddd> <outdir>` (one world a piece, `// piece:` blocks; plus _empty).

## Left
1. Build: `pwsh -NoProfile -File C:\src\factory\tools\loaded-run.ps1 -LrBuild -LrLane 6079 -LrCores 2 pwsh -NoProfile -File C:\src\pegasus3d-wt-6079\pegasus\build.ps1` (this lane's was still queued, stopped). Exe: pegasus\build\release\pegasus.exe.
2. Open the world (shots.ps1, run through loaded-run, -Exe the built exe, -World C:\src\pegasus3d-wt-6079\pegasus\worlds\lodge-decor.ddd): 0 problems, 0 parts dropped; fix. Check especially: loftAlong profile orientation (fold/leaf/frameHills/paddle/throwDraped turns), snowshoe spine, draped throw and quilt shape.
3. Triangles: per piece with env PEGASUS_DRAW_TIMES=1 and PEGASUS_DRAW_EVERY_FRAME=1 (renderactor.cone:1864-1890 prints "last frame: ... N triangles" if 40+ frames were drawn; if --shot draws fewer, say so). Under 3,000 a piece; firewood/bookshelf under 15,000. Arrival time from the log.
4. Pictures in C:\src\zz-lodge\decor\: whole showroom, each group close up at eye height, one sheet a group beside two refs (hearth 2.webp,3.png or 5.png; kitchen 7.png,12.webp; bed/bath 17.webp,13.webp; walls 16.webp,17.webp).
5. `pegasus\tools\lodge-decor-test.ps1` (copy lodge-furniture-test.ps1), `pegasus.exe --checks`, report `Sessions\lane-lodge-decor-report-2026-12-22.md`, quality-pass.md, result.json (outcome report).

## Count across pictures 1-24 (by a Sonnet helper; eye estimates, small items approximate)
Pictures out of 24: plants/greenery/branches 18; cushions/pillows 16; rugs 13; chandeliers 11; pottery/jars/vases 11; bowls/platters 9; books 8; wall sconces 7; throws/pelts 7; candles 6; curtains 6; table/floor lamps 6; fruit/bread 6; framed pictures 5; plates/mugs/glasses 4; pendants 4; lanterns 4; trays 3; antlers 3; small wood boxes 3; firewood 2; fire tools 2; bottles 2; figurines/trophies 2; wreaths 2; baskets 1; cutting board 1; kettle 1; dish towel 1; mirror 1; window-seat cushion 1. Not seen: copper pots, clocks, snowshoes, paddles, separate log racks, bath towels, any bathroom (the brief asks for these anyway: say so in the report).

## Judgement calls
- Colours are materials set on each showroom part: a shape function returns a shape and takes no material (W578 found the same; report it as a missing tool). Sizes are function arguments.
- One chandelier (iron ring), not antler; antler shed as an ornament.
- A test script under pegasus\tools is added beside "this file only" (that sentence is about not touching lodge/furniture worlds).
