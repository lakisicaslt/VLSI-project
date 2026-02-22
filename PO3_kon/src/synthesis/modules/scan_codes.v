module scan_codes (
    input clk,                    // Sistemski takt
    input rst_n,                  // Asinhroni reset aktivan za nulu
    input [15:0] code,            // 16-bitni ulazni podatak od PS/2
    input status,                 // Jednobitni ulazni signal (1 = aktivan)
    output reg control,           // Jednobitni izlazni signal (1 = novi broj)
    output reg [3:0] num          // Četvorobitni izlazni podatak (broj 0-9)
);

    // Scan kodovi za cifre 0-9 (make kodovi)
    localparam [7:0]
        SCAN_0 = 8'h45,  // 0
        SCAN_1 = 8'h16,  // 1
        SCAN_2 = 8'h1E,  // 2
        SCAN_3 = 8'h26,  // 3
        SCAN_4 = 8'h25,  // 4
        SCAN_5 = 8'h2E,  // 5
        SCAN_6 = 8'h36,  // 6
        SCAN_7 = 8'h3D,  // 7
        SCAN_8 = 8'h3E,  // 8
        SCAN_9 = 8'h46;  // 9

    // Break kod marker
    localparam [7:0] BREAK_CODE = 8'hF0;

    // Interni signali
    reg [15:0] prev_code;
    reg key_released;
    reg [3:0] decoded_num;

    // Glavna logika za detekciju key release i dekodiranje
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            prev_code <= 16'b0;
            key_released <= 1'b0;
            decoded_num <= 4'b0;
        end else begin
            prev_code <= code;
            
            if (prev_code[7:0] == 8'hF0 && code[7:0] != 8'hF0) begin
                key_released <= 1'b1;
                case (code[7:0])
                    SCAN_0: decoded_num <= 4'h0;
                    SCAN_1: decoded_num <= 4'h1;
                    SCAN_2: decoded_num <= 4'h2;
                    SCAN_3: decoded_num <= 4'h3;
                    SCAN_4: decoded_num <= 4'h4;
                    SCAN_5: decoded_num <= 4'h5;
                    SCAN_6: decoded_num <= 4'h6;
                    SCAN_7: decoded_num <= 4'h7;
                    SCAN_8: decoded_num <= 4'h8;
                    SCAN_9: decoded_num <= 4'h9;
                    default: decoded_num <= 4'hF;
                endcase
            end else begin
                key_released <= 1'b0;
            end
        end
    end
    
    // Logika za control i num izlaze
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            control <= 1'b0;
            num <= 4'b0;
        end else if (status && key_released && decoded_num != 4'hF) begin
            control <= 1'b1;
            num <= decoded_num;
        end else if (!status) begin
            control <= 1'b0;
        end
    end

endmodule
