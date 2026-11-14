`timescale 1ns/1ns

// Blitter control module
//
// Reads an instruction stream from SDRAM, and processes blitter commands accordingly
//
// Commands:
// 0x0000   

module blitter_control (
    input  logic        clock,
    input  logic        reset,

    // Signals to hwregs
    input  logic [31:0] blitter_cmd,
    input  logic        blitter_cmd_valid,
    output logic [7:0]  blitter_free,

    // Signals to blitter pipeline
    output logic [25:0] cmd_dest_addr,
    output logic [15:0] cmd_dest_stride,
    output logic [25:0] cmd_src_addr,
    output logic [15:0] cmd_src_stride,
    output logic [15:0] cmd_clip_x1,
    output logic [15:0] cmd_clip_y1,
    output logic [15:0] cmd_clip_x2,
    output logic [15:0] cmd_clip_y2,
    
    output logic        cmd_valid,
    input  logic        cmd_ready,
    output logic [3:0]  cmd_mode,
    output logic [15:0] cmd_color,
    output logic [15:0] cmd_x,
    output logic [15:0] cmd_y,
    output logic [15:0] cmd_width,
    output logic [15:0] cmd_height
);

// ======================================================================
// Blitter commands
// ======================================================================

localparam CMD_SET_DEST   = 16'h0001;
localparam CMD_SET_SRC    = 16'h0002;
localparam CMD_SET_CLIP   = 16'h0003;
localparam CMD_FILL_RECT  = 16'h0004;

logic [25:0] next_bc_dest_addr;
logic [15:0] next_bc_dest_stride;
logic [25:0] next_bc_src_addr;
logic [15:0] next_bc_src_stride;
logic [15:0] next_bc_clip_x1;
logic [15:0] next_bc_clip_y1;
logic [15:0] next_bc_clip_x2;
logic [15:0] next_bc_clip_y2;
logic [3:0]  next_bc_mode;
logic [15:0] next_bc_color;
logic [15:0] next_bc_x;
logic [15:0] next_bc_y;
logic [15:0] next_bc_width;
logic [15:0] next_bc_height;


// ======================================================================
// Fifo to store blitter commands read from SDRAM
// ======================================================================

logic [31:0] instr;
logic        instr_valid;
logic        advance;

sophie_word_fifo  sophie_word_fifo_inst (
    .clock(clock),
    .reset(reset),
    .write_data(blitter_cmd),
    .write_en(blitter_cmd_valid),
    .read_data(instr),
    .read_valid(instr_valid),
    .read_en(advance),
    .slots_free(blitter_free[5:0])
  );

assign blitter_free[7:6] = 2'b00;

// ======================================================================
//                Parser state machine
// ======================================================================

logic [3:0]  state, next_state;
localparam STATE_IDLE  = 4'h0;
localparam STATE_SET_DEST_ARG1 = 4'h1;
localparam STATE_SET_DEST_ARG2 = 4'h2;
localparam STATE_SET_SRC_ARG1  = 4'h3;
localparam STATE_SET_SRC_ARG2  = 4'h4;
localparam STATE_SET_CLIP_ARG1 = 4'h5;
localparam STATE_SET_CLIP_ARG2 = 4'h6;
localparam STATE_FILL_RECT_ARG1 = 4'h7;
localparam STATE_FILL_RECT_ARG2 = 4'h8;
localparam STATE_WAIT = 4'he;
localparam STATE_ERROR = 4'hf;

always_comb begin
    next_bc_dest_addr = cmd_dest_addr;
    next_bc_dest_stride = cmd_dest_stride;
    next_bc_src_addr = cmd_src_addr;
    next_bc_src_stride = cmd_src_stride;
    next_bc_clip_x1 = cmd_clip_x1;
    next_bc_clip_y1 = cmd_clip_y1;
    next_bc_clip_x2 = cmd_clip_x2;
    next_bc_clip_y2 = cmd_clip_y2;
    next_bc_color = cmd_color;
    next_bc_x = cmd_x;
    next_bc_y = cmd_y;
    next_bc_width = cmd_width;
    next_bc_height = cmd_height;
    next_state = state;
    next_bc_mode = cmd_mode;
    advance = 1'b0;
        
    case(state) 
    STATE_IDLE: begin
        if (instr_valid) begin
            case (instr[31:16])
                CMD_SET_DEST : begin next_state = STATE_SET_DEST_ARG1; end
                CMD_SET_SRC  : begin next_state = STATE_SET_SRC_ARG1; end
                CMD_SET_CLIP : begin next_state = STATE_SET_CLIP_ARG1; end
                CMD_FILL_RECT: begin next_bc_color = instr[15:0]; next_state = STATE_FILL_RECT_ARG1; end
                default: next_state = STATE_ERROR;
            endcase
            advance = 1'b1;
        end
    end

    STATE_SET_DEST_ARG1: begin
        if (instr_valid) begin
            next_bc_dest_addr = instr[25:0];
            next_state = STATE_SET_DEST_ARG2;
            advance = 1'b1;
        end
    end

    STATE_SET_DEST_ARG2: begin
        if (instr_valid) begin
            next_bc_dest_stride = instr[15:0];
            next_state = STATE_IDLE;
            advance = 1'b1;
        end
    end

    STATE_SET_SRC_ARG1: begin
        if (instr_valid) begin
            next_bc_src_addr = instr[25:0];
            next_state = STATE_SET_SRC_ARG2;
            advance = 1'b1;
        end
    end

    STATE_SET_SRC_ARG2: begin
        if (instr_valid) begin
            next_bc_src_stride = instr[15:0];
            next_state = STATE_IDLE;
            advance = 1'b1;
        end
    end

    STATE_SET_CLIP_ARG1: begin
        if (instr_valid) begin
            next_bc_clip_x1 = instr[15:0];
            next_bc_clip_y1 = instr[31:16];
            next_state = STATE_SET_CLIP_ARG2;
            advance = 1'b1;
        end
    end

    STATE_SET_CLIP_ARG2: begin
        if (instr_valid) begin
            next_bc_clip_x2 = instr[15:0];
            next_bc_clip_y2 = instr[31:16];
            next_state = STATE_IDLE;
            advance = 1'b1;
        end
    end

    STATE_FILL_RECT_ARG1: begin
        if (instr_valid) begin
            next_bc_x = instr[15:0];
            next_bc_y = instr[31:16];
            next_state = STATE_FILL_RECT_ARG2;
            advance = 1'b1;
        end
    end

    STATE_FILL_RECT_ARG2: begin
        if (instr_valid) begin
            next_bc_width = instr[15:0];
            next_bc_height = instr[31:16];
            next_bc_mode = 4'h0;
            next_state = STATE_WAIT;
            advance = 1'b1;
        end
    end

    STATE_WAIT: begin
        if (cmd_ready) 
            next_state = STATE_IDLE;
    end

    STATE_ERROR: begin
        // Stay in error state until reset
        next_state = STATE_ERROR;
    end

    default: begin
        next_state = STATE_ERROR;
    end
    endcase


    if (reset) begin
        next_state = STATE_IDLE;
    end
end


always_ff @(posedge clock) begin
    cmd_dest_addr <= next_bc_dest_addr;
    cmd_dest_stride <= next_bc_dest_stride;
    cmd_src_addr <= next_bc_src_addr;
    cmd_src_stride <= next_bc_src_stride;
    cmd_clip_x1 <= next_bc_clip_x1;
    cmd_clip_y1 <= next_bc_clip_y1;
    cmd_clip_x2 <= next_bc_clip_x2;
    cmd_clip_y2 <= next_bc_clip_y2;
    cmd_mode <= next_bc_mode;
    cmd_color <= next_bc_color;
    cmd_x <= next_bc_x;
    cmd_y <= next_bc_y;
    cmd_width <= next_bc_width;
    cmd_height <= next_bc_height;
    state <= next_state;

    cmd_valid <= (next_state == STATE_WAIT);
end



endmodule
