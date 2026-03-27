import torch
import torch.nn as nn
import numpy as np

# ==========================================
# 1. ĐỊNH NGHĨA LẠI MODEL Y HỆT LÚC TRAIN
# ==========================================
NUM_CLASSES = 36
class PlateCNN(nn.Module):
    def __init__(self):
        super(PlateCNN, self).__init__()
        self.conv1 = nn.Conv2d(1, 8, kernel_size=3, bias=True)
        self.fc1 = nn.Linear(8 * 13 * 13, NUM_CLASSES, bias=True)

# ==========================================
# 2. LOAD TRỌNG SỐ MỚI NHẤT TỪ FILE .pth
# ==========================================
model = PlateCNN()
model.load_state_dict(torch.load("plate_cnn_fpga.pth", weights_only=True))
model.eval()

# ==========================================
# 3. HÀM LƯỢNG TỬ HÓA CHUẨN Q7 CHO FPGA
# ==========================================
def to_q7_hex(val):
    # Nhân 128 và ép về số nguyên
    v = int(round(val * 128.0))
    # Chống tràn bit 8-bit signed (-128 đến 127)
    v = max(-128, min(127, v))
    return f"{v & 0xFF:02X}"

def to_q7_hex_16b(val):
    # Dành cho Bias (Cấp thanh ghi 16-bit để an toàn)
    v = int(round(val * 128.0))
    v = max(-32768, min(32767, v))
    return f"{v & 0xFFFF:04X}"

# ==========================================
# 4. XUẤT 4 FILE .MEM CHO MODELSIM
# ==========================================
print("Đang xuất file conv_weight.mem...")
with open("conv_weight.mem", "w") as f:
    w = model.conv1.weight.data.numpy() # Shape: (8, 1, 3, 3)
    for oc in range(8):
        for kr in range(3):
            for kc in range(3):
                f.write(to_q7_hex(w[oc, 0, kr, kc]) + "\n")

print("Đang xuất file conv_bias.mem...")
with open("conv_bias.mem", "w") as f:
    b = model.conv1.bias.data.numpy() # Shape: (8,)
    for oc in range(8):
        f.write(to_q7_hex_16b(b[oc]) + "\n")

print("Đang xuất file fc_weight.mem...")
with open("fc_weight.mem", "w") as f:
    w = model.fc1.weight.data.numpy() # Shape: (36, 1352)
    for out_idx in range(36):
        for in_idx in range(1352):
            f.write(to_q7_hex(w[out_idx, in_idx]) + "\n")

print("Đang xuất file fc_bias.mem...")
with open("fc_bias.mem", "w") as f:
    b = model.fc1.bias.data.numpy() # Shape: (36,)
    for out_idx in range(36):
        f.write(to_q7_hex_16b(b[out_idx]) + "\n")

print("✅ THÀNH CÔNG! Đã cập nhật xong bộ não mới cho FPGA!")