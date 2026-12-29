// SEG AI – firmware cho mạch LCD wiki ES3C28P (ESP32-S3, màn 2.8" 320x240, cảm ứng FT6336G).
// Dựa trên board quandong/esp32-s3-spi-2.8 của xiaozhi-esp32, thêm:
//  - Cảm ứng: chạm để nói / dừng, vuốt trái-phải để đổi nhiệm vụ.
//  - 5 nhiệm vụ (Trò chuyện VN/ENG, Giáo viên, KET/PET, IELTS). Mỗi nhiệm vụ dùng một
//    Device-Id riêng (xem patch system_info.cc) để gắn vào agent riêng trên xiaozhi.me.
//  - Màu giao diện SEG (nền kem, chữ nâu) và biểu cảm Nana (ảnh thay emoji mặc định).

#include "wifi_board.h"
#include "codecs/es8311_audio_codec.h"
#include "display/lcd_display.h"
#include "display/lvgl_display/lvgl_theme.h"
#include "esp_lcd_ili9341.h"
#include "application.h"
#include "button.h"
#include "settings.h"
#include "config.h"

#include <esp_log.h>
#include <esp_timer.h>
#include <esp_lcd_panel_vendor.h>
#include <driver/i2c_master.h>
#include <driver/spi_common.h>
#include <driver/gpio.h>
#include <freertos/FreeRTOS.h>
#include <freertos/task.h>
#include <wifi_station.h>

#include <cstdlib>
#include <string>

#define TAG "SegES3C28P"

// ---------------- Nhiệm vụ (phải khớp với app SEG AI) ----------------
struct SegMission {
    const char* name;   // hiện trên màn hình
    const char* agent;  // agent trên xiaozhi.me/console/agents
};

static const SegMission kSegMissions[] = {
    {"Trò chuyện tiếng Việt", "SEG-VIE"},
    {"Trò chuyện tiếng Anh", "SEG-ENG"},
    {"Giáo viên tiếng Anh", "SEG-TEACHER"},
    {"Luyện nói KET/PET", "SEG-KET/PET"},
    {"Luyện nói IELTS", "SEG-IELTS"},
};
static constexpr int kSegMissionCount = sizeof(kSegMissions) / sizeof(kSegMissions[0]);

static int SegCurrentMission() {
    Settings s("seg", false);
    int m = s.GetInt("mission", 0);
    return (m >= 0 && m < kSegMissionCount) ? m : 0;
}

// ILI9341 – chuỗi khởi tạo của hãng (giữ nguyên từ board gốc)
static const ili9341_lcd_init_cmd_t vendor_specific_init[] = {
    {0xCF, (uint8_t []){0x00, 0xC1, 0x30}, 3, 0},
    {0xED, (uint8_t []){0x64, 0x03, 0x12, 0x81}, 4, 0},
    {0xE8, (uint8_t []){0x85, 0x00, 0x78}, 3, 0},
    {0xCB, (uint8_t []){0x39, 0x2C, 0x00, 0x34, 0x02}, 5, 0},
    {0xF7, (uint8_t []){0x20}, 1, 0},
    {0xEA, (uint8_t []){0x00, 0x00}, 2, 0},
    {0xC0, (uint8_t []){0x13}, 1, 0},
    {0xC1, (uint8_t []){0x13}, 1, 0},
    {0xC5, (uint8_t []){0x22, 0x35}, 2, 0},
    {0xC7, (uint8_t []){0xBD}, 1, 0},
    {0, (uint8_t []){0}, 0x11, 0},
    {0x36, (uint8_t []){0x08}, 1, 0},
    {0xB6, (uint8_t []){0x0A, 0xA2}, 2, 0},
    {0x3A, (uint8_t []){0x55}, 1, 0},
    {0xF6, (uint8_t []){0x01, 0x30}, 2, 0},
    {0xB1, (uint8_t []){0x00, 0x1B}, 2, 0},
    {0xF2, (uint8_t []){0x00}, 1, 0},
    {0x26, (uint8_t []){0x01}, 1, 0},
    {0xE0, (uint8_t []){0x0F, 0x35, 0x31, 0x0B, 0x0E, 0x06, 0x49, 0xA7, 0x33, 0x07, 0x0F, 0x03, 0x0C, 0x0A, 0x00}, 15, 0},
    {0xE1, (uint8_t []){0x00, 0x0A, 0x0F, 0x04, 0x11, 0x08, 0x36, 0x58, 0x4D, 0x07, 0x10, 0x0C, 0x32, 0x34, 0x0F}, 15, 0},
    {0, (uint8_t []){0}, 0x11, 0},
    {0, (uint8_t []){0}, 0x29, 0},
};

