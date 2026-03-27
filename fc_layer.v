`timescale 1ns / 1ps

module fc_layer (
    input clk, rst_n, start,
    output reg done,
    
    output reg [10:0] pool_addr,
    input signed [7:0] pool_data,
    
    output reg [5:0] fc_addr,
    output reg signed [31:0] fc_data,
    output reg fc_we
);

    reg signed [7:0] w_mem [0:48671]; 
    reg signed [15:0] b_mem [0:35];
    initial begin
        $readmemh("fc_weight.mem", w_mem);
        $readmemh("fc_bias.mem", b_mem);
    end

    reg [2:0] state;
    integer out_idx, in_idx;
    reg signed [31:0] acc;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= 0; done <= 0; fc_we <= 0;
            out_idx <= 0; in_idx <= 0;
        end else begin
            case (state)
                0: begin
                    done <= 0; fc_we <= 0;
                    if (start) begin out_idx <= 0; in_idx <= 0; acc <= 0; state <= 1; end
                end
                
                1: begin
                    pool_addr <= in_idx;
                    state <= 2;
                end
                
                2: begin 
                    acc <= acc + ($signed(pool_data) * $signed(w_mem[out_idx * 1352 + in_idx]));
                    
                    if (in_idx == 1351) begin
                        in_idx <= 0;
                        state <= 3; 
                    end else begin
                        in_idx <= in_idx + 1;
                        state <= 1;
                    end
                end
                
                3: begin 
                    // 🔥 TUYỆT CHIÊU CUỐI: GIỮ NGUYÊN SCALE, KHÔNG CHIA!
                    // Vì fc_data là 32-bit nên không sợ tràn. Để số to ArgMax so sánh càng chính xác!
                    fc_data <= acc + $signed(b_mem[out_idx]);
                    fc_addr <= out_idx[5:0];
                    fc_we <= 1;
                    state <= 4;
                end
                
                4: begin
                    fc_we <= 0; acc <= 0;
                    if (out_idx == 35) state <= 5;
                    else begin out_idx <= out_idx + 1; state <= 1; end
                end
                
                5: begin done <= 1; if (!start) state <= 0; end
            endcase
        end
    end
endmodule