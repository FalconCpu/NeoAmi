`timescale 1ns / 1ps

// Blitter address generator module
//
// Generates memory addresses for blitter operations based on input coordinates and strides

module blitter_addrgen(
    input logic clock,
    input logic reset,

    // Blitter walk interface signals
    input  logic               bwk_valid,
    output logic               bwk_ready,
    input  logic signed [15:0] bwk_x,
    input  logic signed [15:0] bwk_y,
    input  logic        [3:0]  bwk_mode,

    input  logic signed [15:0] bc_clip_x1,
    input  logic signed [15:0] bc_clip_y1,
    input  logic signed [15:0] bc_clip_x2,
    input  logic signed [15:0] bc_clip_y2,

    input  logic        [25:0] bc_dest_addr,
    input  logic        [15:0] bc_dest_stride,
    input  logic        [25:0] bc_src_addr,
    input  logic        [15:0] bc_src_stride,
    input  logic        [15:0] bc_color,

    // Address generator output signals
    output logic               ag_valid,
    input logic                ag_ready,
    output logic [3:0]         ag_mode,
    output logic [25:0]        ag_dest_addr,
    output logic [25:0]        ag_src_addr
);

logic               next_ag_valid;
logic [25:0]        next_ag_dest_addr;
logic [25:0]        next_ag_src_addr;

assign bwk_ready = ag_ready || reset || !bwk_valid;

always_comb begin
    next_ag_valid = bwk_valid && !reset;
    next_ag_dest_addr = (bc_dest_addr + {{10{bwk_x[15]}}, bwk_x}) + (bwk_y * bc_dest_stride) ;
    if (bwk_mode==4'h0) begin   
        // Solid color mode
        next_ag_src_addr = {10'b0, bc_color};
    end else begin
        // Pattern or other modes can be handled here if needed
        next_ag_src_addr = bc_src_addr + bwk_y * bc_src_stride + {{10{bwk_x[15]}}, bwk_x};
    end

end


always_ff @(posedge clock) begin
    if (ag_ready) begin
        ag_valid     <= next_ag_valid &&  bwk_x >= bc_clip_x1 && bwk_y >= bc_clip_y1 && 
                     bwk_x < bc_clip_x2 && bwk_y < bc_clip_y2;
        ag_dest_addr <= next_ag_dest_addr;
        ag_src_addr  <= next_ag_src_addr;
        ag_mode      <= bwk_mode;
    end
end

endmodule
