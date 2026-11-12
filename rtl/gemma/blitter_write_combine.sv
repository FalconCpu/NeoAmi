`timescale 1ns / 1ps

// Blitter write combine module
//
// Combines write data for the blitter before sending it to memory

module blitter_write_combine(
    input logic clock,
    input logic reset,

    input logic         wd_valid,
    output logic        wd_ready,
    input logic [25:0]  wd_addr,
    input logic [7:0]   wd_wdata,

    // Connection to SDRAM write interface
    output logic         bw_sdram_req,
    input  logic         bw_sdram_ack,
    output logic [25:0]  bw_sdram_addr,
    output logic [127:0] bw_sdram_wdata,
    output logic [15:0]  bw_sdram_strb
);


// ===============================================================
//                Combine logic
// ===============================================================

logic [127:0] data, next_data;
logic [15:0]  strb, next_strb;
logic [25:0]  addr, next_addr;
logic [5:0]   idle_count, next_idle_count;
logic         dirty, next_dirty;
logic         do_write;

always_comb begin
    next_data = data;
    next_strb = strb;
    next_addr = addr;
    next_dirty = dirty;
    do_write = 1'b0;
    next_idle_count = idle_count;

    if (wd_valid && wd_ready) begin

        if (dirty && (wd_addr[25:4] != addr[25:4])) begin
            do_write = 1'b1;
            next_dirty = 1'b0;
            next_addr = 26'bx;
            next_data = 128'bx;
            next_strb = 16'b0;
        end

        next_data[wd_addr[3:0]*8 +: 8]  = wd_wdata;
        next_strb[wd_addr[3:0]] = 1'b1;
        next_addr  = {wd_addr[25:4],4'b0};
        next_dirty = 1'b1;
        next_idle_count = 0;
    end

    if (!wd_valid)
        next_idle_count = idle_count + 1;

    if (idle_count == 63 && dirty) begin
        do_write = 1'b1;
        next_dirty = 1'b0;
        next_addr = 26'bx;
        next_data = 128'bx;
        next_strb = 16'b0;
    end

    if (reset) begin
        next_data = 128'bx;
        next_strb = 16'b0;
        next_addr = 26'b0;
        next_dirty = 1'b0;
    end
end

always_ff @(posedge clock) begin
    data <= next_data;
    strb <= next_strb;
    addr <= next_addr;
    dirty <= next_dirty;
    idle_count <= next_idle_count;
end

// ===============================================================
//                Output fifo
// ===============================================================

logic [4:0]    wr_ptr, next_wr_ptr;
logic [4:0]    rd_ptr, next_rd_ptr;
logic [169:0]  fifo[0:31];
logic [5:0]    slots_free;


always_comb begin
    next_wr_ptr = wr_ptr;
    next_rd_ptr = rd_ptr;
    if (do_write) 
        next_wr_ptr = wr_ptr + 1;
    if (bw_sdram_ack) 
        next_rd_ptr = rd_ptr + 1;
    if (reset) begin
        next_wr_ptr = 5'b0;
        next_rd_ptr = 5'b0;
    end
    slots_free = 32 - (wr_ptr - rd_ptr);
end

always_ff @(posedge clock) begin
    wr_ptr <= next_wr_ptr;
    rd_ptr <= next_rd_ptr;
    if (do_write)
        fifo[wr_ptr] <= {addr, strb, data};
    {bw_sdram_addr, bw_sdram_strb, bw_sdram_wdata} <= fifo[next_rd_ptr];
    bw_sdram_req <= next_rd_ptr != wr_ptr;
    wd_ready <= slots_free >= 2;
end


endmodule
