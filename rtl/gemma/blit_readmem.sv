`timescale 1ns/1ns

module blit_readmem(
    input  logic         clk,
    input  logic         reset,

    input  logic         p2_valid,
    output logic         p2_ready,
    input  logic         p2_is_mem,
    input  logic [25:0]  p2_src_address,
    input  logic [25:0]  p2_dst_address,
    input  logic [2:0]   p2_bit_index,
    input  logic         p2_is_text,
    input  logic [7:0]   p2_color,
    input  logic [7:0]   p2_bgcolor,
    input  logic [8:0]   p2_transparent_color,

    output logic         p3_valid,
    output logic [31:0]  p3_data,
    output logic [25:0]  p3_src_address,
    output logic [25:0]  p3_dst_address,
    output logic         p3_is_mem,
    output logic         p3_is_text,
    output logic [2:0]   p3_bit_index,
    output logic [7:0]   p3_color,
    output logic [7:0]   p3_bgcolor,
    output logic [8:0]   p3_transparent_color,

    output logic         sdram_request,
    input  logic         sdram_ready,
    output logic [25:0]  sdram_address,
    output logic [4:0]   sdram_tag,

    input  logic [1:0]   sdram_rvalid,
    input  logic [31:0]  sdram_rdata,
    input  logic [4:0]   sdram_rtag
);

// 128 direct-mapped 16-byte lines: 512 words and 128 tags.
logic [31:0] ram [0:511];
logic [14:0] tags [0:127];
logic [127:0] valid;

localparam STATE_IDLE       = 2'd0;
localparam STATE_WAIT_READY = 2'd1;
localparam STATE_FILL       = 2'd2;

logic [1:0] state;
logic [2:0] tag_sequence;
logic [4:0] pending_tag;
logic [25:0] pending_address;
logic [6:0] pending_line_index;
logic [14:0] pending_line_tag;
logic [1:0] pending_start_word;
logic [1:0] response_beat;

wire [6:0] request_line_index = p2_src_address[10:4];
wire [1:0] response_word = pending_start_word + response_beat;
wire cache_hit = valid[request_line_index]
              && tags[request_line_index] == p2_src_address[25:11];

assign p2_ready = (state == STATE_IDLE);
assign sdram_request = (state == STATE_WAIT_READY);
assign sdram_address = {pending_address[25:2], 2'b00};
assign sdram_tag = {tag_sequence, pending_address[3:2]};

always_ff @(posedge clk) begin
    p3_valid <= 1'b0;

    if (reset) begin
        state <= STATE_IDLE;
        valid <= 128'b0;
        tag_sequence <= 3'b0;
        response_beat <= 2'b0;
        p3_data <= 32'b0;
        p3_src_address <= 26'b0;
        p3_dst_address <= 26'b0;
        p3_is_mem <= 1'b0;
        p3_is_text <= 1'b0;
        p3_bit_index <= 3'b0;
    end else begin
        case (state)
            STATE_IDLE: begin
                if (p2_valid) begin
                    p3_src_address <= p2_src_address;
                    p3_dst_address <= p2_dst_address;
                    p3_is_mem <= p2_is_mem;
                    p3_is_text <= p2_is_text;
                    p3_bit_index <= p2_bit_index;
                    p3_color <= p2_color;
                    p3_bgcolor <= p2_bgcolor;
                    p3_transparent_color <= p2_transparent_color;

                    if (!p2_is_mem) begin
                        p3_data <= {6'b0, p2_src_address};
                        p3_valid <= 1'b1;
                    end else if (cache_hit) begin
                        p3_data <= ram[{request_line_index, p2_src_address[3:2]}];
                        p3_valid <= 1'b1;
                    end else begin
                        pending_address <= p2_src_address;
                        pending_line_index <= request_line_index;
                        pending_line_tag <= p2_src_address[25:11];
                        pending_start_word <= p2_src_address[3:2];
                        state <= STATE_WAIT_READY;
                    end
                end
            end

            STATE_WAIT_READY: begin
                if (sdram_ready) begin
                    pending_tag <= {tag_sequence, pending_start_word};
                    tag_sequence <= tag_sequence + 3'd1;
                    response_beat <= 2'd0;
                    valid[pending_line_index] <= 1'b0;
                    state <= STATE_FILL;
                end
            end

            STATE_FILL: begin
                if (sdram_rvalid != 2'b00 && sdram_rtag == pending_tag) begin
                    ram[{pending_line_index, response_word}] <= sdram_rdata;

                    if (sdram_rvalid == 2'b01) begin
                        p3_data <= sdram_rdata;
                        p3_valid <= 1'b1;
                        response_beat <= 2'd1;
                    end else if (sdram_rvalid == 2'b10) begin
                        response_beat <= response_beat + 2'd1;
                    end else if (sdram_rvalid == 2'b11) begin
                        tags[pending_line_index] <= pending_line_tag;
                        valid[pending_line_index] <= 1'b1;
                        state <= STATE_IDLE;
                    end
                end
            end
        endcase
    end
end

endmodule
