# Kiểm tra ùn tắc giao thông

## Vì sao thêm nhiều xe chưa tạo ùn tắc

- Xe được thêm bằng nút **Thêm xe tải** hoặc **Thêm ca-nô** sẽ đỗ ở kho. Xe
  chỉ chạy khi có SOS được điều phối tới nó.
- Nút **Gọi SOS** chọn các điểm còn trống khác nhau. Nhiều yêu cầu phân tán trên
  bản đồ không nhất thiết làm nhiều xe dùng chung một đoạn đường.
- Mô phỏng kẹt hiện tại phản ứng theo khoảng cách bám đuôi và xung đột tại nút
  giao; tốc độ tối đa không tự tạo ra ùn tắc nếu đường đang thông thoáng.

Một lần chạy `tests/test_balance_auto.tscn` với mạng đường cố định ghi nhận
276 giây chơi, 45 ô đường và **0.0%** thời gian xe ở trạng thái ùn. Đây là số
liệu của một ván thử, không phải bảo đảm cho mọi seed; tuy nhiên nó cho thấy
lưu lượng bình thường chưa đủ để kiểm tra cơ chế ùn tắc.

## Tạo lưu lượng dồn tuyến trong Debug

1. Mở bảng Debug bằng **F3** khi đang chơi.
2. Dùng **Thêm xe tải** để có xe rảnh và **SOS cùng tuyến** để tạo nhiều yêu
   cầu tại cùng một điểm xa nhất mà xe tải có thể tới trong vùng đang mở.
3. SOS cùng tuyến tự bổ sung tồn kho trong kho để phép thử không dừng vì thiếu
   hàng. Nó chỉ có trong bản debug và không thay đổi số SOS hay tốc độ của ván
   chơi thường.
4. Theo dõi **Xe chạy** và **Ùn** trong bảng. **Ùn** đếm xe mà bộ điều khiển
   giao thông hiện đánh dấu đang bám đuôi/chạy chậm, không phải tổng số xe trên
   bản đồ.

Nên bắt đầu với 8 SOS cùng tuyến và 8–12 xe tải. Tăng dần số SOS/xe nếu cần
quan sát hàng xe dài hơn. Nút **Gọi SOS** vẫn phù hợp để thử lưu lượng phân tán,
còn **SOS cùng tuyến** dành cho stress test có thể lặp lại.

## Cách cân bằng gameplay sau khi stress test

Không nên giảm tốc độ tối đa của mọi xe chỉ để tạo ùn tắc. Tốc độ cao làm xe
hoàn thành chuyến nhanh hơn, còn ùn tắc cần đủ xe đồng thời đi qua cùng một
đoạn hẹp hoặc cùng một nút giao. Sau khi xác nhận stress test tạo được hàng xe,
hãy cân bằng lưu lượng trong `autoload/config.gd` bằng nhịp sinh SOS, giới hạn
SOS đang hoạt động, mật độ nhà và năng lực đường/kho. Đánh giá bằng nhiều ván
`tests/test_balance_auto.tscn`, nhìn cả tỷ lệ ùn, SOS cứu được và SOS thất bại;
không tối ưu một chỉ số đơn lẻ.
