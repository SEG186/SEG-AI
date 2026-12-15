# SEG AI – Trợ lý AI lễ tân (nhân vật Capy)

App Android/iOS cho quầy lễ tân **Anh Ngữ Hướng Dương**: các bé bấm nút và nói chuyện tiếng Anh với **Capy**. Phần "não" chạy trên **Xiaozhi AI** (xiaozhi.me).

## Capy có những màn hình nào

| Trạng thái | Biểu cảm |
|---|---|
| Chờ | Vẫy tay chào |
| Không ai dùng 2 phút | Ngủ gật (chạm vào Capy hoặc bấm nút để đánh thức) |
| Đang nghe | Bình thường + vòng xanh |
| Đang nghĩ | Suy nghĩ |
| Đang nói | Nhép miệng theo giọng (noi_khep / noi_mo); đổi sang Cười lớn, Vui, Ngạc nhiên, Buồn theo cảm xúc AI gửi về |
| Khen bé | Ăn mừng + cộng ngôi sao |
| Chưa nghe rõ, mất mạng | Lo lắng |

Capy nói xong thì tự nghe tiếp. Nếu bé im 12 giây, Capy hiện "Chưa nghe rõ"; không ai bấm thì 5 giây sau quay về màn hình chờ.

---


## Nhân vật & Nhiệm vụ

Ở màn hình chờ có 2 nút dưới nút xanh:

- **Nhân vật**: đổi hình và tên nhân vật (Capy, và các nhân vật thêm sau). Chỉ đổi giao diện, không đổi AI.
- **Nhiệm vụ**: đổi vai trò của AI: *Bạn nhỏ trò chuyện*, *Giáo viên tiếng Anh*, *Tư vấn khoá học*, *Luyện nói KET/PET/IELTS*.

**Cài đặt mỗi nhiệm vụ một lần trên xiaozhi.me:**

1. Trong Console, tạo một agent cho mỗi nhiệm vụ, ví dụ "SEG - Giáo viên tiếng Anh". Trong *Configure Role*, dán prompt gợi ý: giữ 3 giây vào logo trung tâm rồi bấm **Copy prompt**. Chọn ngôn ngữ và giọng đọc phù hợp, bấm Save.
2. Trên tablet, chọn nhiệm vụ đó. App hiện **mã 6 số mới** (mỗi nhiệm vụ có mã máy riêng).
3. Trong agent vừa tạo, bấm **Thêm thiết bị** rồi nhập mã. Từ đó trở đi, chọn nhiệm vụ nào thì AI nói theo agent đó.

**Thêm nhân vật mới:** gửi bộ PNG (tên file theo bảng biểu cảm) cho Claude. Hoặc tự làm: bỏ ảnh vào `assets/characters/<tên>/`, thêm dòng vào `pubspec.yaml` và `lib/models/character.dart`.

## 1. Đưa code lên GitHub (làm một lần)

1. Vào https://github.com/new và tạo repo tên `capy-seg`. Chọn **Private**, không tích thêm file README.
2. Trong repo vừa tạo, bấm **uploading an existing file**.
3. Giải nén file zip, rồi **kéo thả 2 lần** (GitHub chỉ nhận tối đa 100 file mỗi lần):
   - **Lần 1:** chọn tất cả file và thư mục **trừ** thư mục `ios`. Nhớ có cả thư mục `.github` và file `.gitignore`. Trên Windows, nếu không thấy 2 mục này thì bật *View → Hidden items*. Bấm **Commit changes**.
   - **Lần 2:** bấm *Add file → Upload files*, kéo thư mục `ios` vào, rồi bấm **Commit changes**.

## 2. Lấy file APK

1. Vào tab **Actions** của repo. GitHub tự build sau mỗi lần upload, mất khoảng 8–12 phút.
2. Khi build có dấu ✅ xanh, bấm vào lần build đó. Kéo xuống mục **Artifacts** và tải **Capy-SEG-android** về (file .zip, bên trong là `Capy-SEG.apk`).
3. Nếu có dấu ❌ đỏ: bấm vào bước bị lỗi, copy đoạn lỗi gửi lại cho Claude để sửa.

## 3. Cài lên tablet hoặc điện thoại Android

1. Chép `Capy-SEG.apk` vào máy (qua Zalo, Google Drive hoặc cáp USB) rồi mở file.
2. Nếu máy hỏi thì cho phép **cài ứng dụng từ nguồn không xác định**.
3. Mở app và **cho phép dùng micro**.

## 4. Kích hoạt trên xiaozhi.me

1. Lần đầu mở, Capy hiện **mã 6 số**.
2. Trên máy tính, vào https://xiaozhi.me → **Console** → **Thêm thiết bị**, rồi nhập mã đó.
3. Capy tự chuyển sang màn hình chờ. Từ đây có thể chỉnh giọng nói, mô hình AI và **prompt nhân vật** ngay trên xiaozhi.me mà không cần sửa app.

Gợi ý prompt nhân vật:

> Bạn là Capy, chú chuột lang nước dễ thương của trung tâm Anh Ngữ Hướng Dương. Bạn trò chuyện tiếng Anh với trẻ 5–12 tuổi đang chờ ở sảnh. Nói câu ngắn, đơn giản, vui vẻ. Khen bé thường xuyên bằng "Great job!" hoặc "Well done!". Khi bé không hiểu thì giải thích lại bằng tiếng Việt. Thỉnh thoảng đố bé một từ vựng tiếng Anh.

