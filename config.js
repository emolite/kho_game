// Điền thông tin project Supabase của bạn (Project Settings > API).
// "anonKey" (hoặc "publishable key") là khoá công khai, để ở đây an toàn.
// KHÔNG BAO GIỜ dán "service_role" / "secret" key vào đây.
window.KHO_CONFIG = {
  url: 'https://mdhvgyxfdvijfxrndikk.supabase.co',
  anonKey: 'sb_publishable_X4Z4jyOwv1QmM5O04rBQ_A_sp2FZKbj',

  // ----- Thanh toán mở khoá link (ai vào web cũng thấy các thông tin này) -----
  // Mã QR VietQR tự tạo kèm số tiền + nội dung chuyển khoản, quét bằng app ngân hàng nào cũng được.
  bank: {
    id: 'VCB',       // mã ngân hàng, VD: 'MB', 'VCB' (Vietcombank), 'TCB' (Techcombank), 'ACB', 'TPB', 'VPB', 'BIDV', 'ICB' (VietinBank)
    account: '1060259437',  // số tài khoản
    name: 'VU QUOC BAO',     // tên chủ tài khoản, VIẾT HOA KHÔNG DẤU, VD: 'NGUYEN VAN A'
  },  // ghi chú thêm (tuỳ chọn), VD: 'Duyệt trong vòng 30 phút (8h–23h)'
  contact: '',    // link liên hệ bạn (Zalo / Facebook / Telegram), để '' nếu không dùng
};
