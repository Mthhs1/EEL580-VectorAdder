module vector_adder_and_subtractor (
    input  [31:0] A_i,
    input  [31:0] B_i,
    input         mode_i,        // 0 = soma, 1 = subtração
    input  [1:0]  vecSize_i,     // 00=4, 01=8, 10=16, 11=32
    output [31:0] S_o
);

    // Sinais internos da lógica carry-lookahead hierárquica.
    wire [31:0] b_modified;
    wire [31:0] p_bit;
    wire [31:0] g_bit;
    wire [7:0]  p_group;
    wire [7:0]  g_group;
    reg  [7:0]  c_group_in;
    reg  [7:0]  c;
    wire [31:0] c_bit_in;   

    // PASSO 1: prepara B para soma/subtração.
    // Se mode_i=0, B permanece inalterado e o circuito soma A+B.
    // Se mode_i=1, B é invertido bit a bit para implementar A + (~B) + 1.
    assign b_modified = B_i ^ {32{mode_i}};

    // PASSO 2: gera os sinais básicos de propagate e generate por bit.
    // p_bit indica se o carry de entrada se propaga naquele bit.
    // g_bit indica se aquele bit gera carry independentemente da entrada.
    assign p_bit = A_i ^ b_modified;
    assign g_bit = A_i & b_modified;

    // PASSO 3: agrupa os 32 bits em 8 blocos de 4 bits.
    // Para cada bloco, p_group resume a propagação total do grupo
    // e g_group resume a geração de carry do grupo inteiro.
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

    // PASSO 4: calcula os carries de entrada de cada bloco de 4 bits.
    // O sinal c[k] representa o carry de saída acumulado até o grupo k.
    // Depois, vecSize_i decide onde a cadeia de carry continua ou reinicia:
    // 32 bits -> uma cadeia única; 16 bits -> reinicia no grupo 4;
    // 8 bits -> reinicia a cada 2 grupos; 4 bits -> reinicia em todo grupo.
    always @(*) begin

        // Pré-cálculo dos carries entre grupos assumindo encadeamento máximo.
        c[0] = g_group[0] | (p_group[0] & mode_i);
        c[1] = g_group[1] | (p_group[1] & g_group[0]) | (p_group[1] & p_group[0] & mode_i);
        c[2] = g_group[2] | (p_group[2] & g_group[1]) | (p_group[2] & p_group[1] & g_group[0]) | (p_group[2] & p_group[1] & p_group[0] & mode_i);
        c[3] = g_group[3] | (p_group[3] & g_group[2]) | (p_group[3] & p_group[2] & g_group[1]) | (p_group[3] & p_group[2] & p_group[1] & g_group[0]) | (p_group[3] & p_group[2] & p_group[1] & p_group[0] & mode_i);

        c[4] = g_group[4] | (p_group[4] & c[3]);
        c[5] = g_group[5] | (p_group[5] & g_group[4]) | (p_group[5] & p_group[4] & c[3]);
        c[6] = g_group[6] | (p_group[6] & g_group[5]) | (p_group[6] & p_group[5] & g_group[4]) | (p_group[6] & p_group[5] & p_group[4] & c[3]);
        c[7] = g_group[7] | (p_group[7] & g_group[6]) | (p_group[7] & p_group[6] & g_group[5]) | (p_group[7] & p_group[6] & p_group[5] & g_group[4]) | (p_group[7] & p_group[6] & p_group[5] & p_group[4] & c[3]);

        // O primeiro grupo sempre recebe o carry inicial:
        // 0 para soma e 1 para subtração (complemento de dois).
        c_group_in[0] = mode_i;

        case (vecSize_i)
            2'b11: begin
                // Vetor de 32 bits: todos os grupos permanecem encadeados.
                c_group_in[1] = c[0];
                c_group_in[2] = c[1];
                c_group_in[3] = c[2];
                c_group_in[4] = c[3];
                c_group_in[5] = c[4];
                c_group_in[6] = c[5];
                c_group_in[7] = c[6];
            end

            2'b10: begin
                // Vetores de 16 bits: há duas operações independentes de 16 bits.
                c_group_in[1] = c[0];
                c_group_in[2] = c[1];
                c_group_in[3] = c[2];
                c_group_in[4] = mode_i;
                c_group_in[5] = g_group[4] | (p_group[4] & mode_i);
                c_group_in[6] = g_group[5] | (p_group[5] & g_group[4]) | (p_group[5] & p_group[4] & mode_i);
                c_group_in[7] = g_group[6] | (p_group[6] & g_group[5]) | (p_group[6] & p_group[5] & g_group[4]) | (p_group[6] & p_group[5] & p_group[4] & mode_i);
            end

            2'b01: begin
                // Vetores de 8 bits: o carry reinicia a cada dois grupos.
                c_group_in[1] = c[0];
                c_group_in[2] = mode_i;
                c_group_in[3] = g_group[2] | (p_group[2] & mode_i);
                c_group_in[4] = mode_i;
                c_group_in[5] = g_group[4] | (p_group[4] & mode_i);
                c_group_in[6] = mode_i;
                c_group_in[7] = g_group[6] | (p_group[6] & mode_i);
            end

            2'b00: begin
                // Vetores de 4 bits: cada grupo opera de forma independente.
                c_group_in = {8{mode_i}};
            end

            default: c_group_in = 8'bxxxxxxxx;
        endcase
    end

    // PASSO 5: dentro de cada grupo de 4 bits, aplica carry-lookahead local.
    // Assim, os carries internos também são calculados em paralelo.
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

    // PASSO 6: gera a soma/subtração final.
    // Em um full adder, Sum = Propagate xor Carry_in.
    assign S_o = p_bit ^ c_bit_in;

endmodule
