module ps2 (
    input wire clk,           // Sistemski takt
    input wire rst_n,         // Asinhroni reset (aktivan za 0)
    input wire ps2_clk,       // PS/2 takt od tastature
    input wire ps2_data,      // PS/2 podatak od tastature
    output reg [15:0] code    // 16-bitni izlaz: [15:8] pretposlednji bajt, [7:0] poslednji bajt
);

    // Interni signali
    reg ps2_clk_prev, ps2_clk_prev2;  // Za detekciju silaznog fronta PS/2 takta
    reg [3:0] bit_count;               // Brojač bitova (0-10 za kompletan okvir)
    reg [10:0] shift_reg;              // Pomoćni registar za prijem podataka

    // Sinhronizacija PS/2 takta sa sistemskim taktom
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ps2_clk_prev <= 1'b1;
            ps2_clk_prev2 <= 1'b1;
        end else begin
            ps2_clk_prev2 <= ps2_clk_prev;
            ps2_clk_prev <= ps2_clk;
        end
    end

    // Detekcija silaznog fronta PS/2 takta
    wire ps2_clk_negedge = ps2_clk_prev2 & ~ps2_clk_prev;

    // Glavna logika za prijem PS/2 podataka
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            bit_count <= 4'd0;
            shift_reg <= 11'd0;
            code <= 16'd0;
        end else begin
            if (ps2_clk_negedge) begin
                case (bit_count)
                    4'd0: begin
                        // Startni bit (treba da bude 0)
                        if (ps2_data == 1'b0) begin
                            bit_count <= bit_count + 1'b1;
                        end
                    end
                    
                    4'd1, 4'd2, 4'd3, 4'd4, 4'd5, 4'd6, 4'd7, 4'd8: begin
                        // Bitovi podataka (0-7)
                        shift_reg[bit_count-1] <= ps2_data;
                        bit_count <= bit_count + 1'b1;
                    end
                    
                    4'd9: begin
                        // Bit pariteta (ignorisati)
                        bit_count <= bit_count + 1'b1;
                    end
                    
                    4'd10: begin
                        // Stopni bit (treba da bude 1)
                        if (ps2_data == 1'b1) begin
                            // Validan okvir primljen - ažuriraj code
                            code <= {code[7:0], shift_reg[7:0]};  // Pomeri pretposlednji u viši deo, novi u niži
                        end
                        // Uvek resetuj brojač posle stopnog bita
                        bit_count <= 4'd0;
                    end
                    
                    default: begin
                        bit_count <= 4'd0;
                    end
                endcase
            end
        end
    end

endmodule