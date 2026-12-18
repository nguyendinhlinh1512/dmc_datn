`timescale 1ns/1ps

module tb_dmc_mem_ctrl;

    parameter ECC_TYPE     = 0;
    parameter LOCATOR_MODE = 1;
    parameter TRIALS       = 1000;
    parameter L_MAX        = 8;

    localparam FP = 1;

    localparam CW      = (ECC_TYPE == 0) ? 68 : (ECC_TYPE == 1) ? 39 : 32;
    localparam HAS_ECC = (ECC_TYPE != 2);
    localparam HAS_UNC = (ECC_TYPE == 1) || (ECC_TYPE == 0 && LOCATOR_MODE >= 1);

    localparam [67:0] UNC_MASK = (ECC_TYPE == 1) ? 68'h3 : (68'h3F << 27);

    localparam [31:0] A_STATUS = 32'h1000, A_CTRL = 32'h1004, A_LOC0 = 32'h1008,
                      A_LOC1   = 32'h100C, A_LOC2 = 32'h1010, A_RAW  = 32'h1014,
                      A_INJD   = 32'h1018, A_INJH = 32'h101C, A_INJV = 32'h1020,
                      A_INJGO  = 32'h1024;

    reg         clk, rst_n;
    reg  [31:0] HADDR, HWDATA;
    reg         HWRITE;
    reg  [1:0]  HTRANS;
    reg  [2:0]  HSIZE;
    wire [31:0] HRDATA;
    wire        HREADYOUT, HRESP;
    wire        HREADY = HREADYOUT;
    wire        dbg_error, dbg_uncorr;

    initial clk = 1'b0;
    always #5 clk = ~clk;

    dmc_mem_ctrl #(
        .ECC_TYPE     (ECC_TYPE),
        .LOCATOR_MODE (LOCATOR_MODE),
        .REPORT_EN    (1)
    ) dut (
        .HCLK       (clk),
        .HRESETn    (rst_n),
        .HSEL       (1'b1),
        .HADDR      (HADDR),
        .HWRITE     (HWRITE),
        .HTRANS     (HTRANS),
        .HSIZE      (HSIZE),
        .HWDATA     (HWDATA),
        .HREADY     (HREADY),
        .HRDATA     (HRDATA),
        .HREADYOUT  (HREADYOUT),
        .HRESP      (HRESP),
        .dbg_error  (dbg_error),
        .dbg_uncorr (dbg_uncorr)
    );

    integer errors, shown;
    integer ncyc;
    integer resp_cyc;
    reg [31:0] rdata;
    reg        rerr;

    task ahb;
        input        wr;
        input [31:0] addr;
        input [31:0] wdata;
        input [2:0]  size;
        reg          prev_ew;
        begin
            @(negedge clk);
            HADDR = addr;  HWRITE = wr;  HTRANS = 2'b10;  HSIZE = size;
            @(negedge clk);
            HTRANS = 2'b00;  HSIZE = 3'b010;  HWDATA = wdata;
            #1;
            ncyc = 1;  resp_cyc = 0;  prev_ew = 1'b0;
            while (HREADY !== 1'b1) begin
                if (HRESP === 1'b1) begin
                    resp_cyc = resp_cyc + 1;
                    prev_ew  = 1'b1;
                end else
                    prev_ew  = 1'b0;
                if (ncyc >= 8) begin
                    errors = errors + 1;
                    $display("LOI: bus treo (HREADY = %b sau %0d chu ky), dia chi %h", HREADY, ncyc, addr);
                    $display("tb_dmc_mem_ctrl: FAIL");
                    $finish;
                end
                @(negedge clk);
                #1;
                ncyc = ncyc + 1;
            end
            rdata = HRDATA;
            rerr  = HRESP;
            if (HRESP === 1'b1) begin
                resp_cyc = resp_cyc + 1;
                if (!(prev_ew && resp_cyc == 2)) begin
                    errors = errors + 1;
                    $display("LOI giao thuc: ERROR khong dung dang 2 chu ky (dia chi %h)", addr);
                end
            end else if (resp_cyc != 0) begin
                errors = errors + 1;
                $display("LOI giao thuc: HRESP = 1 roi ve 0 trong cung giao dich (dia chi %h)", addr);
            end
        end
    endtask

    task wr32;
        input [31:0] a;
        input [31:0] d;
        begin
            ahb(1'b1, a, d, 3'b010);
        end
    endtask

    task rd32;
        input [31:0] a;
        begin
            ahb(1'b0, a, 32'd0, 3'b010);
        end
    endtask

    task wr_ram;
        input [8:0]  wa;
        input [31:0] d;
        begin
            wr32({21'd0, wa, 2'b00}, d);
        end
    endtask

    task rd_ram;
        input [8:0] wa;
        begin
            rd32({21'd0, wa, 2'b00});
        end
    endtask

    task inject;
        input [8:0]  wa;
        input [67:0] m;
        begin
            wr32(A_INJD,  m[31:0]);
            wr32(A_INJH,  {12'd0, m[51:32]});
            wr32(A_INJV,  {16'd0, m[67:52]});
            wr32(A_INJGO, {23'd0, wa});
            if (ncyc != 2) begin
                errors = errors + 1;
                $display("LOI: INJ_GO mat %0d chu ky (mong 2)", ncyc);
            end
        end
    endtask

    task check;
        input [31:0]    got;
        input [31:0]    exp;
        input [8*48:1]  name;
        begin
            if (got !== exp) begin
                errors = errors + 1;
                if (shown < 40) begin
                    shown = shown + 1;
                    $display("LOI: %0s = %h (mong %h)", name, got, exp);
                end
            end
        end
    endtask

    function integer classify;
        input [31:0] d;
        input [31:0] r;
        input        e;
        begin
            if (e)             classify = 1;
            else if (r === d)  classify = 0;
            else               classify = 2;
        end
    endfunction

    integer i, k, L, c, n, fix, det, sdc, seed, e0, fd;
    reg [31:0] d, d2, st, l0, l1, l2;
    reg [8:0]  a, b;
    reg [67:0] m;

    initial begin
`ifdef DUMP
        $dumpfile("tb_dmc_mem_ctrl.vcd");
        $dumpvars(0, tb_dmc_mem_ctrl);