// ---------------- Cảm ứng FT6336G (đọc thẳng thanh ghi, không cần căn toạ độ) ----------------
class SegTouch {
public:
    bool Init(i2c_master_bus_handle_t bus) {
        // Reset cảm ứng
        gpio_config_t io = {};
        io.pin_bit_mask = (1ULL << TOUCH_RST_PIN);
        io.mode = GPIO_MODE_OUTPUT;
        gpio_config(&io);
        gpio_set_level(TOUCH_RST_PIN, 0);
        vTaskDelay(pdMS_TO_TICKS(10));
        gpio_set_level(TOUCH_RST_PIN, 1);
        vTaskDelay(pdMS_TO_TICKS(120));

        i2c_device_config_t cfg = {};
        cfg.dev_addr_length = I2C_ADDR_BIT_LEN_7;
        cfg.device_address = TOUCH_I2C_ADDR;
        cfg.scl_speed_hz = 400000;
        if (i2c_master_bus_add_device(bus, &cfg, &dev_) != ESP_OK) {
            dev_ = nullptr;
            return false;
        }
        return true;
    }

    // touched=false khi không có ngón tay. Toạ độ là toạ độ thô của chip.
    bool Read(bool& touched, int& x, int& y) {
        touched = false;
        if (!dev_) return false;
        uint8_t reg = 0x02;
        uint8_t buf[5];
        if (i2c_master_transmit_receive(dev_, &reg, 1, buf, 5, 50) != ESP_OK) return false;
        if ((buf[0] & 0x0F) == 0) return true;
        touched = true;
        x = ((buf[1] & 0x0F) << 8) | buf[2];
        y = ((buf[3] & 0x0F) << 8) | buf[4];
        return true;
    }

private:
    i2c_master_dev_handle_t dev_ = nullptr;
};

class QuandongS3DevBoard : public WifiBoard {
private:
    i2c_master_bus_handle_t codec_i2c_bus_;
    Button boot_button_;
    LcdDisplay* display_ = nullptr;
    SegTouch touch_;
    int mission_ = 0;
    int pending_mission_ = -1;
    int64_t pending_since_ms_ = 0;

    void InitializeI2c() {
        i2c_master_bus_config_t i2c_bus_cfg = {
            .i2c_port = I2C_NUM_0,
            .sda_io_num = AUDIO_CODEC_I2C_SDA_PIN,
            .scl_io_num = AUDIO_CODEC_I2C_SCL_PIN,
            .clk_source = I2C_CLK_SRC_DEFAULT,
            .glitch_ignore_cnt = 7,
            .intr_priority = 0,
            .trans_queue_depth = 0,
            .flags = {
                .enable_internal_pullup = 1,
            },
        };
        ESP_ERROR_CHECK(i2c_new_master_bus(&i2c_bus_cfg, &codec_i2c_bus_));
    }

    void InitializeSpi() {
        spi_bus_config_t buscfg = {};
        buscfg.mosi_io_num = DISPLAY_SPI_MOSI_PIN;
        buscfg.miso_io_num = GPIO_NUM_NC;
        buscfg.sclk_io_num = DISPLAY_SPI_SCK_PIN;
        buscfg.quadwp_io_num = GPIO_NUM_NC;
        buscfg.quadhd_io_num = GPIO_NUM_NC;
        buscfg.max_transfer_sz = DISPLAY_WIDTH * DISPLAY_HEIGHT * sizeof(uint16_t);
        ESP_ERROR_CHECK(spi_bus_initialize(SPI2_HOST, &buscfg, SPI_DMA_CH_AUTO));
    }

    // Chân bật loa (GPIO1, mức thấp = bật)
    void InitializeAudioPaEnable() {
        gpio_config_t io_conf = {};
        io_conf.pin_bit_mask = (1ULL << AUDIO_PA_ENABLE_PIN);
        io_conf.mode = GPIO_MODE_OUTPUT;
        io_conf.pull_up_en = GPIO_PULLUP_DISABLE;
        io_conf.pull_down_en = GPIO_PULLDOWN_DISABLE;
        io_conf.intr_type = GPIO_INTR_DISABLE;
        gpio_config(&io_conf);
        gpio_set_level(AUDIO_PA_ENABLE_PIN, 0);
    }

