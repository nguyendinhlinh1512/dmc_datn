`timescale 1ns/1ps

module dmc_encoder (
    input  wire [31:0] d_wr,
    input  wire [31:0] d_rd,
    input  wire        en,
    output wire [19:0] h_out,
    output wire [15:0] v_out
);

    wire [31:0] d = en ? d_rd : d_wr;

    assign h_out[4:0]   = {1'b0, d[3:0]}   + {1'b0, d[11:8]};
    assign h_out[9:5]   = {1'b0, d[7:4]}   + {1'b0, d[15:12]};
    assign h_out[14:10] = {1'b0, d[19:16]} + {1'b0, d[27:24]};
    assign h_out[19:15] = {1'b0, d[23:20]} + {1'b0, d[31:28]};

    assign v_out = d[15:0] ^ d[31:16];

endmodule