`endif
        errors = 0;  shown = 0;  seed = 12345;
        rst_n = 1'b0;
        HADDR = 32'd0;  HWDATA = 32'd0;  HWRITE = 1'b0;  HTRANS = 2'b00;  HSIZE = 3'b010;
        repeat (3) @(negedge clk);
        rst_n = 1'b1;
        $display("tb_dmc_mem_ctrl: ECC_TYPE = %0d, LOCATOR_MODE = %0d, tu ma %0d bit",
                 ECC_TYPE, LOCATOR_MODE, CW);

        rd32(A_CTRL);    check(rdata, 32'h3, "CTRL sau reset");
        check(ncyc, 1, "so chu ky doc thanh ghi");
        rd32(A_STATUS);  check(rdata, 32'h0, "STATUS sau reset");
        $display(" 1. gia tri sau reset: xong (%0d loi)", errors);

        for (i = 0; i < 64; i = i + 1) begin
            d = $random(seed);
            a = (i == 0) ? 9'd0 : (i == 1) ? 9'd511 : $random(seed);
            wr_ram(a, d);  check(ncyc, 1, "so chu ky ghi RAM");
            rd_ram(a);     check(rdata, d, "du lieu doc lai");
            check(ncyc, 2, "so chu ky doc RAM");
            check(rerr, 0, "HRESP khi doc khong loi");
        end
        rd32(A_STATUS);  check(rdata[3:0], 4'h0, "STATUS[3:0] khi khong loi");
        $display(" 2. ghi / doc khong loi: xong (%0d loi)", errors);

        wr32(A_INJD, 32'hA5A55A5A);  check(ncyc, 1, "so chu ky ghi thanh ghi");
        wr32(A_INJH, 32'hFFFFFFFF);
        wr32(A_INJV, 32'hFFFFFFFF);
        rd32(A_INJD);  check(rdata, 32'hA5A55A5A, "INJ_D");
        rd32(A_INJH);  check(rdata, 32'h000FFFFF, "INJ_H (20 bit)");
        rd32(A_INJV);  check(rdata, 32'h0000FFFF, "INJ_V (16 bit)");
        $display(" 3. thanh ghi tiem loi: xong (%0d loi)", errors);

        for (k = 0; k < CW; k = k + 1) begin
            d = $random(seed);
            a = $random(seed);
            m = 68'd1 << k;
            wr_ram(a, d);
            inject(a, m);
            if (k == 0) begin
                $display("    (dang song: doc co loi 1 bit va ghi lai, tu t = %0d ns, tu nho %0d)", $time, a);
                if ($test$plusargs("FIGTIME")) begin
                    fd = $fopen("fig_t35.txt", "w");  $fdisplay(fd, "%0d", $time);  $fclose(fd);
                end
            end
            rd_ram(a);
            if (HAS_ECC) begin
                check(rdata, d, "du lieu sau khi sua loi 1 bit");
                check(rerr, 0, "HRESP voi loi 1 bit");
                check(ncyc, 3 + FP, "so chu ky doc co ghi lai");
                rd32(A_STATUS);  st = rdata;
                rd32(A_LOC0);    l0 = rdata;
                rd32(A_LOC1);    l1 = rdata;
                rd32(A_LOC2);    l2 = rdata;
                check(st[4:2], 3'b101, "STATUS[4:2] (hop le, uncorr, error)");
                check(l0, m[31:0], "LOC0");
                check(l1, m[63:32], "LOC1");
                check(l2[3:0], m[67:64], "LOC2[3:0]");
                check(l2[14:8], 1, "so bit loi");
                check(l2[22:16], k, "vi tri bit loi dau tien");
                rd32(A_RAW);     check(rdata, d ^ m[31:0], "LASTRAW");
                rd_ram(a);
                check(rdata, d, "du lieu lan doc thu hai");
                check(ncyc, 2, "so chu ky lan doc thu hai");
                rd32(A_STATUS);  check(rdata[2], 0, "STATUS[2] sau khi ghi lai");
            end else begin
                check(rdata, d ^ m[31:0], "du lieu khi khong ma hoa");
                check(ncyc, 2, "so chu ky doc khi khong ma hoa");
            end
        end
        $display(" 4. loi 1 bit o %0d vi tri: xong (%0d loi)", CW, errors);

        if (HAS_ECC) begin
            wr32(A_CTRL, 32'h2);
            rd32(A_CTRL);  check(rdata, 32'h2, "CTRL = 2");
            d = 32'hC0FFEE11;  a = 9'd100;
            wr_ram(a, d);
            inject(a, 68'd1 << 5);
            rd_ram(a);  check(rdata, d, "sua loi khi tat ghi lai");
            check(ncyc, 2 + FP, "so chu ky khi tat ghi lai");
            rd_ram(a);  check(rdata, d, "doc lan hai khi tat ghi lai");
            rd32(A_STATUS);  check(rdata[2], 1, "loi van con trong RAM");
            wr32(A_CTRL, 32'h3);
            rd_ram(a);  check(ncyc, 3 + FP, "ghi lai sau khi bat");
            rd_ram(a);  check(ncyc, 2, "da sach sau khi ghi lai");
            rd32(A_STATUS);  check(rdata[2], 0, "STATUS[2] da sach");
        end
        $display(" 5. tat / bat ghi lai: xong (%0d loi)", errors);

        if (ECC_TYPE == 0) begin

            wr_ram(9'd4, 32'h1234ABCD);
            inject(9'd4, 68'h0_0000_0000_0100_0001);
            rd_ram(9'd4);
            $display("    Vi du 1: doc %h, HRESP = %b, %0d chu ky", rdata, rerr, ncyc);
            check(rerr, 0, "vi du 1: HRESP");
            if (LOCATOR_MODE == 0) check(rdata, 32'h1235AACD, "vi du 1, che do 0 (sua sai)");
            else                   check(rdata, 32'h1234ABCD, "vi du 1, che do 1 (sua dung)");

            wr_ram(9'd8, 32'h1234A9C6);
            inject(9'd8, 68'h0_0000_0000_0000_0F0F);
            rd_ram(9'd8);
            $display("    Vi du 2: doc %h, HRESP = %b, %0d chu ky", rdata, rerr, ncyc);
            if (LOCATOR_MODE >= 1) begin
                check(rerr, 1, "vi du 2, che do 1: ERROR");
                check(ncyc, 3 + FP, "vi du 2, che do 1: so chu ky");
                rd32(A_STATUS);  check(rdata[4:2], 3'b011, "vi du 2: STATUS[4:2]");

                wr32(A_CTRL, 32'h1);
                rd_ram(9'd8);
                check(rerr, 0, "vi du 2: OKAY khi tat phan hoi ERROR");
                check(rdata, 32'h1234A6C9, "vi du 2: du lieu tho");
                check(ncyc, 2 + FP, "vi du 2: so chu ky khi tat phan hoi ERROR");
                rd32(A_STATUS);  check(rdata[3], 1, "vi du 2: STATUS[3]");
                wr32(A_CTRL, 32'h3);
            end else begin
                check(rerr, 0, "vi du 2, che do 0: OKAY (bo lot)");
                check(rdata, 32'h1234A6C9, "vi du 2, che do 0: du lieu sai");
            end
        end
        $display(" 6. hai vi du muc 2.4.6: xong (%0d loi)", errors);

        wr_ram(9'd0, 32'h600DDA7A);
        wr_ram(9'd511, 32'h0BADF00D);
        wr32(32'h0000_0800, 32'hFFFFFFFF);
        check(rerr, 1, "ghi 0x0800: ERROR");  check(ncyc, 2, "ghi 0x0800: so chu ky");
        wr32(32'h0000_0FFC, 32'hFFFFFFFF);  check(rerr, 1, "ghi 0x0FFC: ERROR");
        rd32(32'h0000_1028);                check(rerr, 1, "doc 0x1028: ERROR");
        rd32(32'h0000_2000);                check(rerr, 1, "doc 0x2000: ERROR");
        rd32(32'h8000_0000);                check(rerr, 1, "doc 0x80000000: ERROR");
        rd32(32'h0000_0002);                check(rerr, 1, "dia chi lech: ERROR");
        ahb(1'b0, 32'h0, 32'd0, 3'b000);    check(rerr, 1, "HSIZE = byte: ERROR");
        ahb(1'b1, 32'h0, 32'hFFFFFFFF, 3'b001);  check(rerr, 1, "HSIZE = halfword: ERROR");
        check(ncyc, 2, "truy nhap sai: so chu ky");
        rd_ram(9'd0);    check(rdata, 32'h600DDA7A, "RAM[0] khong bi ghi de");  check(rerr, 0, "doc 0x0000: OKAY");
        rd_ram(9'd511);  check(rdata, 32'h0BADF00D, "RAM[511]");               check(rerr, 0, "doc 0x07FC: OKAY");
        rd32(A_INJGO);   check(rerr, 0, "doc 0x1024: OKAY");
        $display(" 7. truy nhap sai: xong (%0d loi)", errors);

        wr32(A_STATUS, 32'd0);
        rd32(A_STATUS);
        check(rdata[1:0], 2'b00, "co giu sau khi xoa");
        check(rdata[23:8], 16'd0, "bo dem sau khi xoa");
        if (HAS_ECC) begin
            for (i = 0; i < 3; i = i + 1) begin
                a = 9'd200 + i;
                wr_ram(a, 32'h11111111 * (i + 1));
                inject(a, 68'd1 << (7 * i));
                rd_ram(a);
            end
            rd32(A_STATUS);
            check(rdata[15:8], 3, "so lan sua");
            check(rdata[23:16], 0, "so lan khong sua duoc");
            check(rdata[1:0], 2'b01, "co giu sau 3 lan sua");
        end
        if (HAS_UNC) begin
            wr_ram(9'd210, 32'h55AA33CC);
            inject(9'd210, UNC_MASK);
            rd_ram(9'd210);
            check(rerr, 1, "loi khong sua duoc: ERROR");
            check(ncyc, 3 + FP, "loi khong sua duoc: so chu ky");
            rd32(A_STATUS);
            check(rdata[23:16], 1, "so lan khong sua duoc");
            check(rdata[4:0], 5'b01111, "STATUS[4:0] sau loi khong sua duoc");
        end
        $display(" 8. bo dem va co giu: xong (%0d loi)", errors);

        a = 9'd300;  b = 9'd301;  d = 32'hD1D1D1D1;  d2 = 32'hB2B2B2B2;
        wr_ram(b, d2);
        if (HAS_UNC) inject(b, UNC_MASK);
        e0 = errors;
        $display("    (dang song: chuoi truy nhap noi tiep, tu t = %0d ns, HADDR = 4B0 va 4B4)", $time);
        if ($test$plusargs("FIGTIME")) begin
            fd = $fopen("fig_t36.txt", "w");  $fdisplay(fd, "%0d", $time);  $fclose(fd);
        end
        @(negedge clk);
        HADDR = {21'd0, a, 2'b00};  HWRITE = 1'b1;  HTRANS = 2'b10;
        @(negedge clk);
        HWDATA = d;
        HADDR = {21'd0, a, 2'b00};  HWRITE = 1'b0;  HTRANS = 2'b10;
        #1;  check(HREADY, 1, "T1: HREADY (ghi 1 chu ky)");
        @(negedge clk);
        HADDR = {21'd0, b, 2'b00};  HWRITE = 1'b0;  HTRANS = 2'b10;
        #1;  check(HREADY, 0, "T2: HREADY");  check(HRESP, 0, "T2: HRESP");
        @(negedge clk);
        #1;  check(HREADY, 1, "T3: HREADY");  check(HRDATA, d, "T3: HRDATA = D1");
        @(negedge clk);
        HTRANS = 2'b00;
        #1;  check(HREADY, 0, "T4: HREADY");
        @(negedge clk);
        #1;
        if (HAS_UNC) begin
            check(HREADY, 0, "T5: HREADY");  check(HRESP, 0, "T5: HRESP");
            @(negedge clk);
            #1;  check(HREADY, 0, "T6: HREADY");  check(HRESP, 1, "T6: HRESP");
            @(negedge clk);
            #1;  check(HREADY, 1, "T7: HREADY");  check(HRESP, 1, "T7: HRESP");
        end else begin
            check(HREADY, 1, "T5: HREADY");  check(HRESP, 0, "T5: HRESP");
            check(HRDATA, d2, "T5: HRDATA = D2");
        end
        @(negedge clk);
        #1;  check(HREADY, 1, "sau chuoi: HREADY");  check(HRESP, 0, "sau chuoi: HRESP");
        rd_ram(a);  check(rdata, d, "A sau chuoi truy nhap");
        $display(" 9. chuoi truy nhap noi tiep: xong (%0d loi moi)", errors - e0);

        $display("10. Cum loi lien tiep L bit, %0d lan thu moi L (so lan FIX / DET / SDC)", TRIALS);
        for (L = 1; L <= L_MAX; L = L + 1) begin
            fix = 0;  det = 0;  sdc = 0;
            for (i = 0; i < TRIALS; i = i + 1) begin
                d = $random(seed);
                a = $random(seed);
                k = {$random(seed)} % (CW - L + 1);
                m = ((68'd1 << L) - 68'd1) << k;
                wr_ram(a, d);
                inject(a, m);
                rd_ram(a);
                c = classify(d, rdata, rerr);
                if (c == 0)      fix = fix + 1;
                else if (c == 1) det = det + 1;
                else             sdc = sdc + 1;
            end
            $display("    L = %0d : FIX %5d  DET %5d  SDC %5d", L, fix, det, sdc);
            if (ECC_TYPE == 0) begin
                if (L <= 5 && fix != TRIALS) begin
                    errors = errors + 1;
                    $display("LOI: DMC khong sua het cum loi %0d bit", L);
                end
                if (LOCATOR_MODE >= 1 && L <= 8 && sdc != 0) begin
                    errors = errors + 1;
                    $display("LOI: che do %0d co SDC voi cum loi %0d bit", LOCATOR_MODE, L);
                end
                if (LOCATOR_MODE == 0 && det != 0) begin
                    errors = errors + 1;
                    $display("LOI: che do 0 khong the co DET");
                end
            end
            if (ECC_TYPE == 1) begin
                if (L == 1 && fix != TRIALS) errors = errors + 1;
                if (L == 2 && det != TRIALS) errors = errors + 1;
            end
            if (ECC_TYPE == 2 && sdc != TRIALS) errors = errors + 1;
        end

        if (errors == 0) $display("tb_dmc_mem_ctrl (ECC_TYPE=%0d, LOCATOR_MODE=%0d): PASS",
                                  ECC_TYPE, LOCATOR_MODE);
        else             $display("tb_dmc_mem_ctrl (ECC_TYPE=%0d, LOCATOR_MODE=%0d): FAIL: %0d loi",
                                  ECC_TYPE, LOCATOR_MODE, errors);
        $finish;
    end

endmodule