    // Màu SEG: nền kem, chữ nâu, bong bóng trắng / xanh nhạt (giống app SEG AI).
    void InitializeSegTheme() {
        auto& themes = LvglThemeManager::GetInstance();
        auto* light = themes.GetTheme("light");
        if (light == nullptr) return;
        light->set_background_color(lv_color_hex(0xFFF4CC));
        light->set_chat_background_color(lv_color_hex(0xFFF4CC));
        light->set_text_color(lv_color_hex(0x3B2A1A));
        light->set_assistant_bubble_color(lv_color_hex(0xFFFFFF));
        light->set_user_bubble_color(lv_color_hex(0xDDF3E4));
        light->set_system_bubble_color(lv_color_hex(0xFFE9A8));
        light->set_system_text_color(lv_color_hex(0x6B4F2E));
        light->set_border_color(lv_color_hex(0xF0D98A));
    }

    void InitializeButtons() {
        boot_button_.OnClick([this]() {
            auto& app = Application::GetInstance();
            if (app.GetDeviceState() == kDeviceStateStarting) {
                EnterWifiConfigMode();
                return;
            }
            app.ToggleChatState();
        });
    }

    void InitializeIli9341Display() {
        esp_lcd_panel_io_handle_t panel_io = nullptr;
        esp_lcd_panel_handle_t panel = nullptr;

        esp_lcd_panel_io_spi_config_t io_config = {};
        io_config.cs_gpio_num = DISPLAY_SPI_CS_PIN;
        io_config.dc_gpio_num = DISPLAY_DC_PIN;
        io_config.spi_mode = 0;
        io_config.pclk_hz = 40 * 1000 * 1000;
        io_config.trans_queue_depth = 10;
        io_config.lcd_cmd_bits = 8;
        io_config.lcd_param_bits = 8;
        ESP_ERROR_CHECK(esp_lcd_new_panel_io_spi(SPI2_HOST, &io_config, &panel_io));

        const ili9341_vendor_config_t vendor_config = {
            .init_cmds = &vendor_specific_init[0],
            .init_cmds_size = sizeof(vendor_specific_init) / sizeof(ili9341_lcd_init_cmd_t),
        };

        esp_lcd_panel_dev_config_t panel_config = {};
        panel_config.reset_gpio_num = GPIO_NUM_NC;
        panel_config.flags.reset_active_high = 1;
        panel_config.rgb_ele_order = LCD_RGB_ELEMENT_ORDER_RGB;
        panel_config.bits_per_pixel = 16;
        panel_config.vendor_config = (void *)&vendor_config;
        ESP_ERROR_CHECK(esp_lcd_new_panel_ili9341(panel_io, &panel_config, &panel));

        esp_lcd_panel_reset(panel);
        esp_lcd_panel_init(panel);
        esp_lcd_panel_invert_color(panel, true);
        esp_lcd_panel_swap_xy(panel, DISPLAY_SWAP_XY);
        esp_lcd_panel_mirror(panel, DISPLAY_MIRROR_X, DISPLAY_MIRROR_Y);
        esp_lcd_panel_disp_on_off(panel, true);

        display_ = new SpiLcdDisplay(panel_io, panel,
            DISPLAY_WIDTH, DISPLAY_HEIGHT, DISPLAY_OFFSET_X, DISPLAY_OFFSET_Y,
            DISPLAY_MIRROR_X, DISPLAY_MIRROR_Y, DISPLAY_SWAP_XY);
    }

    // ---------------- Cảm ứng: chạm = nói / dừng, vuốt = đổi nhiệm vụ ----------------

    void ShowMission(int m, bool pending) {
        if (display_ == nullptr) return;
        std::string text = std::string(pending ? "Nhiệm vụ: " : "") + kSegMissions[m].name +
                           " (" + std::to_string(m + 1) + "/" + std::to_string(kSegMissionCount) + ")";
        if (pending) text += " – vuốt tiếp để đổi, dừng tay để chọn";
        display_->ShowNotification(text, pending ? 2500 : 4000);
    }

    void OnSwipe(int dir) {
        auto& app = Application::GetInstance();
        int base = pending_mission_ >= 0 ? pending_mission_ : mission_;
        int m = (base + dir + kSegMissionCount) % kSegMissionCount;
        pending_mission_ = m;
        pending_since_ms_ = esp_timer_get_time() / 1000;
        app.Schedule([this, m]() { ShowMission(m, true); });
    }

