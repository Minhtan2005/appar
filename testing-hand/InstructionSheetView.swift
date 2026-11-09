//
//  InstructionSheetView.swift
//  AR Hand Interaction
//

import SwiftUI

struct InstructionSheetView: View {
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Header Banner
                    HStack {
                        Image(systemName: "hand.raised.square.on.square.fill")
                            .font(.system(size: 40))
                            .foregroundColor(.blue)
                        VStack(alignment: .leading) {
                            Text("AR Hand Interaction")
                                .font(.title2.bold())
                            Text("Điều khiển không gian thực tế ảo bằng bàn tay")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.vertical, 8)

                    Divider()

                    // Các bước cử chỉ
                    Text("BẢNG CỬ CHỈ BÀN TAY NÂNG CAO")
                        .font(.caption.bold())
                        .foregroundColor(.secondary)

                    GestureGuideRow(
                        icon: "hand.raised.fill",
                        color: .blue,
                        title: "1. Xòe bàn tay (Open Palm)",
                        subtitle: "Triệu hồi robot kèm hạt sáng",
                        desc: "Đưa bàn tay xòe trước camera sau và hướng vào mặt bàn để triệu hồi robot xuất hiện tại vị trí đó kèm hiệu ứng hạt sáng neon và vẫy tay chào."
                    )

                    GestureGuideRow(
                        icon: "hand.pinch",
                        color: .green,
                        title: "2. Pinch Grab (Cầm & Nhấc bổng robot)",
                        subtitle: "Cầm nhấc & di chuyển trên mặt bàn",
                        desc: "Chụm ngón cái và ngón trỏ lại gần robot. Robot sẽ được nhấc bổng lên 12cm và co chân đung đưa. Di chuyển tay để robot bước đi. Khi thả tay, robot sẽ hạ cánh êm ái xuống mặt bàn."
                    )

                    GestureGuideRow(
                        icon: "arrow.up.left.and.down.right.and.arrow.up.right.and.down.left",
                        color: .orange,
                        title: "3. Two-Hand Scaling (Phóng to / Thu nhỏ)",
                        subtitle: "Dùng 2 bàn tay điều chỉnh kích thước",
                        desc: "Đưa cả 2 bàn tay ra trước camera. Kéo 2 tay ra xa để phóng to robot, hoặc thu 2 tay lại gần để thu nhỏ robot."
                    )

                    GestureGuideRow(
                        icon: "eyes",
                        color: .cyan,
                        title: "4. Robot nhìn theo tay & Phản ứng chạm",
                        subtitle: "Tương tác trực tiếp sống động",
                        desc: "Đầu robot tự động quay nhìn theo bàn tay bạn. Nếu bạn đưa đầu ngón trỏ lại gần đỉnh đầu robot, robot sẽ ngả người ra sau ngạc nhiên và chớp mắt thích thú!"
                    )

                    GestureGuideRow(
                        icon: "hand.peace",
                        color: .purple,
                        title: "5. Cử chỉ chữ V (Victory)",
                        subtitle: "Đổi sang chế độ Xoay 360°",
                        desc: "Giơ 2 ngón trỏ và giữa hình chữ V để chuyển sang chế độ Xoay (rê tay ngang khi chụm để xoay robot 360 độ quanh trục)."
                    )

                    GestureGuideRow(
                        icon: "hand.raised.slash.fill",
                        color: .red,
                        title: "6. Nắm tay (Closed Fist)",
                        subtitle: "Dừng & Hủy thao tác",
                        desc: "Nắm chặt bàn tay để hủy chọn hoặc dừng ngay thao tác kéo/xoay đang diễn ra."
                    )

                    GestureGuideRow(
                        icon: "arrow.left.and.right.righttriangle.left.righttriangle.right.fill",
                        color: .yellow,
                        title: "7. Chế độ Lật ảnh (Mirror Mode)",
                        subtitle: "Nhìn như gương trực quan",
                        desc: "Bấm nút 'Lật ảnh' trên thanh trạng thái để lật ngang toàn bộ hình ảnh camera và bàn tay trái/phải như khi soi gương, giúp bạn cử động tự nhiên hơn."
                    )

                    Divider()

                    // Mẹo sử dụng
                    VStack(alignment: .leading, spacing: 8) {
                        Text("💡 Mẹo để nhận diện tốt nhất:")
                            .font(.headline)
                        Text("• Giữ khoảng cách bàn tay với camera từ 30cm - 80cm.")
                            .font(.subheadline).foregroundColor(.secondary)
                        Text("• Đảm bảo môi trường đủ ánh sáng và mặt bàn có vân hoa văn để ARKit nhận diện mặt phẳng nhanh chóng.")
                            .font(.subheadline).foregroundColor(.secondary)
                        Text("• Trên các dòng iPhone có cảm biến LiDAR / chip A12 Bionic trở lên, tính năng Hand Occlusion sẽ tự động cho phép bàn tay thật che khuất robot ở phía sau.")
                            .font(.subheadline).foregroundColor(.secondary)
                    }
                    .padding()
                    .background(Color(.secondarySystemBackground))
                    .cornerRadius(12)
                }
                .padding()
            }
            .navigationTitle("Hướng dẫn sử dụng")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Đã hiểu") {
                        dismiss()
                    }
                    .bold()
                }
            }
        }
    }
}

struct GestureGuideRow: View {
    let icon: String
    let color: Color
    let title: String
    let subtitle: String
    let desc: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 24))
                .foregroundColor(color)
                .frame(width: 44, height: 44)
                .background(color.opacity(0.15))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.subheadline.bold())
                    .foregroundColor(color)
                Text(desc)
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
