`timescale 1ns / 1ps

module conv_layer (
    input clk,
    input rst_n,
    input start,
    output reg done,
    
    output reg [9:0] img_addr,
    input signed [7:0] img_data,
    
    output reg [12:0] conv_addr,
    output reg signed [31:0] conv_data, 
    output reg conv_we
);

    reg signed [7:0] w_mem [0:71];
    reg signed [15:0] b_mem [0:7];
    initial begin
        $readmemh("conv_weight.mem", w_mem);
        $readmemh("conv_bias.mem", b_mem);
    end

    reg [2:0] state;
    integer oc, r, c, kr, kc;
    reg signed [31:0] acc;
    integer scaled_val; // Biến phụ để tính toán

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= 0; done <= 0; conv_we <= 0;
            oc <= 0; r <= 0; c <= 0; kr <= 0; kc <= 0;
            acc <= 0;
        end else begin
            case (state)
                0: begin
                    done <= 0; conv_we <= 0;
                    if (start) begin
                        oc <= 0; r <= 0; c <= 0; kr <= 0; kc <= 0;
                        acc <= 0;
                        state <= 1;
                    end
                end
                
                1: begin
                    img_addr <= (r + kr) * 28 + (c + kc);
                    state <= 2; 
                end
                
                2: begin 
                    acc <= acc + ($signed(img_data) * $signed(w_mem[oc * 9 + kr * 3 + kc]));
                    
                    if (kc == 2) begin
                        kc <= 0;
                        if (kr == 2) begin
                            kr <= 0;
                            state <= 3; 
                        end else begin 
                            kr <= kr + 1;
                            state <= 1; 
                        end
                    end else begin 
                        kc <= kc + 1;
                        state <= 1;     
                    end
                end
                
                3: begin 
                    // 🔥 SỬA SAI LẦM: CỘNG ACC VỚI BIAS TRƯỚC (Vì cả 2 đều là Q7), RỒI MỚI CHIA 128!
                    scaled_val = (acc + $signed(b_mem[oc])) / 128;
                    
                    // RELU VÀ CLAMP (Chống tràn bit và giữ lại phần dương)
                    if (scaled_val > 127) conv_data <= 127;
                    else if (scaled_val < 0) conv_data <= 0; // Kích hoạt hàm ReLU
                    else conv_data <= scaled_val;

                    conv_addr <= oc * 676 + r * 26 + c;
                    conv_we <= 1;
                    state <= 4;
                end
                
                4: begin
                    conv_we <= 0; acc <= 0;
                    if (c == 25) begin
                        c <= 0;
                        if (r == 25) begin
                            r <= 0;
                            if (oc == 7) state <= 5;
                            else begin oc <= oc + 1; state <= 1; end
                        end else begin r <= r + 1; state <= 1; end
                    end else begin c <= c + 1; state <= 1; end
                end
                
                5: begin
                    done <= 1;
                    if (!start) state <= 0;
                end
            endcase
        end
    end
endmodule