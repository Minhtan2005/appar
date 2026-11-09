# AR Hand Interaction (iOS Native)

Ứng dụng ARKit & Apple Vision nhận diện cử chỉ bàn tay qua camera sau trên iPhone để tương tác với nhân vật 3D trong không gian thực tế ảo tăng cường.

---

## 🌟 Tính Năng Nổi Bật

1. **AR World Tracking & Plane Detection**:
   - Sử dụng camera sau, tự động dò quét và nhận diện mặt phẳng nằm ngang (mặt bàn, mặt sàn).
   - Đặt nhân vật 3D cố định trong không gian thế giới thực với neo `ARAnchor`. Khi di chuyển iPhone, nhân vật vẫn giữ nguyên vị trí.
   - Xử lý mượt mà khi tracking bị mất hoặc gián đoạn.

2. **Hệ Thống Nhân Vật 3D Đa Dạng**:
   - Tích hợp sẵn Mascot 3D Droid được dựng theo chuẩn PBR với đầu, mắt phát sáng, thân, hai tay, hai chân và vòng tròn báo chọn (Selection Ring).
   - Pivot chuẩn đặt ngay tại chân (`y = 0`) giúp nhân vật đứng vững trên mặt bàn, tích hợp mặt phẳng nhận bóng tàng hình (`shadow catcher`).
   - Hỗ trợ thay thế bằng bất kỳ model định dạng `.usdz` hoặc `.scn` chỉ bằng cách đặt file `character.usdz` vào app bundle.
   - 4 trạng thái Hoạt ảnh (Animation): **Idle** (thở nhẹ), **Walk** (bước đi), **Jump** (bật nhảy xoay vòng), **Wave** (vẫy tay chào).

3. **Hand Pose Tracking (Apple Vision)**:
   - Tận dụng `VNDetectHumanHandPoseRequest` xử lý trực tiếp từ khung hình camera `ARFrame.capturedImage` mà không cần mở camera thứ hai.
   - Thuật toán chuyển đổi tọa độ Vision sang màn hình có bù trừ Aspect-Fill của camera iPhone.
   - Bộ lọc làm mượt chuyển động (EMA Filter) và chống rung/chống nhảy cử chỉ (Debounce & Cooldown).
   - Hiển thị khung xương bàn tay (Hand Landmarks) và điểm chụm ngón tay thời gian thực.

4. **Gesture State Machine (Điều Khiển Bằng Bàn Tay)**:
   - 👋 **Xòe bàn tay (Open Palm)**: Triệu hồi / Đặt lại vị trí nhân vật trên mặt phẳng.
   - 👌 **Chụm 2 ngón (Pinch)**:
     - Chụm gần nhân vật để chọn.
     - Giữ chụm và di chuyển tay để kéo nhân vật đi trên mặt bàn (tự động quay theo hướng đi và kích hoạt hoạt ảnh Walk).
     - Ở chế độ xoay: di chuyển tay ngang để xoay nhân vật 360 độ.
   - ✌️ **Chữ V (Victory/Peace)**: Chuyển đổi qua lại giữa chế độ **Di chuyển (Move)** và **Xoay (Rotate)**.
   - ✊ **Nắm tay (Closed Fist)**: Dừng / Hủy chọn thao tác hiện tại ngay lập tức.
   - **Thả Pinch**: Kết thúc thao tác, nhân vật trở về trạng thái Idle.

5. **Giao Diện Người Dùng (UI/UX)**:
   - Camera toàn màn hình chuẩn AR, không chia đôi VR.
   - Thanh trạng thái AR Tracking (Khởi tạo, Sẵn sàng, Di chuyển nhanh...).
   - Card hiển thị cử chỉ hiện tại bằng tiếng Việt trực quan.
   - Menu thử nghiệm animation và chế độ Debug (bật/tắt hiện xương tay, tạo khối lập phương đỏ gốc).

---

## 📁 Cấu Trúc Mã Nguồn

```text
testing-hand/
├── AppDelegate.swift             # Điểm khởi chạy ứng dụng iOS
├── ContentView.swift             # Giao diện HUD SwiftUI chính
├── ARViewContainer.swift         # Cầu nối UIViewRepresentable nhúng ARSCNView vào SwiftUI
├── ARInteractionManager.swift    # Quản lý ARSession, Raycast, Ánh sáng và Gesture State Machine
├── HandTrackingManager.swift     # Xử lý Apple Vision, Aspect-fill, Gesture Classifier & Debounce
├── HandGestureModels.swift       # Định nghĩa Enums cử chỉ, trạng thái tracking, landmarks
├── CharacterNode.swift           # Quản lý nhân vật 3D, Custom USDZ loader, Procedural Mascot & Animations
├── HandLandmarkOverlayView.swift # Vẽ khung xương ngón tay và điểm pinch phát sáng trên màn hình
├── InstructionSheetView.swift    # Bảng hướng dẫn chi tiết các cử chỉ bằng tiếng Việt
├── ARKitExtensions.swift         # Tiện ích toán học khoảng cách và tọa độ
├── OperationManager.swift        # Hỗ trợ chế độ tạo khối Debug di sản
└── Info.plist                    # Cấu hình quyền truy cập Camera (NSCameraUsageDescription)
```

---

## 🛠 Hướng Dẫn Build & Chạy

### 1. Build trên máy Mac với Xcode
1. Mở `testing-hand.xcodeproj` bằng Xcode 15 trở lên.
2. Chọn target `testing-hand` và chọn thiết bị iPhone thật (ARKit và Vision Hand Pose yêu cầu thiết bị vật lý có camera sau).
3. Trong tab **Signing & Capabilities**, chọn Team Apple Developer của bạn.
4. Nhấn **Run (Cmd + R)** để cài đặt lên iPhone.

### 2. Build Tự Động Qua Codemagic CI/CD (`codemagic.yaml`)
Dự án đã tích hợp sẵn 2 workflows:
- **`ios-compile-test`**: Biên dịch kiểm tra mã nguồn không cần chứng chỉ (Unsigned build check).
- **`ios-release-testflight`**: Tự động ký số và tải bản build lên Apple TestFlight khi cấu hình App Store Connect API Key trên Codemagic.

---

## 📋 Trạng Thái Kiểm Thử
- [x] **Cấu trúc & Cú pháp mã nguồn**: Toàn bộ các class, method, protocol delegates tương thích Swift 5.0 và iOS 16+.
- [x] **Cấu hình Quyền & Bundle**: `NSCameraUsageDescription` đã được thêm đầy đủ vào Info.plist và build settings; đã loại bỏ hardcoded Team ID.
- [x] **Logic Hand Tracking & Raycast**: Sử dụng frame từ ARSession hiện có, raycast xuống mặt phẳng AR thực tế; không mở camera phụ.
- [ ] **Kiểm thử trên iPhone vật lý**: Cần chạy trên thiết bị iPhone thật để cấp quyền camera và trải nghiệm cử chỉ thực tế.
"# appar" 
