`timescale 1ns/1ps

module tb_dmc_decoder;

    parameter VEC_FILE = "tb/vec_dmc.hex";
    parameter NVEC     = 7371;

    reg  [31:0] d_in;
    reg  [19:0] h_in;
    reg  [15:0] v_in;

    wire [31:0] d_out0, d_out1;
    wire        err0, err1, unc0, unc1;
    wire [67:0] loc0, loc1;
    wire [6:0]  cnt0, cnt1, fst0, fst1;
    wire        val0, val1;

    dmc_decoder_top #(.LOCATOR_MODE(0), .REPORT_EN(1)) dut0 (
        .d_in (d_in), .h_in (h_in), .v_in (v_in),
        .d_out (d_out0), .error (err0), .uncorr (unc0),
        .loc68 (loc0), .loc_cnt (cnt0), .loc_first (fst0), .loc_valid (val0));

    dmc_decoder_top #(.LOCATOR_MODE(1), .REPORT_EN(1)) dut1 (
        .d_in (d_in), .h_in (h_in), .v_in (v_in),
        .d_out (d_out1), .error (err1), .uncorr (unc1),
        .loc68 (loc1), .loc_cnt (cnt1), .loc_first (fst1), .loc_valid (val1));

    wire [63:0]  dout_all = {d_out1, d_out0};
    wire [1:0]   err_all  = {err1, err0};
    wire [1:0]   unc_all  = {unc1, unc0};
    wire [135:0] loc_all  = {loc1, loc0};
    wire [13:0]  cnt_all  = {cnt1, cnt0};
    wire [13:0]  fst_all  = {fst1, fst0};

    reg  [31:0] d_ref;
    wire [19:0] h_ref;
    wire [15:0] v_ref;
    dmc_encoder u_ref (
        .d_wr (d_ref), .d_rd (32'd0), .en (1'b0), .h_out (h_ref), .v_out (v_ref));

    reg [171:0] vec [0:NVEC-1];
    reg [171:0] w;
    reg [67:0]  cw, m;
    reg [31:0]  d;
    reg [33:0]  exp_r, got_r;

    integer errors, shown, i, k, md, L, pos, n, seed, c, fd;
    integer fix [0:1];
    integer det [0:1];
    integer sdc [0:1];

    task apply;
        input [31:0] dw;
        input [67:0] mask;
        begin
            d_ref = dw;
            #1;
            cw   = {v_ref, h_ref, dw} ^ mask;
            d_in = cw[31:0];
            h_in = cw[51:32];
            v_in = cw[67:52];
            #1;
        end
    endtask

    function integer classify;
        input [31:0] dw;
        input [31:0] dout;
        input        unc;
        begin
            if (unc)               classify = 1;
            else if (dout === dw)  classify = 0;
            else                   classify = 2;
        end
    endfunction

    task clear_cnt;
        begin
            for (md = 0; md < 2; md = md + 1) begin
                fix[md] = 0;  det[md] = 0;  sdc[md] = 0;
            end
        end
    endtask

    task tally;
        input [31:0] dw;
        begin
            for (md = 0; md < 2; md = md + 1) begin
                c = classify(dw, dout_all[32*md +: 32], unc_all[md]);
                if (c == 0)      fix[md] = fix[md] + 1;
                else if (c == 1) det[md] = det[md] + 1;
                else             sdc[md] = sdc[md] + 1;
            end
        end
    endtask

    task show_example;
        input [31:0] dw;
        input [67:0] mask;
        begin
            apply(dw, mask);
            $display("   D = %h, mat na = %h, D' = %h", dw, mask, d_in);
            $display("   che do 0: d_out = %h  error = %b  uncorr = %b", d_out0, err0, unc0);
            $display("   che do 1: d_out = %h  error = %b  uncorr = %b", d_out1, err1, unc1);
            #8;
        end
    endtask

    initial begin
`ifdef DUMP
        $dumpfile("tb_dmc_decoder.vcd");
        $dumpvars(0, tb_dmc_decoder);
        $dumpoff;
`endif
        errors = 0;  shown = 0;  seed = 777;
        d_in = 32'd0;  h_in = 20'd0;  v_in = 16'd0;  d_ref = 32'd0;

        $readmemh(VEC_FILE, vec);
        w = vec[NVEC-1];
        if (w[1:0] !== 2'b00) begin
            errors = errors + 1;
            $display("LOI: khong doc duoc %0d vector tu tep vector (chay tu thu muc goc cua goi ma nguon)", NVEC);
        end else begin
            for (i = 0; i < NVEC; i = i + 1) begin
                w = vec[i];
                m = w[169:102];
                d = w[101:70];
                apply(d, m);
                for (md = 0; md < 2; md = md + 1) begin
                    exp_r = w[36 - 34*md +: 34];
                    got_r = {dout_all[32*md +: 32], err_all[md], unc_all[md]};
                    if (got_r !== exp_r) begin
                        errors = errors + 1;
                        if (shown < 10) begin
                            shown = shown + 1;
                            $display("LOI vector %0d che do %0d: D=%h mask=%h  nhan {d_out,err,unc}=%h_%b%b  mong %h_%b%b",
                                     i, md, d, m, got_r[33:2], got_r[1], got_r[0],
                                     exp_r[33:2], exp_r[1], exp_r[0]);
                        end
                    end
                end
            end
        end
        $display("1. %0d vector vang x 2 che do: xong (%0d loi)", NVEC, errors);

`ifdef DUMP
        $dumpon;
