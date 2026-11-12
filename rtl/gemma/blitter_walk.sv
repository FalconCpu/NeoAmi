`timescale 1ns / 1ps

// Blitter walk module
// 
// walks through a blit - enumerating all the pixels to be processed


module blitter_walk(
    input logic clock,
    input logic reset,

    input  logic               bc_valid,
    output logic               bc_ready,
    input  logic        [3:0]  bc_mode,
    input  logic signed [15:0] bc_x,
    input  logic signed [15:0] bc_y,
    input  logic        [15:0] bc_width,
    input  logic        [15:0] bc_height,
    
    output logic               bwk_valid,
    input  logic               bwk_ready,
    output logic        [3:0]  bwk_mode,
    output logic signed [15:0] bwk_x,
    output logic signed [15:0] bwk_y
);

logic running, next_running;
logic signed [15:0]   x, next_x, next_bwk_x;
logic signed [15:0]   y, next_y, next_bwk_y;
logic        next_bwk_valid;

always_comb begin
    next_running = running;
    next_x = x;
    next_y = y;
    bc_ready = 1'b0;

    if (!running && bc_valid) begin
        next_running = 1;
        next_x = 0;
        next_y = 0;
    end

    if (running && bwk_ready) begin
        next_x = x + 1'b1;
        if (next_x >= bc_width) begin
            next_x = 0;
            next_y = y + 1;
            if (next_y>=bc_height) begin
                next_running = 0;
                bc_ready = 1'b1;
            end
        end
    end

    next_bwk_x = bc_x + next_x;
    next_bwk_y = bc_y + next_y;

    next_bwk_valid = next_running;

    if (reset) begin
        next_running = 0;
    end
end

always_ff @(posedge clock) begin
    running <= next_running;
    x         <= next_x;
    y         <= next_y;
    bwk_x     <= next_bwk_x;
    bwk_y     <= next_bwk_y;
    bwk_mode  <= bc_mode;
    bwk_valid <= next_bwk_valid;
end

endmodule
