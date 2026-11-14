`timescale 1ns / 1ps

// Blitter module

module blitter (
    input  logic        clock,
    input  logic        reset,

    // Signals to hwregs
    input  logic [31:0] blitter_cmd,
    input  logic        blitter_cmd_valid,
    output logic [7:0]  blitter_free,

    // Blitter data read path
    output logic        br_sdram_req,
    input  logic        br_sdram_ack,
    output logic [25:0] br_sdram_addr,
    output logic [4:0]  br_sdram_tag,
    input  logic [1:0]  br_sdram_rvalid,
    input  logic [31:0] br_sdram_rdata,
    input  logic [4:0]  br_sdram_rtag,

    // Blitter data write path (write only)
    output logic         bw_sdram_req,
    input  logic         bw_sdram_ack,
    output logic [25:0]  bw_sdram_addr,
    output logic [127:0] bw_sdram_wdata,
    output logic [15:0]  bw_sdram_strb
);

assign br_sdram_req = 0;

// =======================================================
//                       BLITTER CONTROL
// =======================================================

logic [25:0] cmd_dest_addr;
logic [15:0] cmd_dest_stride;
logic [25:0] cmd_src_addr;
logic [15:0] cmd_src_stride;
logic [15:0] cmd_clip_x1;
logic [15:0] cmd_clip_y1;
logic [15:0] cmd_clip_x2;
logic [15:0] cmd_clip_y2;
logic        cmd_valid;
logic        cmd_ready;
logic [3:0]  cmd_mode;
logic [15:0] cmd_color;
logic [15:0] cmd_x;
logic [15:0] cmd_y;
logic [15:0] cmd_width;
logic [15:0] cmd_height;


blitter_control  blitter_control_inst (
    .clock(clock),
    .reset(reset),
    .blitter_cmd(blitter_cmd),
    .blitter_cmd_valid(blitter_cmd_valid),
    .blitter_free(blitter_free),
    .cmd_dest_addr(cmd_dest_addr),
    .cmd_dest_stride(cmd_dest_stride),
    .cmd_src_addr(cmd_src_addr),
    .cmd_src_stride(cmd_src_stride),
    .cmd_clip_x1(cmd_clip_x1),
    .cmd_clip_y1(cmd_clip_y1),
    .cmd_clip_x2(cmd_clip_x2),
    .cmd_clip_y2(cmd_clip_y2),
    .cmd_valid(cmd_valid),
    .cmd_ready(cmd_ready),
    .cmd_mode(cmd_mode),
    .cmd_color(cmd_color),
    .cmd_x(cmd_x),
    .cmd_y(cmd_y),
    .cmd_width(cmd_width),
    .cmd_height(cmd_height)
  );

// ==========================================================
//                       BLITTER WALK
// ==========================================================

logic        walk_valid;
logic        walk_ready;
logic [15:0] walk_x;
logic [15:0] walk_y;
logic [3:0]  walk_mode;

blitter_walk  blitter_walk_inst (
    .clock(clock),
    .reset(reset),
    .cmd_valid(cmd_valid),
    .cmd_ready(cmd_ready),
    .cmd_mode(cmd_mode),
    .cmd_x(cmd_x),
    .cmd_y(cmd_y),
    .cmd_width(cmd_width),
    .cmd_height(cmd_height),
    .walk_valid(walk_valid),
    .walk_ready(walk_ready),
    .walk_mode(walk_mode),
    .walk_x(walk_x),
    .walk_y(walk_y)
  );
// ==========================================================
//                       BLITTER ADDRESS GENERATOR
// ==========================================================

logic        ag_valid;
logic        ag_ready;
logic [3:0]  ag_mode;
logic [25:0] ag_dest_addr;
logic [25:0] ag_src_addr;

blitter_addrgen  blitter_addrgen_inst (
    .clock(clock),
    .reset(reset),
    .walk_valid(walk_valid),
    .walk_ready(walk_ready),
    .walk_x(walk_x),
    .walk_y(walk_y),
    .walk_mode(walk_mode),
    .cmd_clip_x1(cmd_clip_x1),
    .cmd_clip_y1(cmd_clip_y1),
    .cmd_clip_x2(cmd_clip_x2),
    .cmd_clip_y2(cmd_clip_y2),
    .cmd_dest_addr(cmd_dest_addr),
    .cmd_dest_stride(cmd_dest_stride),
    .cmd_src_addr(cmd_src_addr),
    .cmd_src_stride(cmd_src_stride),
    .cmd_color(cmd_color),
    .ag_valid(ag_valid),
    .ag_ready(ag_ready),
    .ag_mode(ag_mode),
    .ag_dest_addr(ag_dest_addr),
    .ag_src_addr(ag_src_addr)
  );
  
// ==========================================================
//                       BLITTER WRITE COMBINE
// ==========================================================

blitter_write_combine  blitter_write_combine_inst (
    .clock(clock),
    .reset(reset),
    .wd_valid(ag_valid),
    .wd_ready(ag_ready),
    .wd_addr(ag_dest_addr),
    .wd_wdata(ag_src_addr[7:0]),
    .bw_sdram_req(bw_sdram_req),
    .bw_sdram_ack(bw_sdram_ack),
    .bw_sdram_addr(bw_sdram_addr),
    .bw_sdram_wdata(bw_sdram_wdata),
    .bw_sdram_strb(bw_sdram_strb)
  );

endmodule
