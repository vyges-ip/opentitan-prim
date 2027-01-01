#!/bin/bash
# run.sh <prim_generic rtl> <new run dir> [nopatch]: tb_alert_ping_race on this repository's sender and receiver, with the patches or, to see the fault, without.
# <prim_generic rtl>: hw/ip/prim_generic/rtl of OpenTitan at the same commit. The sender's clock is as fast as the receiver's, 1.7 times as fast, and two and four times slower.
# Works on a copy. Exit code 0 when all four pass. Needs Verilator 5.
set -eo pipefail
here=$(cd "$(dirname "$0")" && pwd); repo=$(cd "$here/../.." && pwd); G=$(cd "$1" && pwd); mkdir "$2"; cd "$2"
cp -R "$repo/rtl" rtl; [ "$3" = nopatch ] || for p in "$repo"/patches/*.patch; do patch -p1 -s -F0 < "$p"; done
bad=0
for c in 5 3 10 20; do
  verilator --binary --timing -j 4 --top-module tb_alert_ping_race -GSenderHalf=$c -GGapMin=16 -Wno-fatal -Wno-lint -DSYNTHESIS +incdir+rtl rtl/prim_util_pkg.sv rtl/prim_mubi_pkg.sv rtl/prim_alert_pkg.sv \
    "$G/prim_flop.sv" "$G/prim_flop_2sync.sv" "$G/prim_buf.sv" rtl/prim_sec_anchor_buf.sv rtl/prim_sec_anchor_flop.sv rtl/prim_diff_decode.sv \
    rtl/prim_alert_sender.sv rtl/prim_alert_receiver.sv "$here/tb_alert_ping_race.sv" --Mdir obj$c -o tb > build$c.log 2>&1 || { tail -20 build$c.log; exit 2; }
  echo "sender half period $c, receiver 5:"; ./obj$c/tb | tee sim$c.log; grep -q 'RESULT: pass' sim$c.log || bad=1
done
exit $bad
