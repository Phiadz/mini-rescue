# Tiến độ cải thiện giao thông và bản đồ

## Di chuyển phương tiện

- Xe đường bộ ôm cua bằng các điểm chuyển tiếp, giới hạn tốc độ theo độ cong
  và bắt đầu giảm tốc trước cua thay vì đột ngột chậm như thao tác đỗ xe.
- Gia tốc và phanh tiếp tục theo thông số trong `autoload/config.gd`; xe chỉ
  nhường khi cần thiết, không tự giảm tốc ở junction trống.
- Xe trên roundabout dùng cùng profile cua đường thường. Highway, phà và ca-nô
  vẫn giữ lộ trình/hiển thị riêng.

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

- Màu địa hình được làm mềm qua lưới cao độ lân cận để các vùng đồng bằng,
  rừng và cao địa liền mạch hơn. Đây chỉ là lớp hiển thị; cao độ gameplay và
  mô phỏng lũ không bị thay đổi.
- Shader dùng chênh lệch cao độ để tạo bóng sáng/tối nhẹ theo một hướng sáng cố
  định, thêm cảm giác đồi nổi nhưng vẫn giữ bản đồ top-down dễ đọc.
- Giữ nguyên hình sông, vị trí điểm và lưới đường hiện có. Phần trình bày tham
  khảo tinh thần bản đồ tối giản, tương phản rõ và hình khối địa lý dễ nhận
  biết của [Mini Motorways Maps](https://mini-motorways.fandom.com/wiki/Maps);
  không sao chép map hay tài sản đồ họa của trò chơi đó.

## Kiểm tra liên quan

- `tests/test_road_auto.tscn -- turn_only`: cua, gia tốc và phanh.
- `tests/test_traffic_auto.tscn`: đèn đỏ/xanh, xe chờ ở vạch, xung đột và
  stress test đoàn xe cùng tuyến.
- `tests/test_terrain_palette_auto.tscn`: màu địa hình, làm mềm cao độ và
  texture cao độ dùng cho shading.
