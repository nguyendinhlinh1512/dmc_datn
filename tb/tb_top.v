`timescale 1ns/1ps

module tb_top;

    parameter ECC_TYPE     = 0;
    parameter LOCATOR_MODE = 1;
    parameter TRIALS       = 200;
    parameter L_MAX        = 16;

    localparam NMAN = 3;
    localparam BIT  = 234;
    localparam LO   = (L_MAX > 9) ? 1 : 0;

    localparam [7:0] MCH = (ECC_TYPE == 1) ? "H" : (ECC_TYPE == 2) ? "N" : (8'h30 + LOCATOR_MODE);

    reg        clk, btn_s1, btn_s2;
    wire       tx_line;
    wire [5:0] led;

    initial clk = 1'b0;
    always #18.5 clk = ~clk;

    top #(
        .ECC_TYPE     (ECC_TYPE),
        .LOCATOR_MODE (LOCATOR_MODE),
        .REPORT_EN    (1),
        .TRIALS       (TRIALS),
        .L_MAX        (L_MAX),
        .DEB_CYCLES   (8)
    ) dut (
        .clk_27m (clk),
        .btn_s1  (btn_s1),
        .btn_s2  (btn_s2),
        .uart_tx (tx_line),
        .led     (led)
    );

    integer errors, nline, nauto, len, i, k, j;
    integer vL, vF, vD, vS, ilen, hv;
    reg     seen_sdc;
    reg [7:0] line [0:63];
    reg [7:0] rxb;
    reg       w_eq_o, i_eq_l, in_manual;

    function integer dec4;
        input integer p;
        begin
            dec4 = (line[p] - 48) * 1000 + (line[p + 1] - 48) * 100 +
                   (line[p + 2] - 48) * 10 + (line[p + 3] - 48);
        end
    endfunction

    task fail;
        input [8*48:1] msg;
        begin
            errors = errors + 1;
            $display("LOI: %0s", msg);
        end
    endtask

    task process_line;
        begin
            $write("    | ");
            for (i = 0; i < len; i = i + 1) $write("%c", line[i]);
            $write("\n");

            if (line[0] == "W" && line[1] == ":") begin
                if (len != 32) fail("dong W: sai do dai");
                w_eq_o = 1'b1;
                for (i = 0; i < 8; i = i + 1)
                    if (line[2 + i] != line[24 + i]) w_eq_o = 1'b0;
            end else if (line[0] == "I" && line[1] == ":") begin
                if (len != 39) fail("dong I: sai do dai");
                i_eq_l = 1'b1;
                for (i = 0; i < 17; i = i + 1)
                    if (line[2 + i] != line[22 + i]) i_eq_l = 1'b0;
                ilen = 0;
                for (i = 0; i < 17; i = i + 1) begin
                    hv = (line[2 + i] >= "A") ? line[2 + i] - 55 : line[2 + i] - 48;
                    ilen = ilen + hv[0] + hv[1] + hv[2] + hv[3];
                end
            end else if (line[0] == "E" && line[1] == ":") begin
                if (len != 34) fail("dong E: sai do dai");
                if (line[14] != MCH) fail("dong E: sai ky tu cau hinh sau M:");
                if (line[10] == "1") begin
                    if (line[31] != "D" || line[32] != "E" || line[33] != "T") fail("B = 1 nhung khong bao DET");
                end else if (w_eq_o) begin
                    if (line[31] != "F" || line[32] != "I" || line[33] != "X") fail("O = W nhung khong bao FIX");
                    if (ECC_TYPE == 0 && !i_eq_l) fail("FIX nhung vi tri loi L khac mat na I");
                end else begin
                    if (line[31] != "S" || line[32] != "D" || line[33] != "C") fail("O khac W nhung khong bao SDC");
                    if (ECC_TYPE == 0 && LOCATOR_MODE >= 1 && ilen <= 8) fail("che do 1 khong duoc co SDC voi cum loi");
                end
            end else if (line[0] == "A" && line[1] == "U") begin
                if (len != 17) fail("dong AUTO: sai do dai");
                if (line[7] != MCH) fail("dong AUTO: sai ky tu cau hinh sau M:");
                if (dec4(13) != TRIALS) fail("dong AUTO: sai so lan thu");
            end else if (line[0] == "L" && line[1] == ":") begin
                if (len != 24 + LO) fail("dong L: sai do dai");
                nauto = nauto + 1;
                vL = LO ? (line[2] - 48) * 10 + (line[3] - 48) : line[2] - 48;
                vF = dec4(6 + LO);  vD = dec4(13 + LO);  vS = dec4(20 + LO);
                if (vS != 0) seen_sdc = 1'b1;
                if (vL != nauto) fail("dong L: sai thu tu do dai cum loi");
                if (vF + vD + vS != TRIALS) fail("F + D + S khac TRIALS");
                if (ECC_TYPE == 0) begin
                    if (vL <= 5 && vF != TRIALS) fail("DMC khong sua het cum loi <= 5 bit");
                    if (LOCATOR_MODE >= 1 && vL <= 8 && vS != 0) fail("che do 1 co SDC");
                    if (LOCATOR_MODE == 0 && vD != 0) fail("che do 0 co DET");
                end
                if (ECC_TYPE == 1) begin
                    if (vL == 1 && vF != TRIALS) fail("Hamming khong sua het loi 1 bit");
                    if (vL == 2 && vD != TRIALS) fail("Hamming khong phat hien het loi 2 bit");
                end
                if (ECC_TYPE == 2 && vS != TRIALS) fail("khong ma hoa: phai toan SDC");
            end else if (line[0] == "-") begin
                if (len != 14) fail("dong phan cach: sai do dai");
            end else
                fail("dong khong nhan dang duoc");
        end
    endtask

    initial begin
        len = 0;  nline = 0;  nauto = 0;
        forever begin
            @(negedge tx_line);
            repeat (BIT + BIT / 2) @(posedge clk);
            for (k = 0; k < 8; k = k + 1) begin
                rxb[k] = tx_line;
                repeat (BIT) @(posedge clk);
            end
            if (tx_line !== 1'b1) fail("UART: sai bit stop");
            if (rxb == 8'h0A) begin
                process_line;
                len   = 0;
                nline = nline + 1;
            end else if (rxb != 8'h0D) begin
                if (len < 64) begin
                    line[len] = rxb;
                    len = len + 1;
                end
            end
        end
    end

    task press_s1;
        begin
            @(negedge clk);  btn_s1 = 1'b0;
            repeat (40) @(negedge clk);
            btn_s1 = 1'b1;
        end
    endtask

    task press_s2;
        begin
            @(negedge clk);  btn_s2 = 1'b0;
            repeat (40) @(negedge clk);
            btn_s2 = 1'b1;
        end
    endtask

    initial begin
`ifdef DUMP
        $dumpfile("tb_top.vcd");
        $dumpvars(0, tb_top);
