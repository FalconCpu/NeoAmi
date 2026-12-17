`timescale 1ns/1ns

// Testbench for USB RX PHY module
//
// Tests:
// 1. Basic packet reception with SYNC field
// 2. NRZI decoding
// 3. Bit-stuffing removal
// 4. EOP detection
// 5. Byte assembly and output

module usb_rx_tb ();

localparam CLK_PERIOD = 10.416;  // 96 MHz clock period (10.416ns)
localparam BIT_PERIOD = 83.33;   // USB full-speed bit period (83.33ns = 12MHz)

logic       clk;
logic       reset;
logic       dp, dn;
logic [7:0] data;
logic       data_valid;
logic       eop;

// Local variables for tasks
reg [5:0] consecutive_ones;
reg bit_to_send;
integer task_i, task_j;

// Instantiate the DUT
usb_rx dut (
    .usb_clock(clk),
    .usb_dp(dp),
    .usb_dn(dn),
    .reset(reset),
    .data(data),
    .data_valid(data_valid),
    .eop(eop)
);

// Clock generator
initial begin
    clk = 1'b0;
    forever #(CLK_PERIOD/2) clk = ~clk;
end

// Task to send SYNC field (00000001 = 0x01 in NRZI)
task send_sync();
    begin
        // SYNC = 00000001 (LSB first)
        // This is: six 0s, then 1
        // In NRZI: transitions for 0s, no transition for 1
        
        // Start from J state
        {dp, dn} = 2'b10;
        #(BIT_PERIOD * 10);
        
        // Bit 0 (0): transition to K
        for (task_j = 0; task_j < 8; task_j = task_j + 1) begin
            #(CLK_PERIOD) {dp, dn} = 2'b01;
        end
        
        // Bit 1 (0): transition to J
        for (task_j = 0; task_j < 8; task_j = task_j + 1) begin
            #(CLK_PERIOD) {dp, dn} = 2'b10;
        end
        
        // Bit 2 (0): transition to K
        for (task_j = 0; task_j < 8; task_j = task_j + 1) begin
            #(CLK_PERIOD) {dp, dn} = 2'b01;
        end
        
        // Bit 3 (0): transition to J
        for (task_j = 0; task_j < 8; task_j = task_j + 1) begin
            #(CLK_PERIOD) {dp, dn} = 2'b10;
        end
        
        // Bit 4 (0): transition to K
        for (task_j = 0; task_j < 8; task_j = task_j + 1) begin
            #(CLK_PERIOD) {dp, dn} = 2'b01;
        end
        
        // Bit 5 (0): transition to J
        for (task_j = 0; task_j < 8; task_j = task_j + 1) begin
            #(CLK_PERIOD) {dp, dn} = 2'b10;
        end
        
        // Bit 6 (0): transition to K
        for (task_j = 0; task_j < 8; task_j = task_j + 1) begin
            #(CLK_PERIOD) {dp, dn} = 2'b01;
        end
        
        // Bit 7 (1): no transition, stay in J
        for (task_j = 0; task_j < 8; task_j = task_j + 1) begin
            #(CLK_PERIOD) {dp, dn} = 2'b10;
        end
    end
endtask

// Task to send USB byte (NRZI encoded, with bit-stuffing)
task send_usb_byte(input [7:0] byte_val);
    begin
        consecutive_ones = 0;
        
        // Send 8 bits (LSB first)
        for (task_i = 0; task_i < 8; task_i = task_i + 1) begin
            bit_to_send = byte_val[task_i];
            
            // Check if we need to insert a stuff bit
            if (consecutive_ones == 6) begin
                consecutive_ones = 0;
                // 0 bit = transition (K state then back)
                for (task_j = 0; task_j < 8; task_j = task_j + 1) begin
                    #(CLK_PERIOD) {dp, dn} = 2'b01;
                end
                for (task_j = 0; task_j < 8; task_j = task_j + 1) begin
                    #(CLK_PERIOD) {dp, dn} = 2'b10;
                end
            end
            
            if (bit_to_send == 1'b1) begin
                consecutive_ones = consecutive_ones + 1;
                // 1 bit = no transition (stay same)
                for (task_j = 0; task_j < 8; task_j = task_j + 1) begin
                    #(CLK_PERIOD) {dp, dn} = 2'b10;
                end
            end else begin
                consecutive_ones = 0;
                // 0 bit = transition (K state then back)
                for (task_j = 0; task_j < 8; task_j = task_j + 1) begin
                    #(CLK_PERIOD) {dp, dn} = 2'b01;
                end
                for (task_j = 0; task_j < 8; task_j = task_j + 1) begin
                    #(CLK_PERIOD) {dp, dn} = 2'b10;
                end
            end
        end
    end
endtask

// Task to send EOP (End of Packet)
task send_eop();
    begin
        // EOP: 2 bit times of SE0 (both lines low), then 1 bit of J
        for (task_i = 0; task_i < 16; task_i = task_i + 1) begin
            #(CLK_PERIOD) {dp, dn} = 2'b00;
        end
        
        // 1 bit of J state (DP=1, DN=0) = idle
        for (task_i = 0; task_i < 8; task_i = task_i + 1) begin
            #(CLK_PERIOD) {dp, dn} = 2'b10;
        end
    end
endtask

// Main test
initial begin
    // Initialize
    reset = 1'b1;
    {dp, dn} = 2'b10;  // J state (idle)
    
    #100;
    reset = 1'b0;
    #1000;  // Wait for metastability
    
    $display("=== USB RX PHY Testbench ===");
    $display("Test 1: Send SYNC field + Data bytes + EOP");
    $display("Time: %0d", $time);
    
    // Send SYNC field (required at start of each packet)
    $display("Sending SYNC field...");
    send_sync();
    
    #8333;  // Wait for sync to settle (100 bit times)
    
    // Send a simple byte: 0xA5 (10100101)
    $display("Sending data byte: 0xA5");
    send_usb_byte(8'hA5);
    
    #8333;
    
    // Send another byte: 0x5A (01011010)
    $display("Sending data byte: 0x5A");
    send_usb_byte(8'h5A);
    
    #8333;
    
    // Send EOP
    $display("Sending EOP...");
    send_eop();
    
    #8333;
    
    $display("Test complete at time: %0d", $time);
    $finish;
end

// Monitor outputs
initial begin
    forever begin
        @(posedge clk);
        if (data_valid) begin
            $display("[%0d] RX DATA: 0x%02X", $time, data);
        end
        if (eop) begin
            $display("[%0d] EOP detected", $time);
        end
    end
end

endmodule
