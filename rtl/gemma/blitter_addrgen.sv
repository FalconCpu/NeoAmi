`timescale 1ns / 1ps

// Blitter address generator module
//
// Generates memory addresses for blitter operations based on input coordinates and strides

module blitter_addrgen(
    input logic clock,
    input logic reset,

    // Blitter walk interface signals
    input  logic               walk_valid,
    output logic               walk_ready,
    input  logic signed [15:0] walk_x,
    input  logic signed [15:0] walk_y,
    input  logic        [3:0]  walk_mode,

    input  logic signed [15:0] cmd_clip_x1,
    input  logic signed [15:0] cmd_clip_y1,
    input  logic signed [15:0] cmd_clip_x2,
    input  logic signed [15:0] cmd_clip_y2,

    input  logic        [25:0] cmd_dest_addr,
    input  logic        [15:0] cmd_dest_stride,
    input  logic        [25:0] cmd_src_addr,
    input  logic        [15:0] cmd_src_stride,
    input  logic        [15:0] cmd_color,

    // Address generator output signals
    output logic               ag_valid,
    input logic                ag_ready,
    output logic [3:0]         ag_mode,
    output logic [25:0]        ag_dest_addr,
    output logic [25:0]        ag_src_addr
);

logic               this_valid;
logic signed [15:0] this_x;
logic signed [15:0] this_y;
logic        [3:0]  this_mode;

assign walk_ready = ag_ready || reset || !this_valid;

always_comb begin
    ag_valid = this_valid;
    ag_dest_addr = (cmd_dest_addr + {{10{this_x[15]}}, this_x}) + (this_y * cmd_dest_stride) ;
    ag_mode = this_mode;

    if (this_mode==4'h0) begin   
        // Solid color mode - encoded in the source address
        ag_src_addr = {10'b0, cmd_color};
    end else begin
        // Pattern or other modes - source address calculated from coordinates
        ag_src_addr = (cmd_src_addr + {{10{this_x[15]}}, this_x}) + (this_y * cmd_src_stride);
    end

    // Check for clipping against the command clip rectangle
    if (this_x < cmd_clip_x1 || this_y < cmd_clip_y1 || this_x >= cmd_clip_x2 || this_y >= cmd_clip_y2) 
        ag_valid = 1'b0;

end


always_ff @(posedge clock) begin
    if (walk_ready) begin
        this_valid <= walk_valid && !reset;
        this_x     <= walk_x;
        this_y     <= walk_y;
        this_mode  <= walk_mode;
    end
end

endmodule
