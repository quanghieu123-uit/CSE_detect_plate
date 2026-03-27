`timescale 1ns / 1ps

module relu_layer (
    input clk, rst_n, start,
    output reg done,
    
    // Đọc kết quả từ RAM Conv
    output reg [12:0] conv_addr,
    input signed [31:0] conv_data,
    
    // Ghi kết quả sau ReLU (đã ép về 8-bit) vào RAM ReLU
    output reg [12:0] relu_addr,
    output reg signed [7:0] relu_data,
    output reg relu_we
);

    reg [2:0] state; // <-- ĐÃ FIX: Tăng từ [1:0] lên [2:0] để chứa được state 4
    reg [12:0] i;    // Counter từ 0 đến 5407

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= 0; done <= 0; relu_we <= 0; i <= 0;
        end else begin
            case (state)
                0: begin
                    done <= 0; relu_we <= 0;
                    if (start) begin i <= 0; state <= 1; end
                end
                
                1: begin
                    conv_addr <= i;
                    state <= 2; // Đợi đọc RAM
                end
                
                2: begin
                    relu_addr <= i;
                    // Lọc ReLU và chống tràn (Clipping)
                    if (conv_data < 0) relu_data <= 0;
                    else if (conv_data > 127) relu_data <= 127;
                    else relu_data <= conv_data[7:0];
                    
                    relu_we <= 1;
                    state <= 3;
                end
                
                3: begin
                    relu_we <= 0;
                    if (i == 5407) state <= 4; // Hoàn thành
                    else begin i <= i + 1; state <= 1; end
                end
                
                4: begin
                    done <= 1;
                    if (!start) state <= 0;
                end
            endcase
        end
    end
endmodule