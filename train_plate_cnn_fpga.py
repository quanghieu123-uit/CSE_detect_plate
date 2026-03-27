import os
import cv2
import numpy as np
import torch
import torch.nn as nn
import torch.nn.functional as F
import torch.optim as optim
from torch.utils.data import Dataset, DataLoader
import string
import random 

# ==========================================
# CẤU HÌNH CƠ BẢN
# ==========================================
IMG_SIZE = 28
NUM_CLASSES = 36 
BATCH_SIZE = 64
EPOCHS = 100     
LR = 0.001
MODEL_PATH = "plate_cnn_fpga.pth"
DATA_DIR = "./dataset" 

# Định nghĩa bảng ký tự chuẩn (36 class)
CHARS = string.digits + string.ascii_uppercase
char_to_idx = {c: i for i, c in enumerate(CHARS)}

# ==========================================
# DATASET ĐỌC ẢNH TỪ THƯ MỤC
# ==========================================
class CustomPlateDataset(Dataset):
    def __init__(self, data_dir):
        self.image_paths = []
        self.labels = []
        
        print(f"Đang quét thư mục dataset: {data_dir}...")
        if not os.path.exists(data_dir):
            raise Exception(f"Không tìm thấy thư mục '{data_dir}'. Vui lòng tạo dữ liệu trước.")

        for char_folder in os.listdir(data_dir):
            char = char_folder.upper()
            if char in char_to_idx:
                folder_path = os.path.join(data_dir, char_folder)
                if os.path.isdir(folder_path):
                    for img_name in os.listdir(folder_path):
                        self.image_paths.append(os.path.join(folder_path, img_name))
                        self.labels.append(char_to_idx[char])
        
        print(f"Đã tìm thấy {len(self.image_paths)} ảnh hợp lệ cho training.")

    def __len__(self):
        return len(self.image_paths)

    def __getitem__(self, idx):
        img_path = self.image_paths[idx]
        label = self.labels[idx]

        # Đọc ảnh thang độ xám
        img = cv2.imread(img_path, cv2.IMREAD_GRAYSCALE)
        if img is None:
            img = np.zeros((IMG_SIZE, IMG_SIZE), dtype=np.uint8)

        # ĐẢM BẢO ẢNH LUÔN VỀ CHUẨN 28x28 TRƯỚC KHI AUGMENTATION
        if img.shape[0] != IMG_SIZE or img.shape[1] != IMG_SIZE:
            img = cv2.resize(img, (IMG_SIZE, IMG_SIZE))

        # =======================================================
        # 🔥 SMART DATA AUGMENTATION (NÂNG CẤP)
        # =======================================================
        
        # 1. Dịch chuyển (Shift) ngẫu nhiên
        if random.random() > 0.3:
            tx = random.randint(-2, 2)
            ty = random.randint(-2, 2)
            M = np.float32([[1, 0, tx], [0, 1, ty]])
            img = cv2.warpAffine(img, M, (IMG_SIZE, IMG_SIZE), borderValue=0)

        # 2. Xoay nghiêng nhẹ ngẫu nhiên
        if random.random() > 0.5:
            angle = random.uniform(-5, 5)
            M = cv2.getRotationMatrix2D((IMG_SIZE/2, IMG_SIZE/2), angle, 1.0)
            img = cv2.warpAffine(img, M, (IMG_SIZE, IMG_SIZE), borderValue=0)

        # 3. Làm dày hoặc làm mỏng nét chữ
        rand_val = random.random()
        kernel = np.ones((2, 2), np.uint8)
        if rand_val > 0.8:
            img = cv2.dilate(img, kernel, iterations=1)
        elif rand_val < 0.2:
            img = cv2.erode(img, kernel, iterations=1)

        # --- KIỂM TRA LẠI KÍCH THƯỚC SAU KHI BIẾN ĐỔI ---
        if img.shape[0] != IMG_SIZE or img.shape[1] != IMG_SIZE:
            img = cv2.resize(img, (IMG_SIZE, IMG_SIZE))

        # 4. Lượng tử hóa 0 - 127 chuẩn Verilog
        img = (img.astype(np.float32) / 255.0) * 127.0
        
        # 5. Thêm nhiễu hột (Noise)
        if random.random() > 0.5:
            noise = np.random.normal(0, 2, img.shape)
            img = np.clip(img + noise, 0, 127)
        # =======================================================

        img = img.reshape(1, IMG_SIZE, IMG_SIZE)
        return torch.tensor(img, dtype=torch.float32), torch.tensor(label, dtype=torch.long)

# ==========================================
# MÔ HÌNH CNN (KHÔNG ĐỔI)
# ==========================================
class PlateCNN(nn.Module):
    def __init__(self):
        super(PlateCNN, self).__init__()
        self.conv1 = nn.Conv2d(1, 8, kernel_size=3, bias=True)
        self.fc1 = nn.Linear(8 * 13 * 13, NUM_CLASSES, bias=True)

    def forward(self, x):
        x = self.conv1(x)
        x = F.relu(x)
        x = torch.clamp(x, min=0.0, max=127.0) 
        x = F.max_pool2d(x, 2)
        x = x.view(x.size(0), -1)
        x = self.fc1(x)
        return x

# ==========================================
# HÀM TRAINING
# ==========================================
def train():
    device = torch.device("cpu")
    dataset = CustomPlateDataset(DATA_DIR)
    
    if len(dataset) == 0:
        print("Lỗi: Không có ảnh nào để train. Hãy kiểm tra lại thư mục dataset!")
        return

    dataloader = DataLoader(dataset, batch_size=BATCH_SIZE, shuffle=True)
    model = PlateCNN().to(device)
    criterion = nn.CrossEntropyLoss()
    optimizer = optim.Adam(model.parameters(), lr=LR)

    print("Bắt đầu huấn luyện...")
    for epoch in range(EPOCHS):
        total_loss, correct, total = 0, 0, 0
        for imgs, labels in dataloader:
            imgs, labels = imgs.to(device), labels.to(device)
            outputs = model(imgs)
            loss = criterion(outputs, labels)
            
            optimizer.zero_grad()
            loss.backward()
            optimizer.step()

            total_loss += loss.item()
            _, predicted = torch.max(outputs.data, 1)
            total += labels.size(0)
            correct += (predicted == labels).sum().item()

        acc = 100 * correct / total
        print(f"Epoch [{epoch+1}/{EPOCHS}] Loss: {total_loss:.4f} Accuracy: {acc:.2f}%")

    torch.save(model.state_dict(), MODEL_PATH)
    print(f"✅ Đã huấn luyện xong! Model đã được lưu tại: {MODEL_PATH}")

if __name__ == "__main__":
    train()