Mẹo: khi AI nói "Great job", "Well done", "Excellent", "Tuyệt vời"..., app tự cộng **ngôi sao** cho bé và Capy đổi sang hình ăn mừng.

## 5. Để máy ở quầy lễ tân (kiosk)

- Màn hình luôn sáng khi app đang mở, và app tự ẩn thanh trạng thái.
- **Ghim app** để các bé không thoát ra được: vào *Cài đặt → Bảo mật → Ghim ứng dụng* (tên mục khác nhau tuỳ hãng máy). Bật lên, mở Capy, vào màn hình đa nhiệm và chọn **Ghim**.
- Cắm sạc liên tục. Nên dùng loa ngoài nhỏ nếu sảnh ồn.

## 6. Cài đặt ẩn (cho nhân viên)

**Giữ ngón tay 3 giây** lên logo trung tâm ở góc trên để mở. Trong đó có thể:

- Xem mã máy.
- Đổi **địa chỉ OTA** nếu sau này tự host `xiaozhi-esp32-server` trên NAS, ví dụ `http://192.168.1.10:8003/xiaozhi/ota/`.
- **Đặt lại mã máy** để kích hoạt lại từ đầu.

## 7. iPhone / iPad

Vào **Actions → Build Capy SEG → Run workflow** và tích **Build thêm bản iOS**. Bản này chưa được ký, nên muốn cài phải có máy Mac (Xcode, hoặc công cụ như Sideloadly) và Apple ID. Muốn cài lâu dài thì cần tài khoản Apple Developer (99 USD/năm).

## 8. Chạy trên Windows

1. Vào tab **Actions**, chọn lần build mới nhất, tải **SEG-AI-windows** về.
2. Giải nén ra thư mục `SEG AI`, bấm đúp `SEG_AI.exe` (không cần cài đặt). Nếu Windows hiện cảnh báo SmartScreen, bấm *More info → Run anyway*.
3. Cho phép micro nếu Windows hỏi: *Settings → Privacy & security → Microphone*, bật "Let desktop apps access your microphone".
4. Lần đầu mở, app hiện mã 6 số như trên tablet. Máy Windows có mã máy riêng, nên phải thêm thiết bị trên xiaozhi.me.
5. Muốn máy chỉ chạy mỗi app này (kiosk), dùng **Assigned Access** của Windows hoặc cho `SEG_AI.exe` chạy cùng Windows (bỏ shortcut vào thư mục `shell:startup`).

### Máy tính 2 màn hình (1 màn nhân viên, 1 màn cảm ứng cho học sinh)

- App tự mở **toàn màn hình trên màn hình phụ**. Muốn đổi màn hình: giữ 3 giây vào logo trung tâm, vào mục **Máy tính (Windows)** và chọn màn hình.
- **Không giành bàn phím**: học sinh chạm vào app không làm mất chỗ đang gõ của nhân viên ở màn hình kia.
- Thoát app: Cài đặt ẩn → **Thoát app**.
- Nếu chạm vào màn cảm ứng mà con trỏ lại nhảy sang màn kia: vào *Control Panel → Tablet PC Settings → Setup…*, chọn *Touch input*, rồi làm theo hướng dẫn (bấm Enter ở màn không cảm ứng, chạm vào màn cảm ứng).

## Chơi với nhân vật (kiểu Talking Tom)

Ở màn hình chờ, bé có thể:

| Thao tác | Nhân vật |
|---|---|
| Chạm vào đầu | Giật mình "Ouch!" |
| Chạm vào bụng | Cười khúc khích, lắc người "Hee hee! That tickles!" |
| Chạm vào chân / vuốt lên | Nhảy "Boing!" |
| Giữ ngón tay (vuốt ve) | Vui, tim bay lên "I love you!" |
| Vuốt ngang | Xoay vòng "Whoa!" |
| Chạm nhanh 3 lần | Nhảy ăn mừng, pháo giấy "Yay!" |
| Chạm khi đang ngủ | Ngáp, thức dậy |

**Nhiệm vụ "Nhại giọng vui"**: bé nói gì, nhân vật nhại lại bằng giọng cao ngộ nghĩnh, có nhép miệng. Chạy ngay trên máy, không cần mạng hay xiaozhi.me.

---

## Cấu trúc code

```
lib/
  main.dart                 khởi động, chế độ kiosk
  config.dart               địa chỉ server, thời gian chờ
  services/
    capy_session.dart       trạng thái Capy + giao thức Xiaozhi (WebSocket)
    ota_client.dart         lấy địa chỉ server, mã kích hoạt
    audio_engine.dart       micro → Opus, Opus → loa
    device_identity.dart    mã máy
  ui/
    home_screen.dart        giao diện chính (dọc và ngang)
    capy_mascot.dart        Capy và chuyển động
    settings_sheet.dart     cài đặt ẩn
assets/capy/                8 biểu cảm Capy SEG
```

Phần cấu hình Android/iOS dựa trên dự án mã nguồn mở [xiaozhi-android-client](https://github.com/TOM88812/xiaozhi-android-client) (giấy phép Apache-2.0). Font Baloo 2 dùng giấy phép SIL OFL (xem `assets/fonts/OFL.txt`).
