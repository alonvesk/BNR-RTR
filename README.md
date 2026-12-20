# Blades and Roses Ready to Raid (BNR RTR)

A guild raid planner addon for **World of Warcraft: Forever**, made for the guild **Blades N Roses** (usable by any guild).
Plan raids, collect sign-ups with gear, build the team, get confirmations and keep a raid history - all in game.

*Tiếng Việt ở bên dưới.*

## Install
- **Players:** install **BNR RTR** from CurseForge (CurseForge app). Open it with the minimap icon or `/rtr`.
- **From this page:** copy the `BNRRaid` folder into `World of Warcraft\_forever_\Interface\AddOns\`.

## Report a bug
Open an **Issue** (tab *Issues* > *New issue*) with:
1. the addon version (title bar of the window, e.g. `v1.1.10`);
2. what you did, what you expected, what happened;
3. the error text from BugSack / BugGrabber if there is one, and a screenshot if it helps.

## Help fix it
- Fork the repository, make your change, open a **Pull Request**. Every change is reviewed before it goes in.
- The addon runs on Forever's retail-based client (Lua 5.1 + WoW API). Guild messages use the prefix `BNRRaid`;
  a change must keep working with players still on the previous version.
- Test alone in game with the beta's `/rtr test` (fake raids and members, nothing sent to the guild).
- `main` holds the released version; the next version is worked on in its own branch.
- See `BNRRaid/CHANGELOG.md` for what changed in each version.

## License
Code: **GNU GPL v3** (see `LICENSE`) - you may read, change and share it; a copy or a changed version you share
must stay under the GPL with its source open. © alonvesk (Alon Vendetta, Blades N Roses).
Fonts in `BNRRaid/Media/Fonts` (Fira Sans, Playfair Display): **SIL Open Font License**, see the files next to them.

---

# Tiếng Việt

Addon lên lịch raid cho guild trong **World of Warcraft: Forever**, làm cho guild **Blades N Roses** (guild nào cũng dùng được).
Lên lịch raid, nhận đăng ký kèm đồ, chia team, xác nhận tham gia và lưu lịch sử raid - ngay trong game.

## Cài đặt
- **Người chơi:** cài **BNR RTR** từ CurseForge (app CurseForge). Mở bằng icon ở minimap hoặc gõ `/rtr`.
- **Từ trang này:** chép thư mục `BNRRaid` vào `World of Warcraft\_forever_\Interface\AddOns\`.

## Báo lỗi
Mở một **Issue** (tab *Issues* > *New issue*), ghi:
1. phiên bản addon (trên thanh tiêu đề cửa sổ, vd `v1.1.10`);
2. bạn đã làm gì, mong đợi gì, thực tế ra sao;
3. nội dung lỗi trong BugSack / BugGrabber nếu có, kèm hình chụp nếu cần.

## Phụ sửa lỗi
- Fork repo, sửa, rồi gửi **Pull Request**. Mọi thay đổi đều được xem trước khi nhận vào.
- Addon chạy trên client của Forever (Lua 5.1 + WoW API). Tin nhắn guild dùng prefix `BNRRaid`; thay đổi phải
  chạy được với người còn dùng bản trước.
- Thử một mình trong game bằng `/rtr test` của bản beta (raid và thành viên giả, không gửi gì cho guild).
- Nhánh `main` là bản đã phát hành; bản tiếp theo làm ở nhánh riêng.
- Xem `BNRRaid/CHANGELOG.md` để biết mỗi bản thay đổi gì.

## Giấy phép
Code: **GNU GPL v3** (xem `LICENSE`) - được xem, sửa và chia sẻ; bản sao hoặc bản sửa đem chia sẻ phải giữ GPL
và mở code. © alonvesk (Alon Vendetta, Blades N Roses).
Font trong `BNRRaid/Media/Fonts` (Fira Sans, Playfair Display): **SIL Open Font License**, xem file đi kèm.
