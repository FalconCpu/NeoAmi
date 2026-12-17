`timescale 1ns/1ns

// USB receiver module
//
// Monitors the USB DP and DN lines, receives and decodes USB data packets
//    Basic clock recovery (based on 8X oversampling)
//    Detects start-of-packet and end-of-packet conditions
//    Handles bit-stuffing and NRZI decoding
//    
// Currently only supports full-speed (12 Mbps)
//
// Architecture:
// 1. Sample the DP/DN lines at 8x the data rate (96MHz = 8 samples per bit)
// 2. Detect transitions and recover bit clock
// 3. Decode received bits (NRZI)
// 4. Remove bit-stuffing
// 5. Assemble bytes and output with valid strobe

module usb_rx (
    input  logic       usb_clock,    // 96 MHz clock
    input  logic       usb_dp,       // USB D+ line
    input  logic       usb_dn,       // USB D- line
    input  logic       reset,        // Reset signal - treat as asynchronous to the USB clock

    output logic [7:0] data,         // Received USB data byte
    output logic       data_valid,   // Pulse indicating valid data on 'data' bus
    output logic       eop           // Pulse indicating end-of-packet detected
);

// ===============================================================
//                   Resolve meta-stability of USB input signals
// ===============================================================

logic sync_dp, sync_dn;
logic sync_reset;
logic prev_dn;

always_ff @(posedge usb_clock) begin
    prev_dn <= sync_dn;
    sync_dp <= usb_dp;
    sync_dn <= usb_dn;
    sync_reset <= reset;
end

// ===============================================================
//                   Detect edges and transitions on USB lines
// ===============================================================

logic       idle;
logic       prev_bit;
logic [2:0] phase_count;
logic [2:0] bit_count;
logic [7:0] data_shift; 
logic       complete_word;
logic [2:0] stuff_count;
logic       bit_value;
logic       next_eop;

// verilator lint_off BLKSEQ
always_ff @(posedge usb_clock) begin
    data_valid <= 1'b0;
    eop <= next_eop;
    next_eop <= 1'b0;
    complete_word <= 1'b0;

    bit_value = !sync_dp ^ prev_bit;  // NRZI decoding

    // Serialisation
    phase_count <= phase_count + 3'b1;
    if (phase_count == 3'b111) begin
        prev_bit <= sync_dp;
        if (stuff_count!=3'h5) begin
            data_shift[bit_count] <= bit_value;
            bit_count <= bit_count + 3'b1;
            complete_word <= (bit_count == 3'd7);
            if (bit_value)
                stuff_count <= stuff_count + 3'b1;
            else
                stuff_count <= 3'b0;
        end else begin
            stuff_count <= 3'b0; // Reset stuff count after 5 consecutive bits of the same value
        end

        if (sync_dp==1'b0 && sync_dn==1'b0) begin
            // End-of-packet condition detected
            next_eop <= 1'b1;
            idle <= 1'b1;
        end
    end

    if (complete_word) begin
        data <= data_shift;
        data_valid <= 1'b1;
    end

    if (idle) begin
        bit_count <= 3'd0;
        phase_count <= 3'b0;
        prev_bit <= 1'b1;
        stuff_count <= 3'b0;
    end

    // A low-to-high transition on DN indicates a potential start-of-packet
    if (prev_dn == 1'b0 && sync_dn == 1'b1) begin
        idle <= 1'b0;
        phase_count <= 3'd4;
    end else if (idle) begin
        bit_count <= 3'd4;
    end

    // Handle reset
    if (sync_reset) begin
        idle <= 1'b1;
        phase_count <= 3'b0;
        bit_count <= 3'b0;
        data_shift <= 8'b0;
    end
end



endmodule
