// A small synchronous FIFO (first in, first out queue).
//
// Write side: a word goes in on a clock edge where in_valid and in_ready are both high.
// Read side:  a word comes out on a clock edge where out_valid and out_ready are both high.

module fifo #(
    parameter int WIDTH = 8,
    parameter int DEPTH = 8            // must be a power of two, so the pointers wrap by themselves
) (
    input  logic             clk,
    input  logic             rst,      // synchronous, active high

    input  logic             in_valid,
    output logic             in_ready,
    input  logic [WIDTH-1:0] in_data,

    output logic             out_valid,
    input  logic             out_ready,
    output logic [WIDTH-1:0] out_data
);

    localparam int PTR_W = $clog2(DEPTH);

    logic [WIDTH-1:0] mem [DEPTH];
    logic [PTR_W-1:0] wr_ptr;          // next slot to write
    logic [PTR_W-1:0] rd_ptr;          // oldest word, next to be read
    logic [PTR_W:0]   count;           // one extra bit, because it has to hold 0 to DEPTH

    // When the pointers are equal the FIFO is either empty or full. count tells us which.
    assign in_ready  = (count != (PTR_W+1)'(DEPTH));
    assign out_valid = (count != 0);
    assign out_data  = mem[rd_ptr];

    logic do_write, do_read;
    assign do_write = in_valid && in_ready;
    assign do_read  = out_valid && out_ready;

    always_ff @(posedge clk) begin
        if (rst) begin
            wr_ptr <= '0;
            rd_ptr <= '0;
            count  <= '0;
        end else begin
            if (do_write) begin
                mem[wr_ptr] <= in_data;
                wr_ptr      <= wr_ptr + 1'b1;
            end

            if (do_read) begin
                rd_ptr <= rd_ptr + 1'b1;
            end

            case ({do_write, do_read})
                2'b10:   count <= count + 1'b1;
                2'b01:   count <= count - 1'b1;
                default: count <= count;       // neither, or both at once: no net change
            endcase
        end
    end

endmodule
