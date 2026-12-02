# Tiến độ cải thiện giao thông và bản đồ

## Di chuyển phương tiện

- Xe đường bộ ôm cua bằng các điểm chuyển tiếp, giới hạn tốc độ theo độ cong
  và bắt đầu giảm tốc trước cua thay vì đột ngột chậm như thao tác đỗ xe.
- Gia tốc và phanh tiếp tục theo thông số trong `autoload/config.gd`; xe chỉ
  nhường khi cần thiết, không tự giảm tốc ở junction trống.
- Xe trên roundabout dùng cùng profile cua đường thường. Highway, phà và ca-nô
  vẫn giữ lộ trình/hiển thị riêng.
- Roundabout dùng vòng bốn nhánh trong khung vuông 2×2; trạng thái ngập và mũi
  tên cập nhật theo từng cạnh, để nước ngập một ô không đổi trạng thái toàn vòng.
- Hai đầu highway là điểm neo theo ô lưới, đặt được trên ô đất trống hoặc ô
  đường. Điểm neo trên đường dùng lại node hiện hữu, không thay các nhánh,
  junction hay trạng thái đường; ô neo trống có thể được nối bằng đường vẽ sau
  bằng cách dùng lại node neo (đường mới vẫn tính vào hạn mức như bình thường).
  Nhà mới không spawn vào footprint cầu; highway đặt sau được vẽ trên cầu cũ
  tại chỗ giao nhau.

## Bến phà một ô

- Mỗi đầu tuyến chiếm một ô đất riêng kề đường và vùng nước; ô bến không phải
  ô đường và không thể bị tô đường đè lên. Bến chỉ kết nối nước ở ô kề cạnh
  theo phương ngang/dọc, không bắt chéo qua vùng 3×3.
- Xe đi từ đường kế bên vào nút bến riêng. Phà đi theo vùng nước thông hành,
  làm mới tuyến khi mực nước đổi và trước mỗi chuyến; hình bến và tàu được thu
  gọn để không lấn át bản đồ. Ca-nô cũng chỉ có bến tại các điểm kề nước trực
  tiếp. Phà đạt tối đa 110 px/giây, tăng tốc và phanh khi cập bến; ca-nô tăng tốc
  theo cấu hình gia tốc 95 px/giây². Tải trọng đầu game của phà là 4: xe máy
  tính 1, ô tô và xe tải tính 2. Xe chưa lên phà xếp nối hàng dọc lối vào.
- Ô bến được giữ khỏi vị trí spawn nhà mới. Khi chọn công cụ phà, các ô bến hợp
  lệ được tô sáng; sau khi chọn bến đầu, chỉ các ô có thể nối thành tuyến mới
  được tô.
- Khi nước không còn thông hành, tuyến được giữ lại ở trạng thái tạm ngưng để
  có thể hoạt động lại nếu điều kiện nước đổi; bến và phà mờ đi để báo trạng
  thái. Icon chữ cấm khi tuyến tạm dừng và icon đồng hồ khi phà chờ chỉ hiện
  khi rê chuột lên ô bến; mặt bến được bo nhẹ ở các góc. Chuyến đang chạy vẫn
  cập bến nếu luồng nước còn thông;
  tại bến ngập, xe máy và ô tô được chuyển thẳng ra đường vào bến nếu ô đường
  còn khô để tiếp tục nhiệm vụ; xe tải chờ tuyến hoạt động lại. Người chơi có
  thể tự xóa tuyến để nhận lại phà. Bến mới vẫn đặt được ở ô đất đã ngập nếu
  còn đường tiếp cận kề bên đi được và có luồng nước thông hành; nếu chính ô
  bến ngập sâu, tuyến mới sẽ tạm ngưng cho tới khi bến khô lại.
- Mỗi SOS thức ăn hoặc y tế có hạn 50 giây ở mọi wave, kể cả endless; hạn không
  giảm theo wave và không cộng thêm theo số phần cần giao. Bỏ vòng cung đếm
  ngược quanh điểm; bong bóng SOS thức ăn/y tế nhấp nháy nhanh dần khi gần hết hạn.

## Tạm dừng và cảnh báo ngập

