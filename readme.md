# Hangeul Ink

Ứng dụng native cho **macOS** và iPad để viết chữ Hàn bằng Apple Pencil/Apple Pencil Pro, nhận dạng chữ ngay trên thiết bị và tự động hỏi GPT theo mẫu:

```text
<chữ được nhận dạng> trong tiếng Hàn là gì?
```

Giao diện dùng màu pastel solid, không gradient và không có tiêu đề phụ.

## Chạy trên Mac và viết bằng Apple Pencil qua màn hình iPad

App chạy trực tiếp trên macOS 14 trở lên, không cần simulator hay Apple Developer account:

```sh
make mac-run
```

Lệnh này build target `KoreanInkMac` và mở **Hangeul Ink.app** (nằm ở `.build/DerivedData/Build/Products/Debug/`, có thể kéo vào `/Applications`). Trong Xcode: chọn scheme **KoreanInkMac**, đích **My Mac**, nhấn **⌘R**. API key lấy từ `.env` (`make configure`) hoặc nhập trong nút bánh răng.

Viết bằng Apple Pencil:

1. Nối iPad làm màn hình phụ bằng **Sidecar**: Control Center › **Screen Mirroring** (Phản chiếu màn hình) › chọn iPad, hoặc System Settings › Displays › **+**. Mac và iPad phải cùng Apple ID, bật Wi-Fi/Bluetooth hoặc cắm cáp.
2. Kéo cửa sổ Hangeul Ink sang màn hình iPad (hoặc rê chuột vào nút xanh của cửa sổ › **Move to iPad**).
3. Viết thẳng vào các ô bằng Apple Pencil. Nét đậm nhạt theo lực nhấn; chạm Pencil vào nút **Tẩy**, **Hoàn tác**, **Xóa**, **+**/**−** như bấm chuột.

Không có iPad vẫn viết được bằng chuột hoặc trackpad (giữ nút trái và kéo). Ngón tay trên màn hình iPad không vẽ được, vì Sidecar chỉ chuyển Pencil thành con trỏ.

Khác với bản iPad: macOS không có `PKCanvasView`, nên ô viết là `MacInkCanvasView` (AppKit) tự thu nét rồi lưu thành `PKDrawing`, dùng chung toàn bộ phần dựng ảnh và nhận dạng. Nút **Tẩy** trên Mac xóa cả nét bị chạm thay vì cắt một phần nét.

Khi ổ đĩa gần đầy, macOS dọn `~/Library/Caches` và xóa cả model nhận dạng chữ mà Vision đã biên dịch cho app; Vision trong tiến trình đang chạy sẽ lỗi mãi (`E5RT … Code 13`, "The operation couldn't be completed"). App Mac tự xử lý: khi gặp lỗi này nó chuyển sang nhận dạng bằng một tiến trình phụ (chính app với cờ `--ocr-worker`, xem `OCRWorker.swift`) và khởi động lại tiến trình đó mỗi lần cache bị dọn.

App Mac ký kiểu "Sign to Run Locally". Nếu lưu API key trong Keychain rồi build lại, macOS có thể hỏi mật khẩu để cho bản build mới đọc khóa; chọn **Always Allow**, hoặc dùng `.env` để khỏi bị hỏi.

## Tính năng

- Bảng viết PencilKit tối ưu cho Apple Pencil; simulator vẫn cho phép vẽ bằng chuột.
- Lưới ô vuông, mỗi ô viết một âm tiết: mặc định 4 ô, thêm/bớt ô tùy ý, ô để trống được bỏ qua khi nhận dạng.
- Nhận dạng hoàn toàn trên máy bằng Vision OCR `ko-KR` (GPT chỉ dùng để trả lời câu hỏi): các ô có nét được ghép sát thành một từ, chuẩn hóa về cỡ chữ Vision đọc tốt (dòng cao 48–96 px, nét đủ đậm, lề rộng), từ ngắn được lặp ba lần theo hàng ngang, rồi bỏ phiếu giữa các phiên bản. Nếu số âm tiết đọc được không khớp số ô đã viết, app đọc lại từng ô.
- Debounce nhận dạng, chống kết quả OCR cũ ghi đè và không gửi lại cùng một nội dung tự động.
- Tự động gọi OpenAI Responses API sau khi người dùng dừng viết; có thể tắt chế độ tự động.
- Cho sửa kết quả OCR trước khi hỏi lại thủ công.
- Từ điển cá nhân: bấm **Thêm vào từ điển** trên câu trả lời để lưu từ vừa tra (bấm lại **Đã lưu** để bỏ). Nút **Từ điển** ở góc trên mở danh sách từ đã lưu, có ô tìm theo từ hoặc nghĩa; chạm vào một từ để xem lại câu trả lời, sao chép hoặc xóa. Dữ liệu nằm trong `Application Support/<bundle id>/dictionary.json` trên máy.
- Cửa sổ nhỏ (tối thiểu 460×520): thanh công cụ tự rút về dạng biểu tượng thay vì cuộn ngang, lề thu gọn; ở bố cục hai cột, phần trống dưới khung viết hiện các từ đã lưu.
- API key cá nhân lưu trong Keychain; `.env` được hỗ trợ cho cấu hình phát triển.
- Model mặc định `gpt-5.6-sol`, kèm preset `gpt-5.6-terra`, `gpt-5.6-luna` và ô nhập model tùy chỉnh.
- Hỗ trợ xoay ngang/dọc và iPad Split View.

## Yêu cầu

- macOS với Xcode đầy đủ và iOS 17 SDK trở lên.
- iPadOS 17 trở lên.
- XcodeGen (`brew install xcodegen`) nếu cần tạo lại project.
- OpenAI API key thuộc project cá nhân.

## Chạy ứng dụng

1. Tạo cấu hình cá nhân:

   ```sh
   cp .env.example .env
   ```

2. Điền khóa và model vào `.env`:

   ```dotenv
   OPENAI_API_KEY=your-project-api-key
   OPENAI_MODEL=gpt-5.6-sol
   ```

3. Chuyển `.env` thành build settings Debug:

   ```sh
   make configure
   ```

   Project `.xcodeproj` đã có sẵn. Chỉ chạy `make project` khi bạn muốn tạo lại project từ `project.yml`.

4. Mở `KoreanInk.xcodeproj`, chọn Signing Team trong target `KoreanInk`, chọn iPad rồi Run.

Bạn cũng có thể bỏ qua bước cấu hình `.env`, chạy app và nhập API key trong nút bánh răng. Khóa nhập trong app được lưu bằng Keychain với chế độ chỉ dùng trên thiết bị hiện tại. Cấu hình Release không đọc `Secrets.xcconfig`, nhờ đó archive không vô tình đóng gói khóa từ `.env`.

## Test không cần Xcode

Chỉ cần Command Line Tools (`xcode-select --install`), không cần Xcode hay iOS Simulator:

```sh
make test
```

`Package.swift` biên dịch phần không phụ thuộc giao diện thành gói `KoreanInkCore` cho macOS và chạy `KoreanInkTests` trên đó:

| Thành phần | Kiểm tra gì |
|---|---|
| `PromptBuilder`, `OpenAIModels` | Tạo câu hỏi, chuẩn hóa Hangul, encode/decode Responses API |
| `OpenAIClient` | Request gửi đi và mọi nhánh lỗi (401, incomplete, refusal, mất mạng…) qua `URLProtocol` giả, không gọi OpenAI thật |
| `KeychainStore`, `AppSettings` | Lưu/đọc/xóa key trong Keychain của macOS (service ngẫu nhiên, tự dọn), lưu model và chế độ tự động |
| `KoreanOCRService` | Vision OCR thật với ảnh chữ Hàn in; bỏ phiếu giữa các phiên bản ảnh; 30 từ viết tay giả lập (`StickHangul`) viết liền và viết theo ô |
| `DrawingRasterizer` | Nét PencilKit → ảnh nền trắng, cắt sát nét, giới hạn 2400 px; tách dòng; ghép các ô thành một dòng; ảnh chuẩn hóa cho Vision |
| `InkStrokeBuilder`, `InkEraser`, `PencilCanvasController` | Mẫu bút và lực nhấn → `PKStroke`, tẩy theo nét, hoàn tác/xóa/co giãn theo ô |
| `MacInkCanvasView` | Sự kiện chuột/bút giả lập → nét đúng tọa độ, tẩy, vẽ mực đen trên nền trắng, và viết "가나다" qua khung viết rồi nhận dạng bằng Vision |
| `DictionaryStore` | Lưu/đọc lại từ điển từ file JSON, thay từ trùng, tìm theo từ hoặc nghĩa, giữ lại file hỏng |
| `WorkspaceViewModel` | Luồng viết theo ô → nhận dạng (bỏ ô trống) → tự hỏi GPT, hủy kết quả cũ, báo lỗi |

Lưu ý:

- Dùng `make test` thay cho `swift test` trần: với Command Line Tools, `swift test` không tự tìm thấy plugin macro của Swift Testing và báo `plugin for module 'TestingMacros' not found`. Makefile tự thêm `-plugin-path` khi cần.
- Nhánh UIKit mà bản iPad dùng (`DrawingRasterizer`, `PencilCanvasView` với `PKCanvasView`) chỉ kiểm tra được trên simulator hoặc iPad thật. Lực nhấn thật của Pencil qua Sidecar chỉ kiểm tra được bằng tay.
- Kết quả OCR phụ thuộc phiên bản Vision của macOS, nên test OCR có thể cần chỉnh khi nâng cấp hệ điều hành.
- Thêm file test mới thì chạy `make project` (XcodeGen, không cần Xcode) để file có mặt trong `KoreanInk.xcodeproj`.

## Chạy thử trên iPad Simulator (macOS) trước khi cài lên iPad

Nên kiểm tra toàn bộ luồng (viết → nhận dạng → hỏi GPT → cài đặt) trên simulator trước. Simulator không cần Apple Developer account hay ký mã.

### Bước 1. Cài Xcode đầy đủ

Command Line Tools (`xcode-select --install`) **không đủ** để chạy app: không có iOS SDK và Simulator. Riêng phần logic vẫn test được, xem [Test không cần Xcode](#test-không-cần-xcode).

1. Cài **Xcode** từ Mac App Store (hoặc https://developer.apple.com/download/).
2. Mở Xcode một lần, đồng ý license và để Xcode cài thêm thành phần.
3. Trỏ công cụ dòng lệnh sang Xcode:

   ```sh
   sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
   sudo xcodebuild -license accept
   xcodebuild -version          # phải in ra phiên bản Xcode
   ```

4. Tải iOS Simulator runtime nếu chưa có: **Xcode › Settings › Components** (bản cũ: *Platforms*) › bấm tải **iOS**. Hoặc dùng lệnh:

   ```sh
   xcodebuild -downloadPlatform iOS
   ```

5. Kiểm tra đã có iPad simulator:

   ```sh
   make sim-list
   ```

   Nếu danh sách trống, vào **Window › Devices and Simulators › Simulators › +**, chọn một iPad (ví dụ *iPad Pro 13-inch*) với iOS 17 trở lên.

### Bước 2. Cấu hình API key (tùy chọn)

Làm theo mục [Chạy ứng dụng](#chạy-ứng-dụng) bước 1–3 (`.env` + `make configure`). Có thể bỏ qua và nhập key trong app ở Bước 5.

### Bước 3. Chạy unit test

```sh
make sim-test
```

Lệnh tự chọn một iPad simulator, build bản Debug không ký mã và chạy `KoreanInkTests` (prompt builder, parser Responses API). Kết quả cuối phải là `** TEST SUCCEEDED **`.

Chọn simulator cụ thể bằng tên hoặc UDID lấy từ `make sim-list`:

```sh
SIMULATOR="iPad Air 11-inch (M3)" make sim-test
```

Trong Xcode: mở `KoreanInk.xcodeproj`, chọn scheme **KoreanInk** và một iPad simulator trên thanh công cụ, nhấn **⌘U**.

Các test này cũng chạy được trên macOS mà không cần simulator bằng `make test`, xem [Test không cần Xcode](#test-không-cần-xcode).

### Bước 4. Build và mở app trên simulator

```sh
make sim-run
```

Script sẽ build, bật Simulator, cài và mở **Hangeul Ink**. Trong Xcode: chọn iPad simulator rồi nhấn **⌘R** (không cần chọn Signing Team khi chạy simulator).

### Bước 5. Kịch bản kiểm thử thủ công

Trên simulator, `drawingPolicy` là `.anyInput` nên có thể viết bằng chuột/trackpad (kéo giữ chuột trái). Trên iPad thật chỉ Apple Pencil vẽ được.

| # | Thao tác | Kết quả mong đợi |
|---|----------|------------------|
| 1 | Mở app lần đầu, chưa có key | Giao diện pastel, khung viết trắng, không crash |
| 2 | Bấm ⚙︎ › nhập API key › chọn model › **Lưu cài đặt** | Sheet đóng; mở lại vẫn thấy key (Keychain) |
| 3 | Viết mỗi âm tiết vào một ô (ví dụ `사` `랑`, hoặc chỉ `물`), để trống các ô còn lại, dừng ~1 giây | Hiện "Đang nhận dạng", ô kết quả có chữ Hàn, ô trống không ảnh hưởng |
| 3b | Viết vào ô 1 và ô 3, bỏ trống ô 2 | Kết quả là hai âm tiết liền nhau |
| 3c | Bấm **+** để thêm ô, viết từ 5 âm tiết (`안녕하세요`); bấm **−** | Ô mới xuống hàng thứ hai; **−** bỏ ô cuối và chỉ bấm được khi có hơn 4 ô |
| 4 | Chế độ Tự động bật | Tự gửi `<chữ> trong tiếng Hàn là gì?` và hiện câu trả lời tiếng Việt |
| 5 | Sửa chữ trong ô kết quả, nhấn Return hoặc nút ↑ | Gửi lại câu hỏi với chữ đã sửa |
| 5b | Khi có câu trả lời, bấm **Thêm vào từ điển**; mở **Từ điển**, chạm vào từ | Nút đổi thành **Đã lưu**; từ hiện trong danh sách, mở ra thấy lại câu trả lời; thoát app mở lại vẫn còn |
| 6 | Nút **Tẩy**, **Hoàn tác**, **Xóa** | Tẩy nét, hoàn tác nét cuối (ở bất kỳ ô nào), xóa sạch các ô, đưa lưới về 4 ô và xóa kết quả |
| 7 | Tắt "Tự động hỏi" trong Cài đặt | Chỉ nhận dạng, không tự gọi GPT; bấm ↑ để hỏi |
| 8 | Nhập key sai | Thông báo lỗi `OpenAI trả về lỗi 401 …`, app không crash |
| 9 | Ngắt mạng Mac rồi hỏi | Thông báo lỗi mạng, bấm ✕ để đóng |
| 10 | Xoay simulator **⌘←/⌘→** | Ngang: 2 cột; dọc: 1 cột cuộn được; nét đã viết co giãn theo ô, không bị cắt |
| 11 | Bật Dark Mode (**⇧⌘A** hoặc Features › Toggle Appearance) rồi viết | Vẫn giao diện sáng, nhận dạng vẫn đúng |
| 12 | Split View: Simulator có thể không hỗ trợ đầy đủ; kiểm tra trên iPad thật | — |

Mẹo khi viết bằng chuột: viết mỗi âm tiết to gần kín ô, nét liền mạch. OCR viết tay bằng chuột kém hơn Apple Pencil, nên kết quả sai đôi chút trên simulator là bình thường; có thể sửa trong ô kết quả để kiểm tra phần GPT.

### Xử lý sự cố simulator

- **`xcodebuild requires Xcode, but active developer directory … CommandLineTools`**: chạy lại lệnh `xcode-select -s` ở Bước 1.
- **`Unable to find a destination matching …`**: chưa tải iOS runtime hoặc tên simulator sai; chạy `make sim-list` và dùng đúng tên/UDID.
- **Không đổi được API key từ `.env`**: key nhập trong app (Keychain) được ưu tiên hơn `.env`. Xóa trống ô API key trong Cài đặt rồi Lưu, hoặc reset simulator: `xcrun simctl erase <UDID>` (simulator phải đang tắt).
- **Báo "Thiết bị này chưa hỗ trợ nhận dạng tiếng Hàn"**: runtime iOS quá cũ; dùng simulator iOS 17 trở lên.
- **OCR luôn trả về rỗng hoặc báo lỗi Vision trên simulator**: một số bản Xcode/simulator chạy Vision không ổn định. Sửa chữ thủ công trong ô kết quả để kiểm tra phần còn lại, và kiểm chứng OCR trên iPad thật.
- **Xem log**: trong Xcode mở Debug area (**⇧⌘Y**) khi chạy bằng ⌘R.

## Cài lên iPad thật (bản iPad độc lập)

Chuẩn bị một lần:

1. **Apple ID trong Xcode:** Xcode › Settings › Accounts › **+** › đăng nhập Apple ID (miễn phí cũng được).
2. **iPad:** cắm cáp vào Mac, chọn **Tin cậy**; bật **Cài đặt › Quyền riêng tư & Bảo mật › Chế độ nhà phát triển** rồi khởi động lại iPad.
3. **API key (tùy chọn):** điền `.env` rồi chạy `make configure` để nhúng key vào bản Debug. Bỏ qua thì nhập key trong app (nút bánh răng).

Cài app:

4. `open KoreanInk.xcodeproj` › target **KoreanInk** › **Signing & Capabilities** › chọn **Team**. Nếu báo bundle ID đã bị dùng, đổi `com.koreanink.handwriting` thành tên riêng, ví dụ `com.<tên-bạn>.koreanink`.
5. Chọn iPad trên thanh công cụ rồi nhấn **⌘R**.
6. Lần đầu mở app, nếu iPad báo nhà phát triển chưa tin cậy: **Cài đặt › Cài đặt chung › VPN & Quản lý thiết bị** › tin cậy Apple ID của bạn.

Những lần sau chỉ cần cắm iPad và nhấn **⌘R**, hoặc cài bằng dòng lệnh (thay `<TEAM_ID>` và tên iPad lấy từ `xcrun devicectl list devices`):

```sh
xcodebuild -project KoreanInk.xcodeproj -scheme KoreanInk -configuration Debug \
    -destination 'generic/platform=iOS' -derivedDataPath .build/DerivedData \
    -allowProvisioningUpdates DEVELOPMENT_TEAM=<TEAM_ID> build
xcrun devicectl device install app --device "<tên iPad>" \
    .build/DerivedData/Build/Products/Debug-iphoneos/KoreanInk.app
```

Lưu ý:

- Apple ID miễn phí: app hết hạn sau 7 ngày, cắm iPad và Run lại. Tài khoản Apple Developer trả phí: 1 năm, và có thể phát qua TestFlight bằng **Product › Archive**.
- Bản Archive dùng cấu hình Release nên không nhúng key từ `.env`; nhập key trong app.
- `make project` tạo lại project từ `project.yml` và xóa Team đã chọn trong Xcode. Muốn giữ, điền Team ID vào `DEVELOPMENT_TEAM` trong `project.yml`.
- Apple Pencil và chất lượng nhận dạng chữ viết tay chỉ kiểm thử được trên iPad thật.

## Bảo mật API key

`make configure` đưa API key vào build settings Debug và cuối cùng vào app Debug, nên chỉ phù hợp với phát triển app cá nhân/prototype. Keychain bảo vệ khóa khi lưu trên thiết bị nhưng không biến client mobile thành nơi giữ secret tuyệt đối. Release không nhúng khóa từ `.env`; nếu phát hành App Store hoặc cho nhiều người dùng, hãy để iPad gọi backend riêng và giữ OpenAI API key ở backend.

`.env` và `Config/Secrets.xcconfig` đã được loại khỏi Git.
