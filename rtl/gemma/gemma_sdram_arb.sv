`timescale 1ns/1ns

// GEMMA SDRAM arbiter module
//
// This module implements an arbiter for the GEMMA pipeline that manages access to the SDRAM controller.
// It arbitrates between requests from different stages of the pipeline and ensures that only one request
// is sent to the SDRAM controller at a time.

module gemma_sdram_arb (
    input logic         clock,
    input logic         reset,

    // Request signals from different stages of the GEMMA pipeline
    // Triangle setup (write only)
    input logic         ts_sdram_req,
    output logic        ts_sdram_ack,
    input logic [25:0]  ts_sdram_addr,
    input logic [127:0] ts_sdram_wdata,
    input logic [15:0]  ts_sdram_strb,

    // Blitter Control path (read only)
    input logic         bc_sdram_req,
    output logic        bc_sdram_ack,
    input logic [25:0]  bc_sdram_addr,
    output logic [1:0]  bc_sdram_rvalid,
    output logic [31:0] bc_sdram_rdata,

    // Blitter data read path
    input logic         br_sdram_req,
    output logic        br_sdram_ack,
    input logic [25:0]  br_sdram_addr,
    input logic [4:0]   br_sdram_tag,
    output logic [1:0]  br_sdram_rvalid,
    output logic [31:0] br_sdram_rdata,
    output logic [4:0]  br_sdram_rtag,

    // Blitter data write path (write only)
    input logic         bw_sdram_req,
    output logic        bw_sdram_ack,
    input logic [25:0]  bw_sdram_addr,
    input logic [127:0] bw_sdram_wdata,
    input logic [15:0]  bw_sdram_strb,

    // Output signals to the SDRAM controller
    output logic         gemma_sdram_req,     // Request signal to the SDRAM controller
    input  logic         gemma_sdram_ack,     // Acknowledge signal from the SDRAM controller
    output logic         gemma_sdram_write,   // Indicates whether the request is a write operation
    output logic [25:0]  gemma_sdram_addr,    // Address for the SDRAM request
    output logic [7:0]   gemma_sdram_tag,     // Tag for the SDRAM request (used for vga)
    output logic [127:0] gemma_sdram_wdata,   // Data to write to the SDRAM if it's a write operation
    output logic [15:0]  gemma_sdram_strb,    // Byte enable signals for the SDRAM request
    input  logic [1:0]   gemma_sdram_rvalid,  // 00: No data, 01:First beat, 10:Middle beats, 11:Last beat
    input  logic [7:0]   gemma_sdram_rtag,     // Tag for the SDRAM response (used for vga)
    input  logic [31:0]  gemma_sdram_rdata    // Data read from the SDRAM
);

// synthesis translate_off
integer gemma_sdram_transaction;
initial gemma_sdram_transaction = 0;

always_ff @(posedge clock) begin
    if (reset) begin
        gemma_sdram_transaction = 0;
    end else begin
        if (br_sdram_ack) begin
            $display("%0t GEMMA_SDRAM %0d READ  BLITTER_DATA addr=%06x tag=%05x",
                     $time, gemma_sdram_transaction, br_sdram_addr, br_sdram_tag);
            gemma_sdram_transaction = gemma_sdram_transaction + 1;
        end
        if (bc_sdram_ack) begin
            $display("%0t GEMMA_SDRAM %0d READ  BLITTER_CTRL addr=%06x",
                     $time, gemma_sdram_transaction, bc_sdram_addr);
            gemma_sdram_transaction = gemma_sdram_transaction + 1;
        end
        if (ts_sdram_ack) begin
            $display("%0t GEMMA_SDRAM %0d WRITE TRIANGLE     addr=%06x strb=%04x data=%032x",
                     $time, gemma_sdram_transaction, ts_sdram_addr,
                     ts_sdram_strb, ts_sdram_wdata);
            gemma_sdram_transaction = gemma_sdram_transaction + 1;
        end
        if (bw_sdram_ack) begin
            $display("%0t GEMMA_SDRAM %0d WRITE BLITTER      addr=%06x strb=%04x data=%032x",
                     $time, gemma_sdram_transaction, bw_sdram_addr,
                     bw_sdram_strb, bw_sdram_wdata);
            gemma_sdram_transaction = gemma_sdram_transaction + 1;
        end
        if (gemma_sdram_rvalid != 2'b00) begin
            $display("%0t GEMMA_SDRAM_RESPONSE valid=%02b tag=%02x data=%08x",
                     $time, gemma_sdram_rvalid, gemma_sdram_rtag, gemma_sdram_rdata);
        end
    end
end
// synthesis translate_on

always_comb begin
    ts_sdram_ack = 1'b0;
    bc_sdram_ack = 1'b0;
    br_sdram_ack = 1'b0;
    bw_sdram_ack = 1'b0;

    if (gemma_sdram_req) begin
        // Wait until the SDRAM controller acknowledges the request
    end else if (br_sdram_req) begin
        br_sdram_ack = 1'b1;
    end else if (bw_sdram_req) begin
        bw_sdram_ack = 1'b1;
    end else if (bc_sdram_req) begin
        bc_sdram_ack = 1'b1;
    end else if (ts_sdram_req) begin
        ts_sdram_ack = 1'b1;
    end
end

always_ff @(posedge clock) begin

    // =============================================================
    // Clear the SDRAM request signals when acknowledged 
    // =============================================================
    if (gemma_sdram_ack) begin
        gemma_sdram_req <= 1'b0;
        gemma_sdram_write <= 1'bx;
        gemma_sdram_addr <= 26'bx;
        gemma_sdram_wdata <= 128'bx;
        gemma_sdram_strb <= 16'bx;
    end

    // =============================================================
    // Choose the next SDRAM request to service
    // =============================================================
    if (br_sdram_ack) begin
        gemma_sdram_req <= 1'b1;
        gemma_sdram_write <= 1'b0;
        gemma_sdram_addr <= br_sdram_addr;
        gemma_sdram_tag <= {3'd0, br_sdram_tag};
    end else if (bc_sdram_ack) begin
        gemma_sdram_req <= 1'b1;
        gemma_sdram_write <= 1'b0;
        gemma_sdram_addr <= bc_sdram_addr;
        gemma_sdram_tag <= {3'd1, 5'b0};
    end else if (ts_sdram_ack) begin
        gemma_sdram_req <= 1'b1;
        gemma_sdram_write <= 1'b1;
        gemma_sdram_addr <= ts_sdram_addr;
        gemma_sdram_wdata <= ts_sdram_wdata;
        gemma_sdram_strb <= ts_sdram_strb;
        gemma_sdram_tag <= 8'hx;
    end else if (bw_sdram_ack) begin
        gemma_sdram_req <= 1'b1;
        gemma_sdram_write <= 1'b1;
        gemma_sdram_addr <= bw_sdram_addr;
        gemma_sdram_wdata <= bw_sdram_wdata;
        gemma_sdram_strb <= bw_sdram_strb;
        gemma_sdram_tag <= 8'hx;
    end

    // =============================================================
    // Pass received data from SDRAM to the appropriate requester
    // =============================================================
    br_sdram_rdata <= 32'bx;
    br_sdram_rvalid <= 2'b0;
    br_sdram_rtag <= 5'bx;
    bc_sdram_rdata <= 32'bx;
    bc_sdram_rvalid <= 2'b0;

    if (gemma_sdram_rvalid!=2'b0) begin
        case (gemma_sdram_rtag[7:5])
            3'd0: begin
                br_sdram_rdata <= gemma_sdram_rdata;
                br_sdram_rvalid <= gemma_sdram_rvalid;
                br_sdram_rtag <= gemma_sdram_rtag[4:0];
            end
            3'd1: begin
                bc_sdram_rdata <= gemma_sdram_rdata;
                bc_sdram_rvalid <= gemma_sdram_rvalid;
            end
            default: ;
        endcase
    end


    // =============================================================
    // Reset
    // =============================================================
    if (reset) begin
        gemma_sdram_req <= 1'b0;
        gemma_sdram_write <= 1'b0;
        gemma_sdram_addr <= 26'b0;
        gemma_sdram_wdata <= 128'b0;
        gemma_sdram_strb <= 16'b0;
    end 
end

endmodule