- Xóa highway/roundabout khỏi mạng dành cho xe mới ngay; phần đang được một
  chuyến xe dùng chuyển mờ và chỉ xe đó còn được dùng cho tới khi chuyến kết
  thúc. Đảo/mũi tên roundabout cũng mờ theo. Đèn giao thông được gỡ ngay vì
  xe không cần đi qua một cạnh đặc thù của đèn.
- Tồn kho lương thực/y tế và số xe tải/ca-nô rảnh trong kho chỉ hiện khi rê
  chuột lên kho hoặc cầu tàu; lương thực dùng biểu tượng dao nĩa, y tế dùng icon
  SOS y tế.
- Khi pause, simulation vẫn đứng yên nhưng người chơi tiếp tục vẽ/xóa đường,
  đặt vật phẩm và điều khiển camera. Đường bị xóa khỏi mạng mới; phần đường
  đang thuộc chuyến xe được giữ mờ và chỉ xe đó được dùng tới khi hoàn tất SOS
  và quay về kho.
- Cảnh báo ngập nhấp nháy nhẹ riêng trên cạnh sắp đổi trạng thái, không phủ cả
  đoạn đường và không còn dấu X lớn.

## Xuất bản Windows

- Dùng Godot 4.7.2 Standard; hướng dẫn xuất EXE nhúng dữ liệu và tạo ZIP cho
  người chơi nằm trong [windows_release.md](windows_release.md).

## Đèn giao thông

- Đèn chia lượt xanh theo trục ngang/dọc; xe ở hướng đỏ dừng trước vùng giao lộ.
- Xe hướng xanh vẫn nhường xe đang thực sự ở giữa nút để tránh va chạm.
- Xe xếp hàng tại vạch đỏ không còn bị tính nhầm là đang chiếm giữa junction;
  lượt rẽ cũng không được bắt đầu trước khi đèn cho phép.

## Debug và kiểm tra ùn tắc

- Bảng Debug có thao tác tạo nhiều SOS cùng một điểm xa nhất có tuyến xe tải,
  giúp dồn lưu lượng vào cùng tuyến thay vì chỉ thêm xe đang đỗ trong kho.
- Bảng hiển thị số xe đang chạy và số xe đang bị bộ điều khiển đánh dấu ùn.
- Hướng dẫn tái hiện và diễn giải stress test ở
  [`traffic_congestion_debug.md`](./traffic_congestion_debug.md).

## Bản đồ 2.5D

- Palette màu được dựng ở độ phân giải cao hơn từ lưới cao độ đã làm dịu nhiễu,
  sau đó nội suy cubic có giới hạn để đường biome trơn qua các ô. Trình bày giữ
  mảng màu phẳng, không dùng relief từng pixel nhằm tránh nếp gấp và mũi nhọn;
  cao độ gameplay và mô phỏng lũ không thay đổi.
- Giữ nguyên hình sông, vị trí điểm và lưới đường hiện có. Phần trình bày tham
  khảo tinh thần bản đồ tối giản, tương phản rõ và hình khối địa lý dễ nhận
  biết của [Mini Motorways Maps](https://mini-motorways.fandom.com/wiki/Maps);
  không sao chép map hay tài sản đồ họa của trò chơi đó.

## Cài đặt và ngôn ngữ

- Màn Cài đặt dùng chung cho menu chính và menu trong game, gồm âm lượng,
  toàn màn hình, ngôn ngữ Việt/Anh; lựa chọn được lưu trong `user://settings.cfg`.
- Khi mở từ gameplay, game tạm dừng và tiếp tục lại sau khi đóng; nút Quay lại
  hủy thay đổi chưa áp dụng.

## Kiểm tra liên quan

- `tests/test_road_auto.tscn -- turn_only`: cua, gia tốc và phanh.
- `tests/test_ferry_auto.tscn`: đặt bến khi bờ ngập và đường tiếp cận còn đi được.
- `tests/test_flood_auto.tscn`: cảnh báo ngập theo cạnh.
- `tests/test_traffic_auto.tscn`: đèn đỏ/xanh, xe chờ ở vạch, xung đột và
  stress test đoàn xe cùng tuyến.
- `tests/test_terrain_palette_auto.tscn`: màu/ranh giới biome, làm mềm cao độ và
  texture cao độ dùng cho shading.
- `tests/test_settings_manager_auto.tscn`: dịch Anh/Việt và chuyển ngôn ngữ hai
  chiều cho nhãn đã được dịch.
