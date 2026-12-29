#!/usr/bin/env python3
"""Vá mã nguồn xiaozhi-esp32 thành firmware SEG AI cho mạch ES3C28P.

Cách dùng (trong thư mục xiaozhi-esp32 đã clone):
    python <repo>/firmware/patch.py source <repo>/firmware      # trước khi cấu hình
    python <repo>/firmware/patch.py emoji  <repo>/firmware      # sau "idf.py reconfigure"
"""
import os
import shutil
import sys
from pathlib import Path

BOARD_DIR = Path("main/boards/quandong/esp32-s3-spi-2.8")

# Cảm xúc của xiaozhi  ->  ảnh Nana (firmware/nana/<tên>.png)
EMOTION_TO_NANA = {
    "neutral": "binh_thuong",
    "relaxed": "binh_thuong",
    "happy": "vui",
    "winking": "vui",
    "confident": "vui",
    "delicious": "vui",
    "cool": "chao",
    "laughing": "cuoi_lon",
    "funny": "cuoi_lon",
    "silly": "cuoi_lon",
    "loving": "an_mung",
    "kissy": "an_mung",
    "sad": "buon",
    "crying": "buon",
    "angry": "lo_lang",
    "embarrassed": "lo_lang",
    "surprised": "ngac_nhien",
    "shocked": "ngac_nhien",
    "thinking": "suy_nghi",
    "confused": "suy_nghi",
    "sleepy": "ngu",
}


def replace_once(path: Path, old: str, new: str) -> None:
    text = path.read_text(encoding="utf-8")
    if new in text:
        return
    if text.count(old) != 1:
        sys.exit(f"[patch] Không tìm thấy đúng 1 chỗ cần vá trong {path}: {old[:60]!r}")
    path.write_text(text.replace(old, new), encoding="utf-8")
    print(f"[patch] {path}")


def patch_source(fw: Path) -> None:
    # 1. Board ES3C28P của SEG (cảm ứng, nhiệm vụ, màu SEG).
    for f in BOARD_DIR.glob("*.cc"):
        f.unlink()
    shutil.copy(fw / "board" / "quandong_s3_dev_board.cc", BOARD_DIR / "quandong_s3_dev_board.cc")
    shutil.copy(fw / "board" / "config.h", BOARD_DIR / "config.h")
    # Tên loại mạch riêng: server OTA không tìm thấy firmware gốc cùng loại nên
    # không tự "nâng cấp" đè mất firmware SEG.
    (BOARD_DIR / "config.json").write_text(
        '{\n  "manufacturer": "seg",\n  "type": "seg-es3c28p",\n  "target": "esp32s3",\n'
        '  "builds": [{"name": "seg-es3c28p", "sdkconfig_append": []}]\n}\n',
        encoding="utf-8",
    )
    print(f"[patch] board -> {BOARD_DIR}")

    # 2. Mỗi nhiệm vụ một Device-Id (MAC ảo) riêng => gắn được vào agent riêng.
    si = Path("main/system_info.cc")
    replace_once(si, '#include "system_info.h"\n', '#include "system_info.h"\n#include "settings.h"\n')
    replace_once(
        si,
        """    esp_read_mac(mac, ESP_MAC_WIFI_STA);
#endif
    char mac_str[18];""",
        """    esp_read_mac(mac, ESP_MAC_WIFI_STA);
#endif
    {
        // SEG AI: nhiệm vụ > 0 dùng MAC ảo riêng (xem board ES3C28P).
        Settings seg("seg", false);
        int m = seg.GetInt("mission", 0);
        if (m > 0 && m < 16) {
            mac[0] |= 0x02;  // địa chỉ "locally administered"
            mac[5] ^= (uint8_t)(m * 0x11);
        }
    }
    char mac_str[18];""",
    )

    # 3. UUID (Client-Id) riêng cho từng nhiệm vụ.
    bd = Path("main/boards/common/board.cc")
    replace_once(
        bd,
        """    Settings settings("board", true);
    uuid_ = settings.GetString("uuid");
    if (uuid_.empty()) {
        uuid_ = GenerateUuid();
        settings.SetString("uuid", uuid_);
    }""",
        """    Settings settings("board", true);
    // SEG AI: mỗi nhiệm vụ một UUID riêng.
    std::string uuid_key = "uuid";
    {
        Settings seg("seg", false);
        int m = seg.GetInt("mission", 0);
        if (m > 0 && m < 16) uuid_key = "uuid_m" + std::to_string(m);
    }
    uuid_ = settings.GetString(uuid_key);
    if (uuid_.empty()) {
        uuid_ = GenerateUuid();
        settings.SetString(uuid_key, uuid_);
    }""",
    )


def patch_emoji(fw: Path) -> None:
    """Thay bộ emoji noto-color-emoji_128 bằng biểu cảm Nana (cùng tên file)."""
    dirs = [p for p in Path("managed_components").rglob("noto-color-emoji_128") if p.is_dir()]
    if not dirs:
        sys.exit("[patch] Không tìm thấy thư mục noto-color-emoji_128 trong managed_components")
    nana = fw / "nana"
    for d in dirs:
        names = sorted(f.stem for f in d.glob("*.png"))
        print(f"[patch] {d}: {len(names)} emoji: {', '.join(names)}")
        for name in names:
            face = EMOTION_TO_NANA.get(name, "binh_thuong")
            shutil.copy(nana / f"{face}.png", d / f"{name}.png")
        # Thêm các cảm xúc còn thiếu (nếu bộ gốc không có).
        for name, face in EMOTION_TO_NANA.items():
            target = d / f"{name}.png"
            if not target.exists():
                shutil.copy(nana / f"{face}.png", target)


if __name__ == "__main__":
    if len(sys.argv) != 3 or sys.argv[1] not in ("source", "emoji"):
        sys.exit(__doc__)
    fw_dir = Path(sys.argv[2]).resolve()
    if sys.argv[1] == "source":
        patch_source(fw_dir)
    else:
        patch_emoji(fw_dir)