`endif
        $display("   (dang song cua hai vi du bat dau tai t = %0d ns, moi vi du 10 ns)", $time);
        if ($test$plusargs("FIGTIME")) begin
            fd = $fopen("fig_t33.txt", "w");  $fdisplay(fd, "%0d", $time);  $fclose(fd);
        end
        $display("2. Vi du 1: hai loi D0, D24 o hai cap dung chung cot");
        show_example(32'h1234ABCD, 68'h0_0000_0000_0100_0001);
        if (d_out0 !== 32'h1235AACD || unc0 !== 1'b0) errors = errors + 1;
        if (d_out1 !== 32'h1234ABCD || unc1 !== 1'b0) errors = errors + 1;
        $display("   Vi du 2: tong hai ky hieu bang 15, lat ca 8 bit");
        show_example(32'h1234A9C6, 68'h0_0000_0000_0000_0F0F);
        if (d_out0 !== 32'h1234A6C9 || unc0 !== 1'b0) errors = errors + 1;
        if (unc1 !== 1'b1)                            errors = errors + 1;
        $display("   xong (%0d loi)", errors);
`ifdef DUMP
        $dumpoff;
`endif

        for (k = 0; k < 68; k = k + 1)
            for (n = 0; n < 20; n = n + 1) begin
                d = $random(seed);
                m = 68'd1 << k;
                apply(d, m);
                for (md = 0; md < 2; md = md + 1)
                    if (dout_all[32*md +: 32] !== d || err_all[md] !== 1'b1 || unc_all[md] !== 1'b0 ||
                        loc_all[68*md +: 68] !== m || cnt_all[7*md +: 7] !== 7'd1 ||
                        fst_all[7*md +: 7] !== k) begin
                        errors = errors + 1;
                        if (shown < 20) begin
                            shown = shown + 1;
                            $display("LOI 1 bit: vi tri %0d che do %0d D=%h d_out=%h err=%b unc=%b loc=%h",
                                     k, md, d, dout_all[32*md +: 32], err_all[md], unc_all[md],
                                     loc_all[68*md +: 68]);
                        end
                    end
            end
        $display("3. loi 1 bit o 68 vi tri x 20 du lieu: xong (%0d loi)", errors);

        $display("4. Cum loi lien tiep L bit, moi vi tri x 8 du lieu (so lan FIX / DET / SDC)");
        $display("    L |      che do 0     |      che do 1");
        for (L = 1; L <= 8; L = L + 1) begin
            clear_cnt;
            for (pos = 0; pos <= 68 - L; pos = pos + 1)
                for (n = 0; n < 8; n = n + 1) begin
                    d = $random(seed);
                    m = ((68'd1 << L) - 68'd1) << pos;
                    apply(d, m);
                    tally(d);
                end
            $display("    %0d | %5d %5d %5d | %5d %5d %5d", L,
                     fix[0], det[0], sdc[0], fix[1], det[1], sdc[1]);
            for (md = 0; md < 2; md = md + 1) begin
                if (L <= 5 && (det[md] != 0 || sdc[md] != 0)) begin
                    errors = errors + 1;
                    $display("LOI: che do %0d khong sua het cum loi %0d bit", md, L);
                end
                if (md >= 1 && sdc[md] != 0) begin
                    errors = errors + 1;
                    $display("LOI: che do %0d co SDC voi cum loi %0d bit", md, L);
                end
            end
        end
        $display("   (mo hinh Python, theo so vi tri: L=6: 59/0/4 | 61/2/0;  L=7: 52/0/10 | 54/8/0;  L=8: 45/0/16 | 47/14/0)");

        $display("5. Loi ngau nhien k bit tren 68 bit, 5000 lan (so lan FIX / DET / SDC)");
        $display("    k |      che do 0     |      che do 1");
        for (k = 2; k <= 4; k = k + 1) begin
            clear_cnt;
            for (n = 0; n < 5000; n = n + 1) begin
                d = $random(seed);
                m = 68'd0;
                i = 0;
                while (i < k) begin
                    pos = {$random(seed)} % 68;
                    if (m[pos] == 1'b0) begin
                        m[pos] = 1'b1;
                        i = i + 1;
                    end
                end
                apply(d, m);
                tally(d);
            end
            $display("    %0d | %5d %5d %5d | %5d %5d %5d", k,
                     fix[0], det[0], sdc[0], fix[1], det[1], sdc[1]);
        end

        $display("6. Cum loi lien tiep L = 9..16 bit, moi vi tri x 8 du lieu (so lan FIX / DET / SDC)");
        $display("    L |      che do 0     |      che do 1");
        for (L = 9; L <= 16; L = L + 1) begin
            clear_cnt;
            for (pos = 0; pos <= 68 - L; pos = pos + 1)
                for (n = 0; n < 8; n = n + 1) begin
                    d = $random(seed);
                    m = ((68'd1 << L) - 68'd1) << pos;
                    apply(d, m);
                    tally(d);
                end
            $display("   %2d | %5d %5d %5d | %5d %5d %5d", L,
                     fix[0], det[0], sdc[0], fix[1], det[1], sdc[1]);
            if (det[0] != 0) begin
                errors = errors + 1;
                $display("LOI: che do 0 co DET voi cum loi %0d bit", L);
            end
        end

        if (errors == 0) $display("tb_dmc_decoder: PASS");
        else             $display("tb_dmc_decoder: FAIL: %0d loi", errors);
        $finish;
    end

endmodule
