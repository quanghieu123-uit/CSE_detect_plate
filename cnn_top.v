`timescale 1ns / 1ps

module cnn_top (
    input clk,
    input rst_n,
    input start,
    
    // Giao tiếp để Controller nạp ảnh vào (Write Port)
    input [9:0] ext_img_addr,
    input signed [7:0] ext_img_data,
    input ext_img_we,
    
    output reg done,
    output wire [5:0] best_class
);

    // ==========================================
    // 1. KHAI BÁO CÁC KHỐI BỘ NHỚ (BLOCK RAMs)
    // ==========================================
    reg signed [7:0]  img_ram  [0:783];   // Chứa ảnh đầu vào (28x28)
    reg signed [31:0] conv_ram [0:5407];  // Kết quả sau Conv (8x26x26)
    reg signed [7:0]  relu_ram [0:5407];  // Kết quả sau ReLU (8x26x26)
    reg signed [7:0]  pool_ram [0:1351];  // Kết quả sau MaxPool (8x13x13)
    reg signed [31:0] fc_ram   [0:35];    // Kết quả sau FC (36 classes)

    // ==========================================
    // 2. KHAI BÁO DÂY KẾT NỐI (WIRES) CHO CÁC LAYER
    // ==========================================
    // Tín hiệu điều khiển
    reg start_conv, start_relu, start_pool, start_fc, start_argmax;
    wire done_conv, done_relu, done_pool, done_fc, done_argmax;

    // Giao tiếp RAM của Conv Layer
    wire [9:0]  conv_img_addr;
    wire [12:0] conv_out_addr;
    wire signed [31:0] conv_out_data;
    wire conv_out_we;

    // Giao tiếp RAM của ReLU Layer
    wire [12:0] relu_in_addr;
    wire [12:0] relu_out_addr;
    wire signed [7:0] relu_out_data;
    wire relu_out_we;

    // Giao tiếp RAM của MaxPool Layer
    wire [12:0] pool_in_addr;
    wire [10:0] pool_out_addr;
    wire signed [7:0] pool_out_data;
    wire pool_out_we;

    // Giao tiếp RAM của FC Layer
    wire [10:0] fc_in_addr;
    wire [5:0]  fc_out_addr;
    wire signed [31:0] fc_out_data;
    wire fc_out_we;

    // Giao tiếp RAM của Argmax Layer
    wire [5:0] argmax_in_addr;

    // ==========================================
    // 3. LOGIC TRUY CẬP RAM (MULTIPLEXER)
    // ==========================================
    // Cho phép Controller ghi ảnh, hoặc Conv Layer đọc ảnh
    always @(posedge clk) begin
        if (ext_img_we) img_ram[ext_img_addr] <= ext_img_data;
    end
    wire signed [7:0] img_read_data = img_ram[conv_img_addr];

    // Conv RAM (Write bởi Conv, Read bởi ReLU)
    always @(posedge clk) begin
        if (conv_out_we) conv_ram[conv_out_addr] <= conv_out_data;
    end
    wire signed [31:0] conv_read_data = conv_ram[relu_in_addr];

    // ReLU RAM (Write bởi ReLU, Read bởi Maxpool)
    always @(posedge clk) begin
        if (relu_out_we) relu_ram[relu_out_addr] <= relu_out_data;
    end
    wire signed [7:0] relu_read_data = relu_ram[pool_in_addr];

    // Pool RAM (Write bởi Maxpool, Read bởi FC)
    always @(posedge clk) begin
        if (pool_out_we) pool_ram[pool_out_addr] <= pool_out_data;
    end
    wire signed [7:0] pool_read_data = pool_ram[fc_in_addr];

    // FC RAM (Write bởi FC, Read bởi Argmax)
    always @(posedge clk) begin
        if (fc_out_we) fc_ram[fc_out_addr] <= fc_out_data;
    end
    wire signed [31:0] fc_read_data = fc_ram[argmax_in_addr];

    // ==========================================
    // 4. KHỞI TẠO CÁC MODULE CON (INSTANTIATION)
    // ==========================================
    conv_layer u_conv (
        .clk(clk), .rst_n(rst_n), .start(start_conv), .done(done_conv),
        .img_addr(conv_img_addr), .img_data(img_read_data),
        .conv_addr(conv_out_addr), .conv_data(conv_out_data), .conv_we(conv_out_we)
    );

    relu_layer u_relu (
        .clk(clk), .rst_n(rst_n), .start(start_relu), .done(done_relu),
        .conv_addr(relu_in_addr), .conv_data(conv_read_data),
        .relu_addr(relu_out_addr), .relu_data(relu_out_data), .relu_we(relu_out_we)
    );

    maxpool_layer u_pool (
        .clk(clk), .rst_n(rst_n), .start(start_pool), .done(done_pool),
        .relu_addr(pool_in_addr), .relu_data(relu_read_data),
        .pool_addr(pool_out_addr), .pool_data(pool_out_data), .pool_we(pool_out_we)
    );

    fc_layer u_fc (
        .clk(clk), .rst_n(rst_n), .start(start_fc), .done(done_fc),
        .pool_addr(fc_in_addr), .pool_data(pool_read_data),
        .fc_addr(fc_out_addr), .fc_data(fc_out_data), .fc_we(fc_out_we)
    );

    argmax_layer u_argmax (
        .clk(clk), .rst_n(rst_n), .start(start_argmax), .done(done_argmax),
        .fc_addr(argmax_in_addr), .fc_data(fc_read_data),
        .best_class(best_class)
    );

    // ==========================================
    // 5. STATE MACHINE ĐIỀU KHIỂN PIPELINE
    // ==========================================
    parameter IDLE    = 3'd0,
              RUN_CONV= 3'd1,
              RUN_RELU= 3'd2,
              RUN_POOL= 3'd3,
              RUN_FC  = 3'd4,
              RUN_AMAX= 3'd5,
              DONE    = 3'd6;

    reg [2:0] state;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE; done <= 0;
            start_conv <= 0; start_relu <= 0; start_pool <= 0; start_fc <= 0; start_argmax <= 0;
        end else begin
            case (state)
                IDLE: begin
                    done <= 0;
                    if (start) begin start_conv <= 1; state <= RUN_CONV; end
                end
                
                RUN_CONV: begin
                    start_conv <= 0;
                    if (done_conv) begin start_relu <= 1; state <= RUN_RELU; end
                end
                
                RUN_RELU: begin
                    start_relu <= 0;
                    if (done_relu) begin start_pool <= 1; state <= RUN_POOL; end
                end
                
                RUN_POOL: begin
                    start_pool <= 0;
                    if (done_pool) begin start_fc <= 1; state <= RUN_FC; end
                end
                
                RUN_FC: begin
                    start_fc <= 0;
                    if (done_fc) begin start_argmax <= 1; state <= RUN_AMAX; end
                end
                
                RUN_AMAX: begin
                    start_argmax <= 0;
                    if (done_argmax) state <= DONE;
                end
                
                DONE: begin
                    done <= 1;
                    if (!start) state <= IDLE; // Chờ controller hạ tín hiệu start
                end
            endcase
        end
    end
endmodule