    void ApplyPendingMission() {
        int m = pending_mission_;
        pending_mission_ = -1;
        if (m < 0 || m == mission_) return;
        {
            Settings s("seg", true);
            s.SetInt("mission", m);
        }
        ESP_LOGI(TAG, "Đổi nhiệm vụ sang %d (%s), khởi động lại", m, kSegMissions[m].name);
        auto& app = Application::GetInstance();
        app.Schedule([this, m]() {
            if (display_) {
                display_->ShowNotification(std::string("Đang chuyển sang: ") + kSegMissions[m].name, 3000);
            }
        });
        vTaskDelay(pdMS_TO_TICKS(1200));
        app.Reboot();
    }

    static void TouchTask(void* arg) {
        auto* self = static_cast<QuandongS3DevBoard*>(arg);
        bool down = false;
        int x0 = 0, y0 = 0, x1 = 0, y1 = 0;
        int64_t down_at = 0;
        constexpr int kSwipe = 60;        // px
        constexpr int kLongPressMs = 8000; // giữ 8 giây: vào chế độ cài WiFi

        while (true) {
            bool t = false;
            int x = 0, y = 0;
            self->touch_.Read(t, x, y);
            int64_t now = esp_timer_get_time() / 1000;

            if (t) {
                if (!down) {
                    down = true;
                    down_at = now;
                    x0 = x1 = x;
                    y0 = y1 = y;
                } else {
                    x1 = x;
                    y1 = y;
                }
            } else if (down) {
                down = false;
                int dx = x1 - x0, dy = y1 - y0;
                int adx = std::abs(dx), ady = std::abs(dy);
                int64_t press = now - down_at;
                auto& app = Application::GetInstance();
                if (press >= kLongPressMs) {
                    self->EnterWifiConfigMode();
                } else if (adx >= kSwipe || ady >= kSwipe) {
                    // Hướng vuốt có thể bị đảo do xoay màn hình – không sao, vuốt
                    // tiếp sẽ đi vòng qua đủ các nhiệm vụ.
                    int d = (adx >= ady) ? dx : dy;
                    self->OnSwipe(d > 0 ? 1 : -1);
                } else if (self->pending_mission_ < 0) {
                    app.ToggleChatState();
                }
            }

            // Dừng vuốt 2,5 giây → áp dụng nhiệm vụ mới.
            if (!down && self->pending_mission_ >= 0 && now - self->pending_since_ms_ > 2500) {
                self->ApplyPendingMission();
            }
            vTaskDelay(pdMS_TO_TICKS(40));
        }
    }

    void InitializeTouch() {
        if (!touch_.Init(codec_i2c_bus_)) {
            ESP_LOGW(TAG, "Không khởi tạo được cảm ứng");
            return;
        }
        xTaskCreatePinnedToCore(TouchTask, "seg_touch", 4096, this, 5, nullptr, 0);
    }

public:
    QuandongS3DevBoard() : boot_button_(BOOT_BUTTON_GPIO) {
        mission_ = SegCurrentMission();
        InitializeI2c();
        InitializeSpi();
        InitializeAudioPaEnable();
        InitializeSegTheme();
        InitializeIli9341Display();
        InitializeButtons();
        InitializeTouch();
        GetBacklight()->SetBrightness(100);
        // Báo nhiệm vụ đang dùng sau khi giao diện sẵn sàng.
        Application::GetInstance().Schedule([this]() { ShowMission(mission_, false); });
    }

    virtual AudioCodec* GetAudioCodec() override {
        static Es8311AudioCodec audio_codec(
            codec_i2c_bus_,
            I2C_NUM_0,
            AUDIO_INPUT_SAMPLE_RATE,
            AUDIO_OUTPUT_SAMPLE_RATE,
            AUDIO_I2S_GPIO_MCLK,
            AUDIO_I2S_GPIO_BCLK,
            AUDIO_I2S_GPIO_WS,
            AUDIO_I2S_GPIO_DOUT,
            AUDIO_I2S_GPIO_DIN,
            AUDIO_CODEC_PA_PIN,
            AUDIO_CODEC_ES8311_ADDR,
            true,
            true);
        return &audio_codec;
    }

    virtual Display* GetDisplay() override {
        return display_;
    }

    virtual Backlight* GetBacklight() override {
        static PwmBacklight backlight(DISPLAY_BACKLIGHT_PIN, DISPLAY_BACKLIGHT_OUTPUT_INVERT);
        return &backlight;
    }
};

DECLARE_BOARD(QuandongS3DevBoard);
