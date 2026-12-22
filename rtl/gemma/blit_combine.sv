`timescale 1ns/1ns

module blit_combine(
    input logic         clock,
    input logic         reset,       // Active high reset

    // Signals from previous stage in the pipeline
    input logic         p4_write,    // 1 = write
    input logic [25:0]  p4_address,  // Address to write to
    input logic [7:0]   p4_wdata,    // Pixel value to write to memory (rgb)

    // Memory write interface to SDRAM arbiter
    output logic        p5_write,    
    output logic [25:0] p5_address,
    output logic [15:0] p5_wstrb,
    output logic [127:0] p5_wdata
);

logic [25:0] current_address;
logic [127:0] current_data;
logic [15:0] current_wstrb;
logic [3:0]  timeout;

wire [127:0] shifted_data = {120'h0, p4_wdata} << (8*p4_address[3:0]);
wire [15:0]  shifted_wstrb = 16'b0000_0000_0000_0001 << p4_address[3:0];


always_ff @(posedge clock) begin
    p5_write <= 1'b0; // default no write
    p5_wdata <= 128'hx;
    p5_wstrb <= 16'hx;
    p5_address <= 26'hx;

    if (p4_write) begin
        timeout <= 4'd15; // give up after 16 cycles
        if (p4_address[25:4]==current_address[25:4]) begin
            // Same address as last time, combine writes
            current_data  <= current_data | shifted_data;
            current_wstrb <= current_wstrb | shifted_wstrb;
        end else begin
            // New address, push out the old one if needed
            if (current_wstrb != 16'b0) begin
                p5_write   <= 1'b1;
                p5_address <= current_address;
                p5_wdata   <= current_data;
                p5_wstrb   <= current_wstrb;
            end 
            current_address <= {p4_address[25:4],4'b0000};
            current_data    <= shifted_data;
            current_wstrb   <= shifted_wstrb;
        end
    end else begin
        // If data pending for too long, push it out anyway
        if (timeout==4'h0 && current_wstrb != 16'b0) begin
            p5_write   <= 1'b1;
            p5_address <= current_address;
            p5_wdata   <= current_data;
            p5_wstrb   <= current_wstrb;
            current_wstrb <= 16'b0; // Mark as sent
        end 
        timeout <= timeout - 4'd1;
    end

    if (reset) begin
        p5_write   <= 1'b0;
        current_address <= 26'h0;
        current_data <= 128'b0;
        current_wstrb <= 16'b0;
        timeout <= 4'd0;
    end
end

endmodule