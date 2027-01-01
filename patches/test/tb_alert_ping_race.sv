// An alert that crosses a ping, and the next ping after it. One prim_alert_sender and one prim_alert_receiver, each on its own clock, both untouched.
// Cases: the first request at every offset round ping 1, the second request 0 to 31 clocks after the first is acknowledged, GapMin to GapMin+15 clocks between the answer to ping 1 and ping 2.
// Every request must give one alert, and every ping an answer that is not taken from an alert for good: with the wires in order nothing may stay open.
// Run by run.sh. Last line: "RESULT: pass" or "RESULT: FAIL".
module tb_alert_ping_race #(parameter int SenderHalf = 5, parameter int GapMin = 16);
  import prim_alert_pkg::*;
  logic clk_r = 0, clk_s = 0, rst_n = 0;
  always #5 clk_r = ~clk_r;
  always #(SenderHalf) clk_s = ~clk_s;

  alert_rx_t rx; alert_tx_t tx; logic req = 0, ack, ping = 0, pok, integ, alert;
  prim_alert_sender #(.AsyncOn(1), .SkewCycles(1), .IsFatal(0)) u_s (.clk_i(clk_s), .rst_ni(rst_n), .alert_test_i(1'b0), .alert_req_i(req), .alert_ack_o(ack), .alert_state_o(), .alert_rx_i(rx), .alert_tx_o(tx));
  prim_alert_receiver #(.AsyncOn(1), .SkewCycles(1)) u_r (.clk_i(clk_r), .rst_ni(rst_n), .init_trig_i(prim_mubi_pkg::MuBi4False), .ping_req_i(ping), .ping_ok_o(pok), .integ_fail_o(integ), .alert_o(alert), .alert_rx_o(rx), .alert_tx_i(tx));

  int alerts, acks, pongs, faults;
  always @(posedge clk_r) if (rst_n) begin alerts += int'(alert); pongs += int'(pok); faults += int'(integ); end
  always @(posedge clk_s) if (rst_n) acks += int'(ack);

  task automatic send();                                  // a request stands until it is acknowledged, as the peripherals do it
    @(negedge clk_s); req = 1; do @(posedge clk_s); while (!ack); @(negedge clk_s); req = 0;
  endtask
  task automatic do_ping(output bit ok);                  // and so does a ping
    int t = 0; @(negedge clk_r); ping = 1; ok = 0;
    while (!ok && t < 600) begin @(posedge clk_r); ok = pok; t++; end
    @(negedge clk_r); ping = 0;
  endtask

  int cases, lost, unanswered; bit ok1, ok2;
  initial begin
    for (int off = 0; off < 24; off++) for (int gap = GapMin; gap < GapMin + 16; gap++) for (int second = 0; second < 32; second += 1) begin
      rst_n = 0; req = 0; ping = 0; repeat (4) @(negedge clk_s); repeat (4) @(negedge clk_r); alerts = 0; acks = 0; pongs = 0; faults = 0; rst_n = 1;
      repeat (40) @(negedge clk_r); repeat (40) @(negedge clk_s); alerts = 0; faults = 0;
      fork
        begin repeat (off) @(negedge clk_r); send(); repeat (second) @(negedge clk_r); send(); end
        begin repeat (12) @(negedge clk_r); do_ping(ok1); repeat (gap) @(negedge clk_r); do_ping(ok2); end
      join
      repeat (60) @(negedge clk_r); repeat (60) @(negedge clk_s);
      cases++;
      if (!ok1 || !ok2) unanswered++;
      if (alerts != 2) begin if (lost == 0) $display("first: offset %0d, gap %0d, second %0d: 2 requests, %0d acknowledged, %0d alerts, %0d pings answered, %0d faults told", off, gap, second, acks, alerts, pongs, faults); lost++; end
    end
    $display("cases %0d, with a lost alert %0d, with a ping unanswered %0d", cases, lost, unanswered);
    $display("RESULT: %s", lost == 0 && unanswered == 0 ? "pass" : "FAIL"); $finish;
  end
endmodule
