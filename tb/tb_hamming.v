`timescale 1ns/1ps

module tb_hamming;

    parameter VEC_FILE = "tb/vec_ham.hex";
    parameter NVEC     = 2777;

    reg  [31:0] d_wr, d_in;
    reg  [6:0]  p_in;
    wire [6:0]  p_w, p_rx;
    wire [31:0] d_out;
    wire        err, unc, lvalid;
    wire [67:0] loc;
    wire [6:0]  lcnt, lfirst;

    hamming_enc u_enc_w (
        .d_wr (d_wr), .d_rd (32'd0), .en (1'b0), .p_out (p_w));

    hamming_enc u_enc_r (
        .d_wr (32'd0), .d_rd (d_in), .en (1'b1), .p_out (p_rx));

    hamming_dec #(.REPORT_EN(1)) dut (
        .d_in (d_in), .p_in (p_in), .p_rx (p_rx),
        .d_out (d_out), .error (err), .uncorr (unc),
        .loc68 (loc), .loc_cnt (lcnt), .loc_first (lfirst), .loc_valid (lvalid));

    reg [107:0] vec [0:NVEC-1];
    reg [107:0] w;
    reg [38:0]  cw, m;
    reg [31:0]  d;

    integer errors, shown, i, a, b, n, L, pos, seed;
    integer fix, det, sdc;

    task apply;
        input [31:0] dw;
        input [38:0] mask;
        begin
            d_wr = dw;
            #1;
            cw   = {p_w, dw} ^ mask;
            d_in = cw[31:0];
            p_in = cw[38:32];
            #1;
        end
    endtask

    initial begin
`ifdef DUMP
        $dumpfile("tb_hamming.vcd");
        $dumpvars(0, tb_hamming);
`endif
        errors = 0;  shown = 0;  seed = 4242;
        d_wr = 32'd0;  d_in = 32'd0;  p_in = 7'd0;

        for (n = 0; n < 500; n = n + 1) begin
            d = $random(seed);
            apply(d, 39'd0);
            if (d_out !== d || err !== 1'b0 || unc !== 1'b0) begin
                errors = errors + 1;
                $display("LOI khong loi: D=%h d_out=%h err=%b unc=%b", d, d_out, err, unc);
            end
        end
        $display("1. khong loi: xong (%0d loi)", errors);

        for (a = 0; a < 39; a = a + 1)
            for (n = 0; n < 20; n = n + 1) begin
                d = $random(seed);
                m = 39'd1 << a;
                apply(d, m);
                if (d_out !== d || err !== 1'b1 || unc !== 1'b0 ||
                    loc !== {29'd0, m} || lcnt !== 7'd1 || lfirst !== a || lvalid !== 1'b1) begin
                    errors = errors + 1;
                    if (shown < 10) begin
                        shown = shown + 1;
                        $display("LOI 1 bit: vi tri %0d D=%h d_out=%h err=%b unc=%b loc=%h first=%0d",
                                 a, d, d_out, err, unc, loc, lfirst);
                    end
                end
            end
        $display("2. loi 1 bit o 39 vi tri x 20 du lieu: xong (%0d loi)", errors);

        for (a = 0; a < 39; a = a + 1)
            for (b = a + 1; b < 39; b = b + 1) begin
                d = $random(seed);
                m = (39'd1 << a) | (39'd1 << b);
                apply(d, m);
                if (err !== 1'b1 || unc !== 1'b1 || d_out !== d_in) begin
                    errors = errors + 1;
                    if (shown < 20) begin
                        shown = shown + 1;
                        $display("LOI 2 bit: vi tri %0d, %0d  err=%b unc=%b", a, b, err, unc);
                    end
                end
            end
        $display("3. loi 2 bit, 741 to hop: xong (%0d loi)", errors);

        $readmemh(VEC_FILE, vec);
        w = vec[NVEC-1];
        if (w[1:0] !== 2'b00) begin
            errors = errors + 1;
            $display("LOI: khong doc duoc %0d vector tu tep vector (chay tu thu muc goc cua goi ma nguon)", NVEC);
        end else begin
            for (i = 0; i < NVEC; i = i + 1) begin
                w = vec[i];
                m = w[106:68];
                d = w[67:36];
                apply(d, m);
                if (d_out !== w[35:4] || err !== w[3] || unc !== w[2]) begin
                    errors = errors + 1;
                    if (shown < 30) begin
                        shown = shown + 1;
                        $display("LOI vector %0d: D=%h mask=%h  d_out=%h err=%b unc=%b  mong %h %b %b",
                                 i, d, m, d_out, err, unc, w[35:4], w[3], w[2]);
                    end
                end
            end
        end
        $display("4. %0d vector vang: xong (%0d loi)", NVEC, errors);

        $display("5. Cum loi lien tiep L bit, moi vi tri x 8 du lieu (so lan FIX / DET / SDC)");
        for (L = 1; L <= 8; L = L + 1) begin
            fix = 0;  det = 0;  sdc = 0;
            for (pos = 0; pos <= 39 - L; pos = pos + 1)
                for (n = 0; n < 8; n = n + 1) begin
                    d = $random(seed);
                    m = ((39'd1 << L) - 39'd1) << pos;
                    apply(d, m);
                    if (unc)                 det = det + 1;
                    else if (d_out === d)    fix = fix + 1;
                    else                     sdc = sdc + 1;
                end
            $display("    L = %0d : %5d %5d %5d", L, fix, det, sdc);
            if (L == 1 && (det != 0 || sdc != 0)) errors = errors + 1;
            if (L == 2 && (fix != 0 || sdc != 0)) errors = errors + 1;
        end

        $display("6. Cum loi lien tiep L = 9..16 bit, moi vi tri x 8 du lieu (so lan FIX / DET / SDC)");
        for (L = 9; L <= 16; L = L + 1) begin
            fix = 0;  det = 0;  sdc = 0;
            for (pos = 0; pos <= 39 - L; pos = pos + 1)
                for (n = 0; n < 8; n = n + 1) begin
                    d = $random(seed);
                    m = ((39'd1 << L) - 39'd1) << pos;
                    apply(d, m);
                    if (unc)                 det = det + 1;
                    else if (d_out === d)    fix = fix + 1;
                    else                     sdc = sdc + 1;
                end
            $display("    L = %0d : %5d %5d %5d", L, fix, det, sdc);
            if (fix != 0) errors = errors + 1;
        end

        if (errors == 0) $display("tb_hamming: PASS");
        else             $display("tb_hamming: FAIL: %0d loi", errors);
        $finish;
    end

endmodule
