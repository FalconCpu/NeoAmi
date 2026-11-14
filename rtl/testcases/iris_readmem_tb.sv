`timescale 1ns/1ns

module iris_readmem_tb;
    logic clock = 0;
    always #5 clock = ~clock;

    logic reset = 1;
    logic readmem_req = 0;
    wire readmem_ready;
    logic [15:0] readmem_mode = 0;
    logic [25:0] readmem_addr = 0;
    logic [23:0] readmem_z = 0;
    logic [9:0] readmem_x = 0;
    logic [8:0] readmem_bright = 0;
    wire palette_req;
    wire [15:0] palette_mode;
    wire [7:0] palette_color_index;
    wire [9:0] palette_x;
    wire [8:0] palette_bright;
    wire [23:0] palette_z;
    wire readmem_sdram_req;
    wire [25:0] readmem_sdram_addr;
    wire [5:0] readmem_sdram_tag;
    logic readmem_sdram_ready = 0;
    logic [1:0] readmem_sdram_rvalid = 0;
    logic [31:0] readmem_sdram_rdata = 0;
    logic [5:0] readmem_sdram_rtag = 0;

    iris_readmem dut(.*);

    function automatic [7:0] texel(input [25:0] address);
        texel = address[7:0] ^ address[15:8];
    endfunction

    function automatic [31:0] word_at(input [25:0] address);
        word_at = {texel(address+3), texel(address+2),
                   texel(address+1), texel(address)};
    endfunction

    logic [7:0] expected_color [0:15];
    logic [4:0] expected_mode [0:15];
    logic [25:0] request_addr [0:15];
    logic [5:0] request_tag [0:15];
    integer accepted_pixels = 0;
    integer output_pixels = 0;
    integer accepted_requests = 0;

    always @(posedge clock) begin
        if (!reset && readmem_req && readmem_ready) begin
            expected_color[readmem_x] = texel(readmem_addr);
            expected_mode[readmem_x] = {readmem_mode[4:2], readmem_mode[7], readmem_mode[0]};
            accepted_pixels = accepted_pixels + 1;
        end
        if (!reset && readmem_sdram_req && readmem_sdram_ready) begin
            request_addr[accepted_requests] = readmem_sdram_addr;
            request_tag[accepted_requests] = readmem_sdram_tag;
            accepted_requests = accepted_requests + 1;
        end
        if (!reset && palette_req) begin
            if (palette_x !== output_pixels ||
                palette_color_index !== expected_color[output_pixels] ||
                palette_mode[4:0] !== expected_mode[output_pixels] ||
                palette_z !== 24'h100 + output_pixels ||
                palette_bright !== 9'h100)
                $fatal(1, "bad output %0d: x=%0d color=%h expected=%h",
                       output_pixels, palette_x, palette_color_index,
                       expected_color[output_pixels]);
            output_pixels = output_pixels + 1;
        end
    end

    task automatic drive_pixel(input [25:0] address, input [9:0] x,
                               input [15:0] mode);
        readmem_req = 1;
        readmem_addr = address;
        readmem_x = x;
        readmem_mode = mode;
        readmem_z = 24'h100 + x;
        readmem_bright = 9'h100;
    endtask

    task automatic send_pixel(input [25:0] address, input [9:0] x,
                              input [15:0] mode);
        @(negedge clock);
        drive_pixel(address, x, mode);
        do @(posedge clock); while (!readmem_ready);
        @(negedge clock);
        readmem_req = 0;
    endtask

    task automatic respond(input integer index);
        integer beat;
        integer word_offset;
        logic [25:0] address;
        for (beat = 0; beat < 4; beat = beat + 1) begin
            @(negedge clock);
            word_offset = (request_addr[index][3:2] + beat) % 4;
            address = {request_addr[index][25:4], 4'b0} + word_offset * 4;
            readmem_sdram_rvalid = beat == 0 ? 1 : (beat == 3 ? 3 : 2);
            readmem_sdram_rtag = request_tag[index];
            readmem_sdram_rdata = word_at(address);
        end
        @(negedge clock);
        readmem_sdram_rvalid = 0;
    endtask

    task automatic wait_outputs(input integer count);
        while (output_pixels < count) @(negedge clock);
    endtask

    logic [25:0] held_addr;
    logic [5:0] held_tag;
    initial begin
        repeat (3) @(negedge clock);
        reset = 0;

        send_pixel(26'h00100b, 0, 16'h00c0);
        wait (readmem_sdram_req);
        @(negedge clock);
        held_addr = readmem_sdram_addr;
        held_tag = readmem_sdram_tag;
        drive_pixel(26'h00100e, 1, 16'h00c0);
        repeat (6) begin
            @(posedge clock);
            if (readmem_ready || !readmem_sdram_req ||
                readmem_sdram_addr !== held_addr || readmem_sdram_tag !== held_tag)
                $fatal(1, "request was not held stable under backpressure");
        end
        @(negedge clock);
        readmem_sdram_ready = 1;
        @(posedge clock);
        if (!readmem_ready)
            $fatal(1, "pixel not accepted on SDRAM handshake");
        @(negedge clock);
        readmem_req = 0;
        readmem_sdram_ready = 0;
        if (accepted_requests != 1 || request_addr[0] !== 26'h001008 ||
            request_tag[0] !== 6'h08)
            $fatal(1, "incorrect first SDRAM request");
        respond(0);
        wait_outputs(2);
        if (accepted_requests != 1)
            $fatal(1, "same-line pixel issued another request");

        send_pixel(26'h001001, 2, 16'h00c0);
        wait_outputs(3);
        if (accepted_requests != 1 || readmem_sdram_req)
            $fatal(1, "cache hit issued another request");

        send_pixel(26'h001021, 3, 0);
        wait (readmem_sdram_req);
        @(negedge clock);
        drive_pixel(26'h001047, 4, 0);
        repeat (4) begin
            @(posedge clock);
            if (readmem_ready)
                $fatal(1, "accepted a second miss before SDRAM handshake");
        end
        @(negedge clock);
        readmem_sdram_ready = 1;
        @(posedge clock);
        if (!readmem_ready)
            $fatal(1, "second miss not accepted on SDRAM handshake");
        @(negedge clock);
        readmem_req = 0;
        readmem_sdram_ready = 0;
        wait (readmem_sdram_req);
        @(negedge clock);
        if (readmem_sdram_addr !== 26'h001044 || readmem_sdram_tag !== 6'h02)
            $fatal(1, "incorrect second pending miss");
        readmem_sdram_ready = 1;
        @(posedge clock);
        @(negedge clock);
        readmem_sdram_ready = 0;
        if (accepted_requests != 3 || request_addr[1] !== 26'h001020)
            $fatal(1, "missing or duplicated SDRAM request");
        respond(1);
        respond(2);
        wait_outputs(5);

        @(negedge clock);
        reset = 1;
        repeat (2) @(negedge clock);
        reset = 0;
        send_pixel(26'h001047, 5, 0);
        wait (readmem_sdram_req);
        @(negedge clock);
        readmem_sdram_ready = 1;
        @(posedge clock);
        @(negedge clock);
        readmem_sdram_ready = 0;
        if (accepted_requests != 4 || request_tag[3] !== 0)
            $fatal(1, "reset reused stale same-line data");
        respond(3);
        wait_outputs(6);
        if (accepted_pixels != 6)
            $fatal(1, "missing or duplicated pixel input");
        $display("PASS: SDRAM backpressure, coalescing, cache, wrapped bursts, reset");
        $finish;
    end

    initial begin
        #20000;
        $fatal(1, "test timed out");
    end
endmodule
