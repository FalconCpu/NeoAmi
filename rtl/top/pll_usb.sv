`timescale 1ps/1ps

module pll_usb(
	input  logic refclk,
	input  logic rst,
	output logic outclk_0,      // 96 MHz USB clock
	output logic locked
);

// For simulation just model as a passthrough
always begin
    #5208;
    outclk_0 = 1'b0;
    #5208;
    outclk_0 = 1'b1;
end

logic [2:0] counter;
initial begin
    counter = 0;
    locked = 0;
end

always_ff @(posedge refclk or posedge rst) begin
    if (rst) begin
        counter <= 0;
        locked <= 0;
    end else if (counter < 5) begin
        counter <= counter + 1;
        locked <= 0;
    end else begin
        locked <= 1; // Lock after 5 cycles
    end
end


endmodule
