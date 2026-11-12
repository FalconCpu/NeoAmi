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

logic [25:0] bc_dest_addr;
logic [15:0] bc_dest_stride;
logic [25:0] bc_src_addr;
logic [15:0] bc_src_stride;
logic [15:0] bc_clip_x1;
logic [15:0] bc_clip_y1;
logic [15:0] bc_clip_x2;
logic [15:0] bc_clip_y2;
logic        bc_valid;
logic        bc_ready;
logic [3:0]  bc_mode;
logic [15:0] bc_color;
logic [15:0] bc_x;
logic [15:0] bc_y;
logic [15:0] bc_width;
logic [15:0] bc_height;

blitter_control  blitter_control_inst (
    .clock(clock),
    .reset(reset),
    .blitter_cmd(blitter_cmd),
    .blitter_cmd_valid(blitter_cmd_valid),
    .blitter_free(blitter_free),
    .bc_dest_addr(bc_dest_addr),
    .bc_dest_stride(bc_dest_stride),
    .bc_src_addr(bc_src_addr),
    .bc_src_stride(bc_src_stride),
    .bc_clip_x1(bc_clip_x1),
    .bc_clip_y1(bc_clip_y1),
    .bc_clip_x2(bc_clip_x2),
    .bc_clip_y2(bc_clip_y2),
    .bc_valid(bc_valid),
    .bc_ready(bc_ready),
    .bc_color(bc_color),
    .bc_x(bc_x),
    .bc_y(bc_y),
    .bc_mode(bc_mode),
    .bc_width(bc_width),
    .bc_height(bc_height)
  );

// ==========================================================
//                       BLITTER WALK
// ==========================================================

logic        bwk_valid;
logic        bwk_ready;
logic [15:0] bwk_x;
logic [15:0] bwk_y;
logic [3:0]  bwk_mode;

blitter_walk  blitter_walk_inst (
    .clock(clock),
    .reset(reset),
    .bc_valid(bc_valid),
    .bc_ready(bc_ready),
    .bc_mode(bc_mode),
    .bc_x(bc_x),
    .bc_y(bc_y),
    .bc_width(bc_width),
    .bc_height(bc_height),
    .bwk_valid(bwk_valid),
    .bwk_ready(bwk_ready),
    .bwk_x(bwk_x),
    .bwk_y(bwk_y),
    .bwk_mode(bwk_mode)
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
    .bwk_valid(bwk_valid),
    .bwk_ready(bwk_ready),
    .bwk_x(bwk_x),
    .bwk_y(bwk_y),
    .bwk_mode(bwk_mode),
    .bc_clip_x1(bc_clip_x1),
    .bc_clip_y1(bc_clip_y1),
    .bc_clip_x2(bc_clip_x2),
    .bc_clip_y2(bc_clip_y2),
    .bc_dest_addr(bc_dest_addr),
    .bc_dest_stride(bc_dest_stride),
    .bc_src_addr(bc_src_addr),
    .bc_src_stride(bc_src_stride),
    .bc_color(bc_color),
    .ag_valid(ag_valid),
    .ag_ready(ag_ready),
    .ag_dest_addr(ag_dest_addr),
    .ag_src_addr(ag_src_addr),
    .ag_mode(ag_mode)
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
