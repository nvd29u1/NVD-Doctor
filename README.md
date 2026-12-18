<p align="center"><img src="logo-128.png" width="128" alt="NVD Doctor"></p>

# NVD Doctor

![Platform](https://img.shields.io/badge/Platform-iOS%2016%2B-blue)
![License](https://img.shields.io/badge/License-MIT-green)
![Swift](https://img.shields.io/badge/Swift-5.0-orange)

Ứng dụng kiểm tra toàn diện chức năng iPhone, giao diện tiếng Việt. Bundle ID `com.NVD.doctor`, hỗ trợ **iOS 16 trở lên**.

## Tính năng kiểm tra

- **Tổng quan máy**: dòng máy, mã máy, phiên bản iOS, dung lượng trống/tổng, pin và trạng thái sạc, trạng thái nhiệt, thời gian chạy, độ phân giải và tốc độ làm tươi màn hình.
- **Màn hình**: màu đơn sắc toàn màn (đỏ, xanh lá, xanh dương, trắng, đen, xám) tìm điểm chết và ám màu, vẽ lưới cảm ứng tìm vùng chết, đếm đa điểm chạm, độ sáng.
- **Face ID / Touch ID**: nhận diện loại sinh trắc và xác thực thử.
- **Camera trước/sau**: xem trước trực tiếp, chạm lấy nét, zoom, chụp thử, bật/tắt đèn flash.
- **Âm thanh**: loa ngoài, loa thoại, micro ghi và phát lại kèm đo mức âm, rung.
- **Cảm biến**: gia tốc, con quay, la bàn, áp suất khí quyển, GPS kèm độ chính xác, tiệm cận.
- **Kết nối**: Wi-Fi và đường mạng đang dùng, Bluetooth bật/tắt và quét thiết bị gần, thông tin mạng di động lấy được, NFC đọc thẻ NDEF.
- **Nút bấm**: nút tăng/giảm âm lượng nhận diện tự động, nút nguồn và gạt im lặng ghi nhận thủ công.
- **Sạc**: nhận diện trạng thái sạc, đo tốc độ tăng pin theo thời gian.
- Mỗi mục có nút **Đạt / Không đạt**, trang tổng kết liệt kê toàn bộ kết quả và xuất báo cáo qua Share Sheet.
- **Kiểm tra tổng thể (tự động)**: tự chạy các mục không cần thao tác tay (tổng quan máy, pin/sạc, dung lượng, gia tốc/con quay, la bàn, áp suất, GPS, Wi-Fi, Bluetooth, phát tiếng loa, gửi lệnh rung, Face ID khả dụng), hiện tiến độ từng mục, kết quả Đạt/Không đạt/Không kiểm tra được ghi vào Tổng kết và báo cáo. Mục cần tay (màn hình màu, cảm ứng, camera, micro, nút bấm) liệt kê riêng, không tự chấm đạt.
- **Linh kiện chính hãng (pin/màn hình)**: app thường không có API công khai đọc lịch sử linh kiện. Ứng dụng thử các nguồn đọc được (MobileGestalt/SystemGroup, log hệ thống) và hiện đúng trạng thái Chính hãng/Không xác định được kèm nguồn dữ liệu, không suy đoán. Không xác định được thì hướng dẫn xem Cài đặt > Cài đặt chung > Giới thiệu > Lịch sử linh kiện và dịch vụ.

## Module nâng cao (sandbox)

Tự dò lõi khả dụng theo bản iOS và chữ ký, không có lõi thì mục nâng cao hiện rõ không khả dụng trên máy này, các mục test thường vẫn chạy bình thường. Chỉ đọc, không ghi/xoá file hệ thống, không đụng Accounts/iCloud. App Group khai sẵn: `group.com.NVD.doctor`.

- **hotd0g** (iOS 15.0–27.3 RC): giao diện đọc log panic/crash và đo dung lượng + cache từng app đã sẵn sàng, mã lõi chưa tích hợp trong bản này.
- **worse_query** (iOS 26.0–27.3 beta 1) và **evenworse_query** (PoC, cần App Group): mới dò/thử đọc MobileGestalt/SystemGroup, chưa tích hợp mã lõi. Không chạm được thì báo rõ, không hiển thị thông tin suy đoán.

## Giới hạn

Các mục sau iOS không cấp API cho app thường nên ứng dụng ghi rõ không kiểm tra được, không hiển thị kết quả suy đoán: sức khỏe pin theo phần trăm chai, True Tone, cảm biến ánh sáng, chi tiết phần cứng Face ID. Đọc NFC cần entitlement riêng khi ký, bản ký bằng Apple ID thường có thể bị iOS từ chối phiên đọc.

## Chạy trong LiveContainer

Ứng dụng tự nhận diện đang chạy khách trong LiveContainer và hiện trạng thái ở màn hình chính, Tổng quan và trong báo cáo xuất ra. Trong LiveContainer: quyền camera/micro/vị trí/Bluetooth theo app chủ LiveContainer (cấp quyền cho LiveContainer trong Cài đặt), NFC và module nâng cao (sandbox) không khả dụng, tiệm cận/rung/nút âm lượng/Face ID có thể không phản hồi. Các mục đó ứng dụng ghi rõ cần cài thẳng để test, không crash.

## Cài đặt

Tải `NVD-Doctor-b2.ipa` ở mục Releases, ký và cài bằng NVD Sideload, SideStore, AltStore, TrollStore, hoặc nhập vào LiveContainer để chạy khách. Cấp quyền camera, micro, vị trí, Bluetooth khi ứng dụng hỏi để kiểm tra các mục tương ứng.
