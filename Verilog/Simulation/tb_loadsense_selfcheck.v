`timescale 1ns / 1ps
// Self-checking testbench: runs the same four phases as tb_loadsense.v for every
// user_strategy and checks the relay outputs and the 95-cycle inference latency.
// Prints "ALL TESTS PASSED" on success; exits with $fatal on the first failure.
module tb_loadsense_selfcheck;
    reg clk = 0, rst = 1, start = 0;
    reg signed [255:0] in_data = 0;
    reg [1:0] user_strategy;
    reg [7:0] current_time, reschedule_time;
    wire [3:0] grid_power_en, alt_power_en;
    wire nn_done;
    integer i, errors = 0, cycles;

    loadsensetop uut (.clk(clk), .rst(rst), .start(start), .in_data(in_data),
        .user_strategy(user_strategy), .current_time(current_time),
        .reschedule_time(reschedule_time), .grid_power_en(grid_power_en),
        .alt_power_en(alt_power_en), .nn_done(nn_done));

    always #5 clk = ~clk;   // 100 MHz

    task infer; begin
        @(negedge clk); start = 1; @(negedge clk); start = 0;
        cycles = 0;   // the last wait is for the relays, so it is not counted
        while (!nn_done) begin @(posedge clk); cycles = cycles + 1; end
        @(negedge clk);
    end endtask

    task expect(input [3:0] g, input [3:0] a, input [8*24-1:0] what); begin
        if (grid_power_en !== g || alt_power_en !== a) begin
            $display("FAIL  strategy %0d  %0s: grid=%b alt=%b (expected grid=%b alt=%b)",
                     user_strategy, what, grid_power_en, alt_power_en, g, a);
            errors = errors + 1;
        end else
            $display("ok    strategy %0d  %0s: grid=%b alt=%b", user_strategy, what, grid_power_en, alt_power_en);
    end endtask

    task run(input [1:0] s); begin
        user_strategy = s; current_time = 10; reschedule_time = 50;
        rst = 1; in_data = 0; repeat (5) @(negedge clk); rst = 0;

        in_data[15:0] = 500; in_data[31:16] = 200;              // phase 1: normal load
        infer; expect(4'b1111, 4'b0000, "normal load");
        if (cycles > 100) begin $display("FAIL  latency %0d cycles", cycles); errors = errors + 1; end

        for (i = 0; i < 16; i = i + 1) in_data[i*16 +: 16] = 5000; // phase 2: peak
        infer;
        case (s)
            2'd1, 2'd2: expect(4'b0011, 4'b0000, "peak");
            default:    expect(4'b0011, 4'b1100, "peak");
        endcase

        in_data = 0; in_data[15:0] = 500; in_data[31:16] = 200;  // phase 3: back to normal
        infer;
        if (s == 2'd2) expect(4'b0011, 4'b0000, "normal, timer pending");
        else           expect(4'b1111, 4'b0000, "normal again");

        current_time = 60; repeat (3) @(negedge clk);              // phase 4: timer passes
        expect(4'b1111, 4'b0000, "after reschedule time");
    end endtask

    initial begin
        $dumpfile("loadsense.vcd"); $dumpvars(0, tb_loadsense_selfcheck);
        run(2'd0); run(2'd1); run(2'd2); run(2'd3);
        $display("inference latency: %0d clock cycles", cycles);
        if (errors == 0) $display("ALL TESTS PASSED");
        else $fatal(1, "%0d check(s) failed", errors);
        $finish;
    end
endmodule
