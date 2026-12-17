`timescale 1ns/1ns

// USB PHY module for Sophie
//
// Handles the physical layer interface for USB communication - transmitting and receiving USB signals at
// the electrical level.
//
// Currently only supports "Full speed" USB (12MHz)

module usb_phy (
    input logic       clock,        // 96Mhz USB clock
    input logic       reset,

    // USB pins
    output logic      usb_out_p,       // USB D+ line
    output logic      usb_out_n,       // USB D- line
    output logic      usb_out_en,      // USB output enable
    input logic       usb_in_p,        // USB D+ line input
    input logic       usb_in_n,        // USB D- line input


    // Transmit interface (via an asynchronous FIFO)
    output logic      usb_tx_strobe,    // Indicate we have consumed a byte of transmit data
    input logic       usb_tx_valid,     // Transmit data valid
    input logic [8:0] usb_tx_data,      // Transmit data
                                        // 0x100 = EOP

    // Receive interface
    output logic       usb_rx_strobe,   // Receive data valid
    output logic [8:0] usb_rx_data      // Receive data (0x100 = EOP)
);



// ==================================================================
//                    Reset synchronization
// ==================================================================
// Get the reset signal onto our local clock

logic reset_sync1, reset_sync;
logic reset_state;

always_ff @(posedge clock) begin
    reset_sync1 <= reset;
    reset_sync <= reset_sync1;
    reset_state <= reset_sync || (reset_state && !usb_tx_valid);    // Keep reset active until transmit is not valid
end




// ==================================================================
//                    Transmit Logic
// ==================================================================
// For full speed we output a bit every 8 clock cycles (96MHz / 12MHz = 8)
// For low speed we output a bit every 64 clock cycles (96MHz / 1.5MHz = 64)



logic [2:0]    tx_clkdiv;
logic [2:0]    tx_bitdiv;
logic [5:0]    tx_prev_bits;    // Transmit shift register for serializing data
logic [9:0]    tx_data;         // [9] = Data valid
                                // [8] = EOP indicator
                                // [7:0] = Data bits

always_ff @(posedge clock) begin
    usb_tx_strobe <= 1'b0;

    tx_clkdiv <= tx_clkdiv + 3'b1;     // Divide by 8 to generate the bit clock for full-speed USB

    if (tx_clkdiv==3'h0) begin
        tx_bitdiv <= tx_bitdiv + 3'b1;

        // Load the next word once we have transmitted all bits of the current word
        if (tx_bitdiv == 3'h7 && tx_prev_bits!=6'b111111) begin
            usb_tx_strobe <= 1'b1;
            tx_data <= {usb_tx_valid, usb_tx_data};
        end

        if (reset_state) begin
            // Hold in SE0 (Single-Ended Zero) state during reset
            usb_out_p  <= 1'b0;
            usb_out_n  <= 1'b0;
            usb_out_en <= 1'b1;
            tx_prev_bits <= 6'b0;

        end else if (tx_prev_bits==6'b111111) begin
            // Bit stuffing: insert a 0 after six consecutive 1s
            usb_out_p  <=  usb_out_n;
            usb_out_n  <=  usb_out_p;
            usb_out_en <= 1'b1;
            tx_prev_bits <= 6'b0;
            tx_bitdiv <= tx_bitdiv; // Don't increment bit divider during bit stuffing

        end else if (tx_data[9]==1'b0) begin
            // Idle state - tri-state the outputs
            usb_out_p  <= 1'b1;
            usb_out_n  <= 1'b0;
            usb_out_en <= 1'b0;
            tx_prev_bits <= 6'b0;

        end else if (tx_data[8]==1'b1) begin
            // End of packet (EOP) - Two bits of SE0, One bit of J, then idle
            if (tx_bitdiv<=3'd1) begin
                usb_out_p <= 1'b0;
                usb_out_n <= 1'b0;
                usb_out_en <= 1'b1;
            end else if (tx_bitdiv==3'd2) begin
                usb_out_p <= 1'b1;
                usb_out_n <= 1'b0;
                usb_out_en <= 1'b1;
            end else begin
                usb_out_p <= 1'b1;
                usb_out_n <= 1'b0;
                usb_out_en <= 1'b0;
            end
            tx_prev_bits <= 6'b0;

        end else if (tx_data[{1'b0,tx_bitdiv}]) begin 
            // 1 bit -> keep outputs the same
            usb_out_p  <= usb_out_p;
            usb_out_n  <= usb_out_n;
            usb_out_en <= 1'b1;
            tx_prev_bits <= {tx_prev_bits[4:0], 1'b1};
            
        end else begin
            // 0 bit -> toggle outputs
            usb_out_p  <= usb_out_n;
            usb_out_n  <= usb_out_p;
            usb_out_en <= 1'b1;
            tx_prev_bits <= {tx_prev_bits[4:0], 1'b0};
        end
    end

    if (reset_sync) begin
        tx_clkdiv <= 3'b0;
        tx_bitdiv <= 3'b0;
        usb_tx_strobe <= 1'b0;
        tx_prev_bits <= 6'b0;
        usb_out_p <= 1'b1;
        usb_out_n <= 1'b0;
        usb_out_en <= 1'b1;
    end
end

endmodule
