`timescale 1ns / 1ps

// Blitter walk module
// 
// walks through a blit - enumerating all the pixels to be processed


module blitter_walk(
    input logic clock,
    input logic reset,

    input  logic               cmd_valid,
    output logic               cmd_ready,
    input  logic        [3:0]  cmd_mode,
    input  logic signed [15:0] cmd_x,
    input  logic signed [15:0] cmd_y,
    input  logic        [15:0] cmd_width,
    input  logic        [15:0] cmd_height,
    
    output logic               walk_valid,
    input  logic               walk_ready,
    output logic        [3:0]  walk_mode,
    output logic signed [15:0] walk_x,
    output logic signed [15:0] walk_y
);

logic                 this_valid, next_valid;
logic        [3:0]    this_mode;
logic signed [15:0]   this_x, next_x;
logic signed [15:0]   this_y, next_y;
logic signed [15:0]   this_x0;
logic signed [15:0]   this_y0;
logic signed [15:0]   this_width;
logic signed [15:0]   this_height;

always_comb begin
    cmd_ready  = !this_valid;

    next_valid = this_valid;
    next_x     = this_x;
    next_y     = this_y;
    walk_mode  = this_mode;
    walk_valid = this_valid;

    if (!walk_ready) begin
        // Hold current state if walk is not ready

    end else begin
        next_x = this_x + 1'b1;
        if (next_x >= this_width) begin
            next_x = 0;
            next_y = this_y + 1;
            if (next_y >= this_height) 
                next_valid = 0;
        end
    end

    walk_valid = next_valid;
    walk_x = this_x + this_x0;
    walk_y = this_y + this_y0;

end

always_ff @(posedge clock) begin
    if (cmd_ready || reset) begin
        this_valid   <= cmd_valid;
        this_x0      <= cmd_x;
        this_y0      <= cmd_y;
        this_mode    <= cmd_mode;
        this_width   <= cmd_width;
        this_height  <= cmd_height;
        this_x       <= 0;
        this_y       <= 0;
    end else begin
        this_x       <= next_x;
        this_y       <= next_y;
    end

end

endmodule
