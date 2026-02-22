module cpu #(
    parameter ADDR_WIDTH = 6,
    parameter DATA_WIDTH = 16
) (
    input clk,
    input rst_n,
    input [DATA_WIDTH-1: 0] mem,
    input [DATA_WIDTH-1: 0] in,
    input control,
    output status,
    output reg we,
    output reg [ADDR_WIDTH-1: 0] addr,
    output reg [DATA_WIDTH-1: 0] data,
    output [DATA_WIDTH-1: 0] out,
    output [ADDR_WIDTH-1: 0] pc,
    output [ADDR_WIDTH-1: 0] sp
);

    localparam DEPTH = (1 << ADDR_WIDTH) ;
    localparam [ADDR_WIDTH-1: 0] PC_RES = 6'd8 ;
    localparam [ADDR_WIDTH-1: 0] SP_RES = DEPTH - 1 ;
    
    localparam [3:0]
       OP_MOV =  4'h0,
       OP_ADD =  4'h1,
       OP_SUB =  4'h2,
       OP_MUL =  4'h3,
       OP_DIV =  4'h4,
       OP_IN =  4'h7,
       OP_OUT =  4'h8,
       OP_STOP =  4'hf;

    localparam [5:0]
       setup           = 6'd0,

       // fetch IRH
       fetch1          = 6'd1,   // MAR <- PC ; PC++
       wait_mem1       = 6'd2,
       load_mdr        = 6'd3,   // MDR <- mem
       load_irh        = 6'd4,   // IRH <- MDR

       // X: efektivna adresa
       decode_x        = 6'd5,
       x_decode_wait   = 6'd6,
       x_decode_mdr    = 6'd7,
       x_decode_ind    = 6'd8,

       // Y: efektivna adresa (posle ćemo čitati vrednost)
       decode_y        = 6'd9,
       y_decode_wait   = 6'd10,
       y_decode_mdr    = 6'd11,
       y_decode_ind    = 6'd12,

       // Z: efektivna adresa (posle ćemo čitati vrednost)
       decode_z        = 6'd13,
       z_decode_wait   = 6'd14,
       z_decode_mdr    = 6'd15,
       z_decode_ind    = 6'd16,

       // čitanje vrednosti na X,Y,Z adresama
       val_x_mar       = 6'd17,
       val_x_wait      = 6'd18,
       val_x_mdr       = 6'd19,
       val_x           = 6'd20,

       val_y_mar       = 6'd21,
       val_y_wait      = 6'd22,
       val_y_mdr       = 6'd23,
       val_y           = 6'd24,

       val_z_mar       = 6'd25,
       val_z_wait      = 6'd26,
       val_z_mdr       = 6'd27,
       val_z           = 6'd28,

       // izvršenje
       execute         = 6'd29,

       // writeback
       wr_prep_wait    = 6'd30,
       wr_commit       = 6'd31,

       // OUT sekvenca
       out_addr_wait   = 6'd32,
       out_addr2       = 6'd33,
       out_latch       = 6'd34,

       // STOP sekvenca (X→Y→Z), ignoriše D/I
       st_x_addr       = 6'd35, st_x_wait = 6'd36, st_x_mdr = 6'd37, st_x_out = 6'd38,
       st_y_addr       = 6'd39, st_y_wait = 6'd40, st_y_mdr = 6'd41, st_y_out = 6'd42,
       st_z_addr       = 6'd43, st_z_wait = 6'd44, st_z_mdr = 6'd45, st_z_out = 6'd46,

       next_fetch      = 6'd47,
       x_out = 6'd48,
       y_out = 6'd49,
       z_out = 6'd50,
       out_wait_button = 6'd51,

       halt            = 6'd63;



    //PC
    wire [ADDR_WIDTH-1:0] PC_out;
    reg PC_cl, PC_ld, PC_inc, PC_dec;
    reg [ADDR_WIDTH-1:0] PC_din;

    register #(.DATA_WIDTH(ADDR_WIDTH), .TOP(ADDR_WIDTH-1)) pc_ins (
        .clk(clk), .rst_n(rst_n),
        .cl(PC_cl), .ld(PC_ld), .in(PC_din), .inc(PC_inc), .dec(PC_dec),
        .sr(1'b0), .ir(1'b0), .sl(1'b0), .il(1'b0),
        .out(PC_out)
    );

    assign pc = PC_out;

    //SP

    wire [ADDR_WIDTH-1:0] SP_out;
    reg SP_cl, SP_ld, SP_inc, SP_dec;
    reg [ADDR_WIDTH-1:0] SP_din;
    

    register #(.DATA_WIDTH(ADDR_WIDTH)) sp_ins(
        .clk(clk), .rst_n(rst_n),
        .cl(SP_cl), .ld(SP_ld), .in(SP_din), .inc(SP_inc), .dec(SP_dec),
        .sr(1'b0), .ir(1'b0), .sl(1'b0), .il(1'b0),
        .out(SP_out)
    );

    assign sp = SP_out;

    // MAR
    wire [ADDR_WIDTH-1:0] MAR_out;
    reg MAR_cl, MAR_ld;
    reg [ADDR_WIDTH-1:0] MAR_din;

    register #(.DATA_WIDTH(ADDR_WIDTH)) u_mar (
        .clk(clk), .rst_n(rst_n),
        .cl(MAR_cl), .ld(MAR_ld), .in(MAR_din), .inc(1'b0), .dec(1'b0),
        .sr(1'b0), .ir(1'b0), .sl(1'b0), .il(1'b0),
        .out(MAR_out)
    );

    // MDR
    wire [DATA_WIDTH-1:0] MDR_out;
    reg MDR_cl, MDR_ld;
    reg [DATA_WIDTH-1:0] MDR_din;

    register #(.DATA_WIDTH(DATA_WIDTH)) u_mdr (
        .clk(clk), .rst_n(rst_n),
        .cl(MDR_cl), .ld(MDR_ld), .in(MDR_din), .inc(1'b0), .dec(1'b0),
        .sr(1'b0), .ir(1'b0), .sl(1'b0), .il(1'b0),
        .out(MDR_out)
    );

    // A (akumulator) — OUT port je spojen na A
    wire [DATA_WIDTH-1:0] A_q;
    reg A_cl, A_ld;
    reg [DATA_WIDTH-1:0] A_din;

    register #(.DATA_WIDTH(DATA_WIDTH)) u_a (
        .clk(clk), .rst_n(rst_n),
        .cl(A_cl), .ld(A_ld), .in(A_din), .inc(1'b0), .dec(1'b0),
        .sr(1'b0), .ir(1'b0), .sl(1'b0), .il(1'b0),
        .out(A_q)
    );

    // IR = 32 bita -> dva registra po 16 bita
    reg  IRH_cl, IRH_ld, IRL_cl, IRL_ld;
    reg  [15:0] IRH_in, IRL_in;
    wire [15:0] IRH_out, IRL_out;
    register #(.DATA_WIDTH(16), .TOP(15)) IRH (
        .clk(clk), .rst_n(rst_n),
        .cl(IRH_cl), .ld(IRH_ld), .in(IRH_in), .inc(1'b0), .dec(1'b0),
        .sr(1'b0), .ir(1'b0), .sl(1'b0), .il(1'b0),
        .out(IRH_out)
    );
    register #(.DATA_WIDTH(16), .TOP(15)) IRL (
        .clk(clk), .rst_n(rst_n),
        .cl(IRL_cl), .ld(IRL_ld), .in(IRL_in), .inc(1'b0), .dec(1'b0),
        .sr(1'b0), .ir(1'b0), .sl(1'b0), .il(1'b0),
        .out(IRL_out)
    );


    reg [2:0] alu_oc;
    reg [DATA_WIDTH-1:0] alu_a, alu_b;
    wire [DATA_WIDTH-1:0] alu_f;

    alu #(.DATA_WIDTH(DATA_WIDTH)) alu_inst(.oc(alu_oc), .a(alu_a), .b(alu_b), .f(alu_f));

    // Polja instrukcije
    wire [3:0] opcode = IRH_out[15:12];

    // X (dest)
    wire       X_di = IRH_out[11];
    wire [2:0] X_ix = IRH_out[10:8];
    // Y
    wire       Y_di = IRH_out[7];
    wire [2:0] Y_ix = IRH_out[6:4];
    // Z
    wire       Z_di = IRH_out[3];
    wire [2:0] Z_ix = IRH_out[2:0];

    wire [3:0] X_nib = IRH_out[11:8];
    wire [3:0] Y_nib = IRH_out[7:4];
    wire [3:0] Z_nib = IRH_out[3:0];

    reg [5:0] state_reg, state_next; //stanje registra

    reg [DATA_WIDTH-1: 0] out_reg, out_next;

    assign out = out_reg;

    wire [ADDR_WIDTH-1:0] X_dir = {{(ADDR_WIDTH-3){1'b0}}, X_ix};
    wire [ADDR_WIDTH-1:0] Y_dir = {{(ADDR_WIDTH-3){1'b0}}, Y_ix};
    wire [ADDR_WIDTH-1:0] Z_dir = {{(ADDR_WIDTH-3){1'b0}}, Z_ix};

    reg [DATA_WIDTH-1:0] effX_reg, effY_reg, effZ_reg;
    reg [DATA_WIDTH-1:0] effX_next, effY_next, effZ_next;


    always @(posedge clk, negedge rst_n) begin

        if(!rst_n) begin
            out_reg <= {DATA_WIDTH{1'b0}};
            state_reg <= setup;
            effX_reg      <= {DATA_WIDTH{1'b0}};
            effY_reg      <= {DATA_WIDTH{1'b0}};
            effZ_reg      <= {DATA_WIDTH{1'b0}};
            
        end
            
        else begin
            out_reg <= out_next;
            state_reg <=state_next;
            effX_reg      <= effX_next;
            effY_reg      <= effY_next;
            effZ_reg      <= effZ_next;
        end
            
        
    end


    always @(*) begin
        we   = 1'b0;
        addr = MAR_out;
        data = MDR_out;

        // default kontrole registara
        PC_cl=0; PC_ld=0; PC_inc=0; PC_dec=0; PC_din={ADDR_WIDTH{1'b0}};
        SP_cl=0; SP_ld=0; SP_inc=0; SP_dec=0; SP_din={ADDR_WIDTH{1'b0}};
        MAR_cl=0; MAR_ld=0; MAR_din={ADDR_WIDTH{1'b0}};
        MDR_cl=0; MDR_ld=0; MDR_din={DATA_WIDTH{1'b0}};
        A_cl =0; A_ld =0; A_din ={DATA_WIDTH{1'b0}};
        IRH_cl=0; IRH_ld=0; IRH_in=16'h0000;
        IRL_cl=0; IRL_ld=0; IRL_in=16'h0000;

        out_next  = out_reg;
        state_next= state_reg;

        effX_next = effX_reg;
        effY_next = effY_reg;
        effZ_next = effZ_reg;

        case (state_reg)
            
            setup: begin
                PC_ld = 1'b1; PC_din = PC_RES;
                SP_ld = 1'b1; SP_din = SP_RES;
                
                state_next = fetch1;
            end

            fetch1: begin
                MAR_ld = 1'b1; MAR_din = PC_out;
                PC_inc = 1'b1;
                state_next = wait_mem1;
            end

            wait_mem1: state_next = load_mdr;

            load_mdr : begin
                MDR_ld = 1'b1; MDR_din = mem;
                state_next = load_irh;
            end

            load_irh: begin
                IRH_ld = 1'b1; IRH_in = MDR_out;
                state_next = decode_x;
            end

            //waitmem???

            decode_x: begin
                if(X_di) begin

                    MAR_ld = 1'b1; MAR_din = X_dir;
                    state_next = x_decode_wait;
                    
                end
                else begin

                    effX_next = X_dir; //cuvamo x
                    state_next = decode_y;
                    
                    
                end
            end

            x_decode_wait: begin
                state_next = x_decode_mdr;
            end

            x_decode_mdr: begin
                MDR_ld = 1'b1; MDR_din = mem;
                state_next = x_decode_ind;
                
            end

            x_decode_ind : begin
                effX_next = MDR_out;
                state_next = decode_y;
                
            end

            decode_y: begin
                if(Y_di) begin
                    MAR_ld = 1'b1; MAR_din = Y_dir;
                    state_next = y_decode_wait;
                end
                else begin

                    effY_next = Y_dir; //cuvamo Y
                    state_next = decode_z;
                    
                    
                end
            end
            y_decode_wait: begin
                state_next = y_decode_mdr;
            end

            y_decode_mdr: begin
                MDR_ld = 1'b1; MDR_din = mem;
                state_next = y_decode_ind;
                
            end

            y_decode_ind : begin
                effY_next = MDR_out;
                state_next = decode_z;
                
            end

            decode_z: begin
                if(Z_di) begin
                    MAR_ld = 1'b1; MAR_din = Z_dir;
                    state_next = z_decode_wait;
                end
                else begin

                    effZ_next = Z_dir; //cuvamo z
                    state_next = val_x_mar;
                    
                    
                end
            end
            z_decode_wait: begin
                state_next = z_decode_mdr;
            end

            z_decode_mdr: begin
                MDR_ld = 1'b1; MDR_din = mem;
                state_next = z_decode_ind;
                
            end

            z_decode_ind : begin
                effZ_next = MDR_out;
                state_next = execute;
                
            end

            execute: begin

                case (opcode)

                    OP_MOV: begin
                    
                        if(Z_nib != 4'b0000) begin
                            state_next = next_fetch;
                            
                        end
                        MAR_ld = 1'b1; MAR_din = effX_next;
                        MDR_ld = 1'b1; MDR_din = effY_next;
                        state_next = wr_prep_wait;

                    end
                    OP_ADD, OP_SUB, OP_MUL: begin
                        // priprema ALU
                        alu_a = effY_next;
                        alu_b = effZ_next;
                        case (opcode)
                            OP_ADD: alu_oc = 3'b000;   // a + b
                            OP_SUB: alu_oc = 3'b001;   // a - b
                            OP_MUL: alu_oc = 3'b010;   // a * b
                        endcase
                        MDR_ld   = 1'b1; MDR_din = alu_f;       // MDR <- rezultat
                        MAR_ld = 1'b1; MAR_din = effX_next;  // destinacija
                        state_next = wr_prep_wait;
                    end

                    OP_DIV: begin
        
                        state_next = next_fetch;
                    end

                    OP_IN: begin
                        MDR_ld   = 1'b1; MDR_din = in;          // A <- in
                        MAR_ld = 1'b1; MAR_din = effX_next;  // destinacija
                        if(control) begin
                            status = 1'b1;
                            state_next = wr_prep_wait;
                        end
                        else begin
                            status = 1'b1;
                            state_next = execute;
                        end
                        
                    end
                    OP_OUT: begin
                        MAR_ld = 1'b1; MAR_din = effX_next;  // adresa izvora
                        state_next = out_addr_wait;
                    end

                    OP_STOP: begin
                        if(X_nib==4'h0 && Y_nib==4'h0 && Z_nib==4'h0)
                            state_next = halt;
                        else begin
                            state_next = x_out;
                        end 
                    end
                    
                endcase

                
            end

            wr_prep_wait: begin
                state_next = wr_commit;
            end

            wr_commit: begin
                
                we = 1'b1;
                state_next = next_fetch;
                
                
            end

            out_addr_wait: begin
                state_next = out_addr2;
            end

            out_addr2: begin
                MDR_ld = 1'b1; MDR_din = mem;
                state_next = out_latch;
            end

            out_latch: begin
                out_next = MDR_out;
                state_next = next_fetch;
            end


            next_fetch: begin
                state_next = fetch1;
            end

            x_out: begin
                if(X_nib != 4'h0) out_next = effX_next;
                state_next = y_out;
            end

            y_out: begin
                if(Y_nib != 4'h0) out_next = effY_next;
                state_next = z_out;
            end

            z_out: begin
                if(Z_nib != 4'h0) out_next = effZ_next;
                state_next = halt;            
            end

            halt: begin
                
            end


        endcase
        
    end

    
endmodule