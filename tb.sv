// Testbench for fifo.sv.
//
// Plusargs:  +seed=N   random seed (default 1)
//            +trace    save a waveform to wave.vcd
`timescale 1ns/1ps

module tb;

    localparam int WIDTH  = 8;
    localparam int DEPTH  = 8;
    localparam int CYCLES = 2000;

    logic             clk = 0;
    logic             rst;
    logic             in_valid, in_ready;
    logic [WIDTH-1:0] in_data;
    logic             out_valid, out_ready;
    logic [WIDTH-1:0] out_data;

    fifo #(.WIDTH(WIDTH), .DEPTH(DEPTH)) dut (.*);

    always #5 clk = ~clk;

    // ---------------------------------------------------------------- checking
    // The model: a queue holding what the FIFO should hold.
    logic [WIDTH-1:0] model [$];
    logic [WIDTH-1:0] expected;

    // Coverage counters: did the test reach the interesting cases?
    int n_writes, n_reads, n_full, n_empty, n_both;

    always @(posedge clk) begin
        if (rst) begin
            model.delete();            // reset empties the FIFO, so empty the model too
        end else begin
            // The flags must match the model on every clock edge.
            if (in_ready !== (model.size() < DEPTH))
                $fatal(1, "FLAG_READY: in_ready is %b with %0d words stored", in_ready, model.size());
            if (out_valid !== (model.size() > 0))
                $fatal(1, "FLAG_VALID: out_valid is %b with %0d words stored", out_valid, model.size());

            if (!in_ready)  n_full++;
            if (!out_valid) n_empty++;
            if (in_valid && in_ready && out_valid && out_ready) n_both++;

            if (out_valid && out_ready) begin
                n_reads++;
                expected = model.pop_front();
                if (out_data !== expected) $fatal(1, "SCOREBOARD: expected %0h, got %0h", expected, out_data);
            end

            if (in_valid && in_ready) begin
                n_writes++;
                model.push_back(in_data);
            end
        end
    end

    // The count never goes above DEPTH.
    a_count: assert property (@(posedge clk) disable iff (rst)
        int'(dut.count) <= DEPTH)
        else $fatal(1, "ASSERT_COUNT: count is %0d, the limit is %0d", dut.count, DEPTH);

    // If the reader isn't ready, out_valid and out_data hold steady until it is.
    a_stable: assert property (@(posedge clk) disable iff (rst)
        (out_valid && !out_ready) |=> (out_valid && $stable(out_data)))
        else $fatal(1, "ASSERT_STABLE: output changed while the reader was not ready");

    // ---------------------------------------------------------------- stimulus
    // Inputs change on the falling edge, so they are steady when the FIFO samples them.
    task automatic basic_test();
        logic [WIDTH-1:0] values [3] = '{8'hA1, 8'hB2, 8'hC3};
        foreach (values[i]) begin
            in_valid = 1;
            in_data  = values[i];
            @(negedge clk);
        end
        in_valid  = 0;
        out_ready = 1;
        foreach (values[i]) begin
            if (out_data !== values[i])
                $fatal(1, "BASIC: expected %h, got %h", values[i], out_data);
            @(negedge clk);
        end
        out_ready = 0;
        if (n_writes != 3 || n_reads != 3)
            $fatal(1, "BASIC: expected 3 writes and 3 reads, got %0d and %0d", n_writes, n_reads);
    endtask

    // Each percentage is the chance that the signal is high in a given cycle.
    task automatic random_traffic(input int cycles, input int write_pct, input int read_pct);
        repeat (cycles) begin
            in_valid  = ($urandom_range(99) < write_pct);
            out_ready = ($urandom_range(99) < read_pct);
            in_data   = WIDTH'($urandom);
            @(negedge clk);
        end
    endtask

    // Reset for one cycle while traffic is running. The words inside are thrown away.
    task automatic reset_mid_traffic();
        rst = 1;
        @(negedge clk);
        rst = 0;
    endtask

    // Stop writing and read everything out. Nothing may be left behind.
    task automatic drain();
        in_valid  = 0;
        out_ready = 1;
        repeat (DEPTH + 2) @(negedge clk);
        out_ready = 0;
        if (out_valid) $fatal(1, "DRAIN: the FIFO should be empty");
        if (model.size() != 0) $fatal(1, "DRAIN: %0d words were lost", model.size());
    endtask

    int seed;

    initial begin
        if (!$value$plusargs("seed=%d", seed)) seed = 1;
        void'($urandom(seed));
        if ($test$plusargs("trace")) begin
            $dumpfile("wave.vcd");
            $dumpvars(0, tb);
        end

        rst = 1; in_valid = 0; in_data = 0; out_ready = 0;
        repeat (2) @(negedge clk);
        rst = 0;

        basic_test();
        random_traffic(CYCLES * 3 / 4, 70, 40);   // writes win, so the FIFO fills up
        reset_mid_traffic();                       // while the FIFO still holds words
        random_traffic(CYCLES / 4,     40, 70);   // reads win, so it runs empty
        drain();

        $display("seed %0d: %0d writes, %0d reads | cycles full %0d, empty %0d, read+write %0d",
                 seed, n_writes, n_reads, n_full, n_empty, n_both);
        if (n_full == 0 || n_empty == 0 || n_both == 0)
            $fatal(1, "COVERAGE: a counter is zero, so the test missed a case");
        $display("PASS");
        $finish;
    end

endmodule
