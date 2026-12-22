# PledgePay: spec ngắn

Ý tưởng: escrow USDC cho mua bán nhỏ qua Facebook/Telegram. Người mua gửi USDC vào cọc, người bán giao hàng, người mua bấm "đã nhận" thì tiền mới chuyển.

## Luồng
1. Người mua tạo cọc (ví người bán, số tiền, ghi chú, hạn giao hàng, thời gian kiểm hàng), gửi link cho người bán.
2. Người bán bấm "đã giao hàng" trước hạn.
3. Người mua bấm "đã nhận hàng" thì tiền về người bán. Im lặng quá thời gian kiểm hàng thì người bán tự nhận.

## Lối thoát
- Người bán không giao đúng hạn: người mua rút lại tiền.
- Người bán hoàn tiền chủ động bất cứ lúc nào.
- Khiếu nại: người mua mở trong thời gian kiểm hàng; người phân xử xử lý, quá 30 ngày thì chia đôi.
- Địa chỉ bị chặn USDC: khoản tiền ghi nhận để rút sau, không làm kẹt giao dịch.

## Cần kiểm tra khi build (đã kiểm)
- USDC trên Arc Testnet là ERC-20 6 chữ số thập phân tại 0x3600...0000 (đọc từ registry).
- Phí gas trả bằng USDC, nên chỉ hiển thị một số dư (ERC-20).

## Để sau
- Giao diện người phân xử, phí dịch vụ, mainnet, thông báo Telegram bot.
