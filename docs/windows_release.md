# Xuất bản bản Windows

Hướng dẫn này dùng Godot 4.7.2 Standard và tạo một file `Floodline.exe` có
nhúng dữ liệu game. Người chơi chỉ cần giải nén ZIP rồi mở file EXE.

## Xuất game

1. Mở project bằng Godot 4.7.2 Standard.
2. Nếu Godot yêu cầu, mở **Editor → Manage Export Templates** và cài export
   template cho đúng phiên bản 4.7.2.
3. Mở **Project → Export… → Add… → Windows Desktop**.
4. Chọn kiến trúc `x86_64` để chạy trên phần lớn máy Windows Intel/AMD hiện nay.
5. Trong preset Windows, bật **Binary Format → Embed PCK**. Tùy chọn này gộp
   dữ liệu game vào EXE để không cần gửi kèm file `.pck`.
6. Đặt **Export Path** thành `build/Floodline.exe`, tạo thư mục `build` nếu
   Godot yêu cầu, rồi chọn **Export Project**. Dùng bản release để gửi cho
   người chơi.
7. Chạy thử `build/Floodline.exe` trên máy Windows. Kiểm tra các màn hình, âm
   thanh và thao tác chính trước khi phát hành.
8. Tạo một thư mục riêng, ví dụ `Floodline-Windows`, chép `Floodline.exe` vào
   đó. Có thể thêm `README.txt` ngắn về điều khiển. Nhấp phải thư mục đó, chọn
   **Compress to ZIP file** (hoặc **Send to → Compressed (zipped) folder**).
   Gửi file ZIP vừa tạo, không gửi thư mục project hay file `.godot`.

Nếu không bật **Embed PCK**, phải để file `.pck` bên cạnh EXE trong cùng thư
mục và đóng gói cả hai vào ZIP. Không đổi tên hoặc tách rời hai file.

## Hướng dẫn cho người chơi

1. Tải file ZIP về máy.
2. Nhấp phải file ZIP, chọn **Extract All…**, rồi chọn **Extract**.
3. Mở thư mục vừa giải nén và nhấp đúp `Floodline.exe`.

Windows có thể cảnh báo ứng dụng chưa được nhận diện nếu bản phát hành chưa
được ký mã. Chỉ chạy bản tải từ nguồn mà người chơi tin cậy; nhà phát hành
nên ký ứng dụng hoặc phân phối qua nền tảng đáng tin cậy để giảm cảnh báo.

## Trước khi phát hành

- Xuất bằng đúng Godot 4.7.2 và cài template cùng phiên bản.
- Thử mở EXE từ thư mục ZIP đã giải nén, không phải từ thư mục project.
- Kiểm tra game chạy được khi project source và Godot editor không có trên máy
  thử.
- Nếu cần hỗ trợ máy Windows ARM, xuất và kiểm tra một bản `arm64` riêng.
