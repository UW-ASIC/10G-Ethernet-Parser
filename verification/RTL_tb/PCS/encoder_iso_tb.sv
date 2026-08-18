`timescale 1ns / 1ps
`include "eth_frame_pkg.sv"

module encoder_iso_tb;

    import eth_frame_pkg::*;

    localparam DATA_W = 64;

    logic                      clk;
    logic                      rst_n;
    logic                      i_valid;
    logic [DATA_W - 1 : 0]     i_data;
    logic [DATA_W/8 - 1 : 0]   i_ctrl;
    logic [DATA_W/8 - 1 : 0]   i_keep;
    logic                      i_start;
    logic                      i_idle;
    logic                      i_terminate;
    logic                      i_error;
    logic                      o_valid;
    logic [DATA_W + 1 : 0]     o_data;

    encoder #(.DATA_W(DATA_W)) dut (
        .clk         (clk),
        .rst_n       (rst_n),
        .i_valid     (i_valid),
        .i_data      (i_data),
        .i_ctrl      (i_ctrl),
        .i_keep      (i_keep),
        .i_start     (i_start),
        .i_idle      (i_idle),
        .i_terminate (i_terminate),
        .i_error     (i_error),
        .o_valid     (o_valid),
        .o_data      (o_data)
    );

    // 156.25 MHz
    initial clk = 0;
    always #3.2 clk = ~clk;

    int pass_count, fail_count;

    task automatic do_reset();
        rst_n       = 0;
        i_valid     = 0;
        i_data      = '0;
        i_ctrl      = '0;
        i_keep      = '0;
        i_start     = 0;
        i_idle      = 0;
        i_terminate = 0;
        i_error     = 0;
        @(posedge clk);
        @(posedge clk);
        rst_n = 1;
    endtask

    task automatic test_idle_encoding();
        xgmii_beat_t beat;
        logic [BLOCK_W-1:0] expected;

        $display("\nTEST: Idle encoding");

        beat     = idle_beat();
        expected = idle_block();

        @(negedge clk);

        i_data      = beat.data;
        i_ctrl      = beat.ctrl;
        i_keep      = beat.keep;
        i_start     = beat.start;
        i_idle      = beat.idle;
        i_terminate = beat.terminate;
        i_error     = 1'b0;
        i_valid     = 1'b1;

        #1;

        if ((o_valid === 1'b1) && (o_data === expected)) begin
            pass_count++;
            $display("  PASS: Idle beat encoded correctly");
        end
        else begin
            fail_count++;
            $display("  FAIL: Idle encoding");
            $display("        expected o_valid = 1, actual = %b", o_valid);
            $display("        expected o_data  = %h", expected);
            $display("        actual o_data    = %h", o_data);
        end

        @(negedge clk);
        i_valid = 1'b0;
        i_idle  = 1'b0;
    endtask 

    task automatic test_start_encoding();
        payload_t payload;
        xgmii_beat_t beats [0:255];
        logic [BLOCK_W-1:0] expected;
        int beat_count;

        $display("\nTEST: Start encoding");

        payload.len = 7;
        for (int index = 0; index < payload.len; index++)
            payload.bytes[index] = 8'hA0 + index;

        beat_count = build_xgmii_beats(payload, beats);

        expected = '0;
        expected[1:0]   = SYNC_CTRL;
        expected[9:2]   = BT_START;
        expected[65:10] = beats[0].data[63:8];

        @(negedge clk);

        i_data      = beats[0].data;
        i_ctrl      = beats[0].ctrl;
        i_keep      = beats[0].keep;
        i_start     = beats[0].start;
        i_idle      = beats[0].idle;
        i_terminate = beats[0].terminate;
        i_error     = 1'b0;
        i_valid     = 1'b1;

        #1;

        if ((beat_count > 0) &&
            (o_valid === 1'b1) &&
            (o_data === expected)) begin
            pass_count++;
            $display("  PASS: Start beat encoded correctly");
        end
        else begin
            fail_count++;
            $display("  FAIL: Start encoding");
            $display("        input data      = %h", i_data);
            $display("        expected o_data = %h", expected);
            $display("        actual o_data   = %h", o_data);
            $display("        actual o_valid  = %b", o_valid);
        end

        @(negedge clk);
        i_valid = 1'b0;
        i_start = 1'b0;
    endtask

        task automatic test_data_encoding();
        logic [DATA_W-1:0] test_data;
        logic [BLOCK_W-1:0] expected;

        $display("\nTEST: Data encoding");

        test_data = 64'h0123456789ABCDEF;

        expected = '0;
        expected[1:0]  = SYNC_DATA;
        expected[65:2] = test_data;

        @(negedge clk);

        i_data      = test_data;
        i_ctrl      = 8'h00;
        i_keep      = 8'hFF;
        i_start     = 1'b0;
        i_idle      = 1'b0;
        i_terminate = 1'b0;
        i_error     = 1'b0;
        i_valid     = 1'b1;

        #1;

        if ((o_valid === 1'b1) &&
            (o_data === expected)) begin
            pass_count++;
            $display("  PASS: Data beat encoded correctly");
        end
        else begin
            fail_count++;
            $display("  FAIL: Data encoding");
            $display("        input data      = %h", test_data);
            $display("        expected o_data = %h", expected);
            $display("        actual o_data   = %h", o_data);
            $display("        actual o_valid  = %b", o_valid);
        end

        @(negedge clk);
        i_valid = 1'b0;
    endtask

        task automatic test_terminate_positions();
        logic [DATA_W-1:0] test_data;
        logic [BLOCK_W-1:0] expected;

        $display("\nTEST: All Terminate positions");

        for (int position = 0; position < 8; position++) begin
            test_data = {8{XGMII_IDLE}};

            for (int lane = 0; lane < position; lane++)
                test_data[lane*8 +: 8] = 8'h10 + lane;

            test_data[position*8 +: 8] = XGMII_TERM;

            expected = '0;
            expected[1:0] = SYNC_CTRL;

            case (position)
                0: expected[9:2] = BT_TERM_0;
                1: expected[9:2] = BT_TERM_1;
                2: expected[9:2] = BT_TERM_2;
                3: expected[9:2] = BT_TERM_3;
                4: expected[9:2] = BT_TERM_4;
                5: expected[9:2] = BT_TERM_5;
                6: expected[9:2] = BT_TERM_6;
                7: expected[9:2] = BT_TERM_7;
            endcase

            for (int lane = 0; lane < position; lane++)
                expected[10 + lane*8 +: 8] =
                    test_data[lane*8 +: 8];

            @(negedge clk);

            i_data      = test_data;
            i_ctrl      = 8'hFF << position;
            i_keep      = (8'h01 << position) - 1'b1;
            i_start     = 1'b0;
            i_idle      = 1'b0;
            i_terminate = 1'b1;
            i_error     = 1'b0;
            i_valid     = 1'b1;

            #1;

            if ((o_valid === 1'b1) &&
                (o_data === expected)) begin
                pass_count++;
                $display(
                    "  PASS: TERM_%0d encoded correctly",
                    position
                );
            end
            else begin
                fail_count++;
                $display(
                    "  FAIL: TERM_%0d encoding",
                    position
                );
                $display("        i_keep          = %h", i_keep);
                $display("        input data      = %h", i_data);
                $display("        expected o_data = %h", expected);
                $display("        actual o_data   = %h", o_data);
                $display("        actual o_valid  = %b", o_valid);
            end

            @(negedge clk);
            i_valid     = 1'b0;
            i_terminate = 1'b0;
        end
    endtask

        task automatic test_full_frame_sequence();
        payload_t payload;
        xgmii_beat_t beats [0:255];
        logic [BLOCK_W-1:0] expected;
        int beat_count;

        $display("\nTEST: Full frame sequence");

        payload.len = 37;
        for (int index = 0; index < payload.len; index++)
            payload.bytes[index] = 8'h40 + index;

        beat_count = build_xgmii_beats(payload, beats);

        for (int beat_index = 0;
             beat_index < beat_count;
             beat_index++) begin

            expected = '0;

            if (beats[beat_index].start) begin
                expected[1:0]   = SYNC_CTRL;
                expected[9:2]   = BT_START;
                expected[65:10] = beats[beat_index].data[63:8];
            end
            else if (beats[beat_index].terminate) begin
                expected[1:0] = SYNC_CTRL;

                case (beats[beat_index].keep)
                    8'h00: expected[9:2] = BT_TERM_0;
                    8'h01: expected[9:2] = BT_TERM_1;
                    8'h03: expected[9:2] = BT_TERM_2;
                    8'h07: expected[9:2] = BT_TERM_3;
                    8'h0F: expected[9:2] = BT_TERM_4;
                    8'h1F: expected[9:2] = BT_TERM_5;
                    8'h3F: expected[9:2] = BT_TERM_6;
                    8'h7F: expected[9:2] = BT_TERM_7;
                    default: expected[9:2] = BT_CTRL;
                endcase

                for (int lane = 0; lane < 8; lane++) begin
                    if (beats[beat_index].keep[lane])
                        expected[10 + lane*8 +: 8] =
                            beats[beat_index].data[lane*8 +: 8];
                end
            end
            else if (beats[beat_index].ctrl == 8'h00) begin
                expected[1:0]  = SYNC_DATA;
                expected[65:2] = beats[beat_index].data;
            end
            else if (beats[beat_index].idle) begin
                expected = idle_block();
            end

            @(negedge clk);

            i_data      = beats[beat_index].data;
            i_ctrl      = beats[beat_index].ctrl;
            i_keep      = beats[beat_index].keep;
            i_start     = beats[beat_index].start;
            i_idle      = beats[beat_index].idle;
            i_terminate = beats[beat_index].terminate;
            i_error     = 1'b0;
            i_valid     = 1'b1;

            #1;

            if ((o_valid === 1'b1) &&
                (o_data === expected)) begin
                pass_count++;
                $display(
                    "  PASS: Frame beat %0d encoded correctly",
                    beat_index
                );
            end
            else begin
                fail_count++;
                $display(
                    "  FAIL: Frame beat %0d",
                    beat_index
                );
                $display("        start            = %b",
                         beats[beat_index].start);
                $display("        terminate        = %b",
                         beats[beat_index].terminate);
                $display("        ctrl             = %h",
                         beats[beat_index].ctrl);
                $display("        keep             = %h",
                         beats[beat_index].keep);
                $display("        input data       = %h",
                         beats[beat_index].data);
                $display("        expected o_data  = %h",
                         expected);
                $display("        actual o_data    = %h",
                         o_data);
                $display("        actual o_valid   = %b",
                         o_valid);
            end

            @(negedge clk);
            i_valid     = 1'b0;
            i_start     = 1'b0;
            i_idle      = 1'b0;
            i_terminate = 1'b0;
        end

        $display("  Full frame contained %0d beats", beat_count);
    endtask

        task automatic test_error_encoding();
        logic [BLOCK_W-1:0] expected;

        $display("\nTEST: Error encoding");

        expected = '0;
        expected[1:0]   = SYNC_CTRL;
        expected[9:2]   = BT_CTRL;
        expected[65:10] = {8{7'h1E}};

        @(negedge clk);

        i_data      = {8{XGMII_ERROR}};
        i_ctrl      = 8'hFF;
        i_keep      = 8'hFF;
        i_start     = 1'b0;
        i_idle      = 1'b0;
        i_terminate = 1'b0;
        i_error     = 1'b1;
        i_valid     = 1'b1;

        #1;

        if ((o_valid === 1'b1) &&
            (o_data === expected)) begin
            pass_count++;
            $display("  PASS: Error beat encoded correctly");
        end
        else begin
            fail_count++;
            $display("  FAIL: Error encoding");
            $display("        expected o_data = %h", expected);
            $display("        actual o_data   = %h", o_data);
            $display("        actual o_valid  = %b", o_valid);
        end

        @(negedge clk);
        i_valid = 1'b0;
        i_error = 1'b0;
    endtask




    // --------------------------------------------------------------------------
    // isolated test: you're simulating the MAC TX upstream (driving XGMII beats)
    // and simulating the scrambler downstream (checking the 66-bit encoded output).
    //
    // the encoder is purely combinational. o_data should update same-cycle as inputs.
    //
    // what to check on the output:
    //   - sync header: o_data[1:0] should be 01 for data beats, 10 for control beats
    //   - block type: o_data[9:2] should match the expected type for the input pattern
    //   - payload: remaining 56 bits should contain correctly packed data/control codes
    //
    // *: the encoder is the inverse of the decoder. if you already verified the decoder's
    //    block type table, you know what outputs to expect here. but don't assume the
    //    encoder is correct just because the decoder is, as they were written independently.
    // --------------------------------------------------------------------------

    // test 1: idle encoding
    //   drive: data = 64'h0707070707070707, ctrl = 8'hFF, idle = 1.
    //   expect: sync = 10, block type = 0x1E, payload = 8 x 7'h00 (idle control codes).

    // test 2: start encoding
    //   drive: start beat from build_xgmii_beats (0xFB + 7 data bytes, ctrl = 8'h01).
    //   expect: sync = 10, block type = 0x78, payload = 7 data bytes in correct positions.

    // test 3: data encoding
    //   drive: 8 data bytes, ctrl = 8'h00.
    //   expect: sync = 01, payload = 8 data bytes verbatim.

    // test 4: all terminate positions
    //   for each terminate position (TERM_0 through TERM_7), construct the appropriate
    //   XGMII beat and verify the encoder picks the correct block type code.
    //   *: the encoder determines terminate position from i_keep. verify the mapping:
    //      keep = 8'h00 -> TERM_0 (0x87), keep = 8'h01 -> TERM_1 (0x99), etc.
    //      which way does your encoder compute this? if it uses (i_keep + 1) as a
    //      one-hot, trace through the logic for each value.

    // test 5: full frame sequence
    //   use gen_random_payload() + build_xgmii_beats() to generate a complete beat sequence.
    //   drive every beat through the encoder.
    //   verify: first beat produces block type 0x78, middle beats produce sync=01,
    //   last beat produces the correct TERM_x.

    // test 6: error encoding
    //   drive a beat with i_error = 1.
    //   *: what does the encoder do with this? does it produce a specific block type?
    //      does it set the sync header to 10? check the implementation.

    initial begin
        $display("==============================================");
        $display("  encoder isolated testbench");
        $display("==============================================");
        pass_count = 0;
        fail_count = 0;

        do_reset();

        test_idle_encoding();
        test_start_encoding();
        test_data_encoding();
        test_terminate_positions();
        test_full_frame_sequence();
        test_error_encoding();

        // implement tests here

        $display("\n==============================================");
        $display("  Results: %0d PASSED, %0d FAILED", pass_count, fail_count);
        $display("==============================================");
        $finish;
    end

endmodule