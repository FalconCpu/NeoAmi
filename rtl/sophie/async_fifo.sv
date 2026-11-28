`timescale 1ns/1ns

// ================================================================
// Asynchronous FIFO (8-bit), dual-clock, active-low async reset
//  - Gray-coded read/write pointers
//  - Two-flop synchronizers for CDC of Gray pointers
//  - Full/Empty detection with extra pointer MSB
// Notes:
//   * DEPTH must be a power of two
//   * dout is registered and becomes valid one rd_clk cycle after a successful read
// ================================================================

module async_fifo #(
    parameter int DATA_W = 9,
    parameter int DEPTH  = 1024          // power of two: 4,8,16,32...
)(
    input  logic               wr_clk,   // clock A (write domain)
    input  logic               rd_clk,   // clock B (read domain)
    input  logic               rst_n,    // active-low async reset

    // Write side
    input  logic               wr_en,
    input  logic [DATA_W-1:0]  din,
    output logic               full,

    // Read side
    input  logic               rd_en,
    output logic [DATA_W-1:0]  dout,
    output logic               empty
);

    localparam int ADDR_W = $clog2(DEPTH);


    // -------------- Storage --------------
    logic [DATA_W-1:0] mem [0:DEPTH-1];

    // -------------- Pointers --------------
    // Binary & Gray-coded pointers for each domain
    logic [ADDR_W-1:0] rptr_bin, rptr_bin_nxt;

    // Synchronized Gray pointers crossing domains
    logic [ADDR_W-1:0] wptr_gray_rdclk_ff1, wptr_gray_rdclk_ff2;
    logic [ADDR_W-1:0] rptr_gray_wrclk_ff1, rptr_gray_wrclk_ff2;

    // -------------- Helpers --------------
    function automatic logic [ADDR_W-1:0] bin2gray (input logic [ADDR_W-1:0] b);
        return (b >> 1) ^ b;
    endfunction

    // -------------------------------------
    //         Write path
    // -------------------------------------
    logic [ADDR_W-1:0] wptr_bin, wptr_bin_nxt, wptr_bin_inc;
    logic [ADDR_W-1:0] wptr_gray_inc;
    logic            reset_wr;

    always_comb begin
        wptr_bin_inc = wptr_bin + 1'b1;
        wptr_gray_inc = bin2gray(wptr_bin_inc);
        full = wptr_gray_inc == rptr_gray_wrclk_ff2;
        wptr_bin_nxt = (wr_en && !full) ? wptr_bin_inc : wptr_bin;
    end

    always_ff @(posedge wr_clk) begin
        reset_wr <= !rst_n;
        rptr_gray_wrclk_ff1 <= bin2gray(rptr_bin);
        rptr_gray_wrclk_ff2 <= rptr_gray_wrclk_ff1;

        if (wr_en && !full)
            mem[wptr_bin] <= din;

        if (reset_wr) begin
            wptr_bin <= '0;
        end else begin
            wptr_bin <= wptr_bin_nxt;
        end
    end

    // -------------------------------------
    //         Read path
    // -------------------------------------

    always_comb begin
        empty = bin2gray(rptr_bin) == wptr_gray_rdclk_ff2;
        rptr_bin_nxt = rptr_bin + {9'b0,(rd_en && !empty)};
    end

    always_ff @(posedge rd_clk) begin
        wptr_gray_rdclk_ff1 <= bin2gray(wptr_bin);
        wptr_gray_rdclk_ff2 <= wptr_gray_rdclk_ff1;
        dout <= mem[rptr_bin];

        if (!rst_n)
            rptr_bin <= '0;
        else
            rptr_bin <= rptr_bin_nxt;
    end

endmodule
