`timescale 1ns/1ps

module tb_dmc_encoder;

    reg  [31:0] d_wr, d_rd;
    reg         en;
    wire [19:0] h;
    wire [15:0] v;

    dmc_encoder dut (
        .d_wr  (d_wr),
        .d_rd  (d_rd),
        .en    (en),
        .h_out (h),
        .v_out (v)
    );

    integer errors, i, a, b, seed;
    reg [19:0] eh;
    reg [15:0] ev;
    reg [31:0] d;

    task ref_enc;
        input  [31:0] din;
        output [19:0] rh;
        output [15:0] rv;
        integer p, sa, sb, j;
        reg [3:0] xa, xb;
        reg [4:0] s;
        begin
            rh = 20'd0;
            for (p = 0; p < 4; p = p + 1) begin
                sa = (p < 2) ? p : p + 2;
                sb = sa + 2;
                xa = din >> (4 * sa);
                xb = din >> (4 * sb);
                s  = {1'b0, xa} + {1'b0, xb};
                rh = rh | ({15'd0, s} << (5 * p));
            end
            for (j = 0; j < 16; j = j + 1)
                rv[j] = din[j] ^ din[j + 16];
        end
    endtask

    task check;
        input [31:0] din;
        input [19:0] xh;
        input [15:0] xv;
        begin
            d_wr = din;  d_rd = ~din;  en = 1'b0;  #1;
            if (h !== xh || v !== xv) begin
                errors = errors + 1;
                $display("LOI (en=0): D=%h  H=%h (mong %h)  V=%h (mong %h)", din, h, xh, v, xv);
            end
            d_wr = ~din;  d_rd = din;  en = 1'b1;  #1;
            if (h !== xh || v !== xv) begin
                errors = errors + 1;
                $display("LOI (en=1): D=%h  H=%h (mong %h)  V=%h (mong %h)", din, h, xh, v, xv);
            end
        end
    endtask

    initial begin
`ifdef DUMP
        $dumpfile("tb_dmc_encoder.vcd");
        $dumpvars(0, tb_dmc_encoder);
`endif
        errors = 0;  seed = 2026;
        d_wr = 32'd0;  d_rd = 32'd0;  en = 1'b0;

        check(32'h1234ABCD, 20'h21AD8, 16'hB9F9);
        check(32'h1234A9C6, 20'h21ACF, 16'hBBF2);
        check(32'h00000000, 20'h00000, 16'h0000);
        check(32'hFFFFFFFF, 20'hF7BDE, 16'h0000);
        check(32'hDEADBEEF, 20'hBEF3D, 16'h6042);
        check(32'h89ABCDEF, 20'h9535C, 16'h4444);
        $display("1. vector da biet: xong (%0d loi)", errors);

        for (a = 0; a < 16; a = a + 1)
            for (b = 0; b < 16; b = b + 1) begin
                d = 32'hA5C30000 | (b << 8) | a;
                ref_enc(d, eh, ev);
                check(d, eh, ev);
                d_wr = d;  en = 1'b0;  #1;
                if (h[4:0] !== (a + b)) begin
                    errors = errors + 1;
                    $display("LOI: %0d + %0d = %0d (mong %0d)", a, b, h[4:0], a + b);
                end
            end
        $display("2. vet can 256 to hop cua cap 0: xong (%0d loi)", errors);

        for (i = 0; i < 2000; i = i + 1) begin
            d = $random(seed);
            ref_enc(d, eh, ev);
            check(d, eh, ev);
        end
        $display("3. 2000 du lieu ngau nhien: xong (%0d loi)", errors);

        if (errors == 0) $display("tb_dmc_encoder: PASS");
        else             $display("tb_dmc_encoder: FAIL: %0d loi", errors);
        $finish;
    end

endmodule
