# PledgePay

PledgePay là escrow USDC cho các giao dịch mua bán nhỏ qua Facebook hay Telegram. Người mua gửi USDC vào cọc, người bán giao hàng, người mua bấm "Đã nhận hàng" thì tiền mới chuyển cho người bán.

Built with [Arc Studio](https://studio.arc.io)

## Tính năng

- Người mua tạo cọc: nhập ví người bán, số tiền, ghi chú, hạn giao hàng và thời gian kiểm hàng.
- Gửi link giao dịch cho người bán qua Telegram hoặc sao chép để dán vào Facebook.
- Người bán bấm "Tôi đã giao hàng", người mua bấm "Đã nhận hàng" để trả tiền.
- Người bán không giao đúng hạn: người mua rút lại toàn bộ tiền.
- Người mua im lặng sau khi nhận hàng: người bán nhận tiền khi hết thời gian kiểm hàng.
- Khiếu nại: tiền bị giữ lại; nếu không ai giải quyết sau 30 ngày thì chia đôi.
- Người bán có thể chủ động hoàn tiền bất cứ lúc nào.

## Công nghệ

- React, Vite, TypeScript, Tailwind CSS
- wagmi, viem, ConnectKit (ví trình duyệt)
- Solidity 0.8.28 và Foundry (hợp đồng nằm trong `contracts/`)
- Mạng Arc Testnet, tiền USDC

## Phát triển

Yêu cầu: [Bun](https://bun.sh), [Foundry](https://book.getfoundry.sh), và một ví trình duyệt (ví dụ MetaMask).

```bash
bun install
bun run dev
```

Các lệnh khác:

```bash
bun run check            # lint và kiểm tra kiểu
bun run contracts:build  # biên dịch hợp đồng
bun run contracts:test   # chạy test hợp đồng
```

### Biến môi trường

| Tên | Mục đích |
|---|---|
| `VITE_VICOC_ADDRESS` | Địa chỉ hợp đồng PledgePay đã triển khai trên Arc Testnet |

Cần USDC test để thử. Trong Arc Studio, dùng nút "Get test USDC" ở thanh bên.

## Lưu ý

Đây là bản testnet. Ghi chú giao dịch hiển thị công khai trên chuỗi, đừng ghi số điện thoại hay địa chỉ nhà. Hợp đồng chưa qua kiểm toán độc lập, đừng dùng cho tiền thật.
