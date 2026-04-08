module vector_adder_and_subtractor (
    input  [31:0] A_i,
    input  [31:0] B_i,
    input         mode_i,        // 0 = soma, 1 = subtração
    input  [1:0]  vecSize_i,     // 00=4, 01=8, 10=16, 11=32
    output [31:0] S_o
);

    // Sinais internos
    wire [31:0] b_modified;
    wire [31:0] p_bit;
    wire [31:0] g_bit;
    wire [7:0]  p_group;
    wire [7:0]  g_group;
    reg  [7:0]  c_group_in;
    reg  [7:0]  c;
    wire [31:0] c_bit_in;   

    // PASSO 1
    assign b_modified = B_i ^ {32{mode_i}};

    // PASSO 2
    assign p_bit = A_i ^ b_modified;
    assign g_bit = A_i & b_modified;

    // PASSO 3: lógica por grupo (generate)
    genvar i;
    generate
        for (i = 0; i < 8; i = i + 1) begin : G_GROUP_LOGIC
            localparam integer slice = i * 4;

            assign p_group[i] =
                p_bit[slice+3] & p_bit[slice+2] &
                p_bit[slice+1] & p_bit[slice];

            assign g_group[i] =
                g_bit[slice+3] |
                (p_bit[slice+3] & g_bit[slice+2]) |
                (p_bit[slice+3] & p_bit[slice+2] & g_bit[slice+1]) |
                (p_bit[slice+3] & p_bit[slice+2] & p_bit[slice+1] & g_bit[slice]);
        end
    endgenerate

    // PASSO 4: lógica de carry entre grupos
    always @(*) begin

        // pré-cálculo
        c[0] = g_group[0] | (p_group[0] & mode_i);
        c[1] = g_group[1] | (p_group[1] & g_group[0]) | (p_group[1] & p_group[0] & mode_i);
        c[2] = g_group[2] | (p_group[2] & g_group[1]) | (p_group[2] & p_group[1] & g_group[0]) | (p_group[2] & p_group[1] & p_group[0] & mode_i);
        c[3] = g_group[3] | (p_group[3] & g_group[2]) | (p_group[3] & p_group[2] & g_group[1]) | (p_group[3] & p_group[2] & p_group[1] & g_group[0]) | (p_group[3] & p_group[2] & p_group[1] & p_group[0] & mode_i);

        c[4] = g_group[4] | (p_group[4] & c[3]);
        c[5] = g_group[5] | (p_group[5] & g_group[4]) | (p_group[5] & p_group[4] & c[3]);
        c[6] = g_group[6] | (p_group[6] & g_group[5]) | (p_group[6] & p_group[5] & g_group[4]) | (p_group[6] & p_group[5] & p_group[4] & c[3]);
        c[7] = g_group[7] | (p_group[7] & g_group[6]) | (p_group[7] & p_group[6] & g_group[5]) | (p_group[7] & p_group[6] & p_group[5] & g_group[4]) | (p_group[7] & p_group[6] & p_group[5] & p_group[4] & c[3]);

        c_group_in[0] = mode_i;

        case (vecSize_i)
            2'b11: begin
                c_group_in[1] = c[0];
                c_group_in[2] = c[1];
                c_group_in[3] = c[2];
                c_group_in[4] = c[3];
                c_group_in[5] = c[4];
                c_group_in[6] = c[5];
                c_group_in[7] = c[6];
            end

            2'b10: begin
                c_group_in[1] = c[0];
                c_group_in[2] = c[1];
                c_group_in[3] = c[2];
                c_group_in[4] = mode_i;
                c_group_in[5] = g_group[4] | (p_group[4] & mode_i);
                c_group_in[6] = g_group[5] | (p_group[5] & g_group[4]) | (p_group[5] & p_group[4] & mode_i);
                c_group_in[7] = g_group[6] | (p_group[6] & g_group[5]) | (p_group[6] & p_group[5] & g_group[4]) | (p_group[6] & p_group[5] & p_group[4] & mode_i);
            end

            2'b01: begin
                c_group_in[1] = c[0];
                c_group_in[2] = mode_i;
                c_group_in[3] = g_group[2] | (p_group[2] & mode_i);
                c_group_in[4] = mode_i;
                c_group_in[5] = g_group[4] | (p_group[4] & mode_i);
                c_group_in[6] = mode_i;
                c_group_in[7] = g_group[6] | (p_group[6] & mode_i);
            end

            2'b00: begin
                c_group_in = {8{mode_i}};
            end

            default: c_group_in = 8'bxxxxxxxx;
        endcase
    end

    // PASSO 5: carry dentro do grupo
    generate
        for (i = 0; i < 8; i = i + 1) begin : G_BIT_CARRIES
            localparam integer slice = i * 4;

            assign c_bit_in[slice] = c_group_in[i];

            assign c_bit_in[slice+1] =
                g_bit[slice] |
                (p_bit[slice] & c_group_in[i]);

            assign c_bit_in[slice+2] =
                g_bit[slice+1] |
                (p_bit[slice+1] & g_bit[slice]) |
                (p_bit[slice+1] & p_bit[slice] & c_group_in[i]);

            assign c_bit_in[slice+3] =
                g_bit[slice+2] |
                (p_bit[slice+2] & g_bit[slice+1]) |
                (p_bit[slice+2] & p_bit[slice+1] & g_bit[slice]) |
                (p_bit[slice+2] & p_bit[slice+1] & p_bit[slice] & c_group_in[i]);
        end
    endgenerate

    // PASSO 6
    assign S_o = p_bit ^ c_bit_in;

endmodule