`endif
        errors = 0;  w_eq_o = 1'b0;  i_eq_l = 1'b0;  seen_sdc = 1'b0;  ilen = 0;
        btn_s1 = 1'b1;  btn_s2 = 1'b1;
        $display("tb_top: ECC_TYPE = %0d, LOCATOR_MODE = %0d, TRIALS = %0d, L_MAX = %0d", ECC_TYPE, LOCATOR_MODE, TRIALS, L_MAX);
        repeat (100) @(posedge clk);

        for (j = 1; j <= NMAN; j = j + 1) begin
            $display("  Nhan S1 lan %0d", j);
            press_s1;
            wait (nline == 4 * j);
            repeat (50) @(posedge clk);
        end
        if (led[0] !== 1'b1) fail("LED 0 phai tat khi he thong ranh");

        $display("  Nhan S2");
        press_s2;
        wait (nline == 4 * NMAN + 2 + L_MAX);
        repeat (50) @(posedge clk);
        if (nauto != L_MAX) fail("khong du L_MAX dong ket qua tu dong");
        if (led[1:0] !== 2'b11) fail("LED 0, 1 phai tat sau khi chay xong");

        if (seen_sdc) begin
            if (led[5] !== 1'b0) fail("LED 5 khong sang du co SDC");
        end else begin
            if (led[5] !== 1'b1) fail("LED 5 sang du khong co SDC");
        end

        if (errors == 0) $display("tb_top (ECC_TYPE=%0d, LOCATOR_MODE=%0d): PASS", ECC_TYPE, LOCATOR_MODE);
        else             $display("tb_top (ECC_TYPE=%0d, LOCATOR_MODE=%0d): FAIL: %0d loi",
                                  ECC_TYPE, LOCATOR_MODE, errors);
        $finish;
    end

    initial begin
        #400_000_000;
        errors = errors + 1;
        $display("tb_top: FAIL: het thoi gian (UART khong du dong, da thu %0d dong)", nline);
        $finish;
    end

endmodule
